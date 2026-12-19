import UIKit

/// The desktop's frame rate while the app is in the background. Opened by the desktop's
/// launcher entry (xios-background-fps --ask).
final class BackgroundRateViewController: FormViewController {
    override var maxContentWidth: CGFloat { 520 }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Background Frame Rate"
        navigationItem.rightBarButtonItem = closeButtonItem()
        build()
    }

    private func build() {
        clearForm()
        let current = BackgroundRate.load()
        section("Frames per Second")
        buttonRow(BackgroundRate.presets.map { fps in
            pill("\(fps)", selected: fps == current) { [weak self] in self?.choose(fps) }
        })
        buttonRow([pill("No Limit", selected: current == 0) { [weak self] in self?.choose(0) }])
        if current != 0 && !BackgroundRate.presets.contains(current) { note("Now \(current).") }
        note("How often desktops redraw while Xios is in the background.")
        note("Low saves battery; \(BackgroundRate.standard) is the default. No Limit can use a whole core.")
        note("Applies at once, also to desktops already running.")
    }

    private func choose(_ fps: Int) {
        if let error = BackgroundRate.save(fps) { Toast.show(error, in: view) }
        build()
    }
}
