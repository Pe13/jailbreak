import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    private var root: RootViewController?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Name this process in the shared status table before anything publishes.
        StatusWriter.shared.start()
        // nativeBounds ignores rotation, so these edges hold however the iPad is held.
        let screen = UIScreen.main.nativeBounds.size, screenScale = UIScreen.main.nativeScale
        DisplayProfile.screenLongEdge = Int(max(screen.width, screen.height) / screenScale)
        DisplayProfile.screenShortEdge = Int(min(screen.width, screen.height) / screenScale)
        DesktopScale.screenLongPixels = Int(max(screen.width, screen.height))
        DesktopScale.screenShortPixels = Int(min(screen.width, screen.height))
        DesktopScale.screenPixelsPerPoint = Double(screenScale)
        XiosCameraBroker.shared.startIfDiagnosticEnabled()
        SessionManager.shared.start()
        DesktopIntents.keep()

        let w = UIWindow(frame: UIScreen.main.bounds)
        let controller = RootViewController()
        w.rootViewController = controller
        w.makeKeyAndVisible()
        window = w
        root = controller
        return true
    }

    /// `xios://open?url=...`, or any web link when the app is the iPad's default browser.
    /// Also called after a cold launch by such a URL, so didFinishLaunching must not handle launchOptions[.url] too.
    func application(_ app: UIApplication, open url: URL,
                     options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        guard let link = LinkHandoff.link(fromAppURL: url) else {
            SessionManager.shared.onMessage?("This link can't be opened on a desktop.")
            return false
        }
        SessionManager.shared.openLink(link)
        return true
    }

    func applicationWillResignActive(_ application: UIApplication) {
        SessionManager.shared.appWillResignActive()
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        root?.setBackgrounded(true)
        SessionManager.shared.appDidEnterBackground()
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        SessionManager.shared.appDidBecomeActive()
        root?.setBackgrounded(false)
    }
}
