import UIKit

/// Explicit scene lifecycle keeps the app window attached to the active iOS scene.
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = UINavigationController(rootViewController: MeetLibraryViewController(style: .insetGrouped))
        window.makeKeyAndVisible()
        self.window = window
    }
}
