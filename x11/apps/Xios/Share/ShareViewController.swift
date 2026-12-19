import UIKit
import UniformTypeIdentifiers

/// The app's entry in the share sheet (iOS shows the app's name, "X11"): passes a web link to the app as `xios://open?url=...`.
/// The app knows which desktop to use, and ioscd accepts it. No UI of its own.
@objc(ShareViewController)
final class ShareViewController: UIViewController {
    private var started = false

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !started else { return }
        started = true
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? [])
            .flatMap { $0.attachments ?? [] }
        guard let provider = providers.first(where: {
            $0.hasItemConformingToTypeIdentifier(UTType.url.identifier)
        }) else { fail("There is no link to open."); return }
        provider.loadItem(forTypeIdentifier: UTType.url.identifier) { [weak self] item, _ in
            DispatchQueue.main.async { self?.send(item as? URL) }
        }
    }

    private func send(_ url: URL?) {
        guard let url, let link = LinkHandoff.link(url), let target = LinkHandoff.appURL(for: link) else {
            fail("Only web and mail links can be opened on a desktop.")
            return
        }
        // NSExtensionContext.open does nothing in a share extension, so ask the
        // UIApplication at the end of the responder chain.
        let open = NSSelectorFromString("openURL:")
        var responder: UIResponder? = self
        while let current = responder {
            if current is UIApplication, current.responds(to: open) {
                current.perform(open, with: target)
                extensionContext?.completeRequest(returningItems: nil)
                return
            }
            responder = current.next
        }
        fail("The Xios app could not be opened.")
    }

    private func fail(_ why: String) {
        let alert = UIAlertController(title: "Not Opened", message: why, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in
            self?.extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
        })
        present(alert, animated: true)
    }
}
