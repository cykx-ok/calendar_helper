import UIKit

/// iOS 13 起窗口必须挂在 scene 上，保留 AppDelegate 负责提醒初始化。
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = WebShell()
        window.makeKeyAndVisible()
        self.window = window

        if let response = connectionOptions.notificationResponse {
            let target = response.notification.request.content.userInfo["target"] as? String ?? ""
            if !target.isEmpty { CalendarStore.shared.highlight = target }
        }
        Reminders.shared.refresh()
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        CalendarStore.shared.reload()
        Reminders.shared.refresh()
        NotificationCenter.default.post(name: .caiyuDataChanged, object: nil)
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        CalendarStore.shared.save()
        Reminders.shared.refresh()
    }
}