import UIKit

/// Explicit scene lifecycle keeps the app window attached to the active iOS scene.
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    private var library: MeetLibraryViewController? {
        (window?.rootViewController as? UINavigationController)?.viewControllers.first as? MeetLibraryViewController
    }

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = UINavigationController(rootViewController: MeetLibraryViewController(style: .insetGrouped))
        self.window = window
        self.scene(scene, openURLContexts: connectionOptions.urlContexts)
        for activity in connectionOptions.userActivities { self.scene(scene, continue: activity) }
        window.makeKeyAndVisible()
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        for context in URLContexts { library?.openIncomingURL(context.url) }
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        guard userActivity.activityType == NSUserActivityTypeBrowsingWeb,
            let url = userActivity.webpageURL, url.scheme?.lowercased() == "https",
            MeetURLImporter.isShareURL(url)
        else { return }
        library?.openIncomingURL(url)
    }
}
