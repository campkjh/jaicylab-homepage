import UIKit
import UserNotifications

@main
final class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        AdmFonts.bootstrap()   // 어드민 맞춤 글꼴 등록(어드민 화면에서만 켜짐)
        AdminPush.refresh()
        return true
    }

    // MARK: 푸시(팀 어드민)

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        AdminPush.didRegister(deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("[push] 등록 실패", error)
    }

    /// 앱을 보고 있을 때도 배너로 보여 준다
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        await MainActor.run { AdmLive.poke() }   // 남이 올렸다 → 보고 있는 화면 바로 새로
        return [.banner, .list, .sound]
    }

    /// 알림 누름 → 어드민 탭에서 그 화면
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let path = AdminPush.path(from: response.notification.request.content.userInfo) else { return }
        await MainActor.run {
            let scene = UIApplication.shared.connectedScenes.first { $0.delegate is SceneDelegate }
            (scene?.delegate as? SceneDelegate)?.openAdminPath(path)
        }
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: "Default", sessionRole: connectingSceneSession.role)
        config.delegateClass = SceneDelegate.self
        return config
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    /// 고객용 탭바(어드민 모드에 들어가도 남겨 두었다가 돌아올 때 그대로 쓴다)
    private var customerTabs: MainTabBarController?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.overrideUserInterfaceStyle = .dark
        window.backgroundColor = Site.background
        window.tintColor = .white
        AuthManager.shared.restore()
        window.rootViewController = AppMode.isAdmin ? AdminTabBarController() : customer()
        window.makeKeyAndVisible()
        self.window = window
        if let url = connectionOptions.urlContexts.first?.url ?? connectionOptions.userActivities.first?.webpageURL {
            open(url)
        }
    }

    // 유니버설 링크 / 다른 앱에서 jaicylab.com 링크로 들어온 경우
    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        if let url = userActivity.webpageURL { open(url) }
    }

    private func customer() -> MainTabBarController {
        if let customerTabs { return customerTabs }
        let tabs = MainTabBarController()
        customerTabs = tabs
        return tabs
    }

    private func open(_ url: URL) {
        guard Site.isSite(url) else { return }
        if let admin = window?.rootViewController as? AdminTabBarController {
            if url.path.hasPrefix("/admin") { admin.open(url); return }
            exitAdmin(openLogin: false)
        }
        customer().open(url)
    }

    /// 팀 계정으로 로그인됨 → 어드민 탭바(홈 = 캘린더)
    /// 푸시 누름 — 어드민 모드면 그 경로를 어드민 탭에서 연다(아니면 어드민으로 들어간 뒤)
    func openAdminPath(_ path: String) {
        let url = Site.url(path, localized: false)
        if let admin = window?.rootViewController as? AdminTabBarController {
            admin.open(url)
        } else if AppMode.isAdmin == false {
            Task { @MainActor in
                guard (try? await AdminSession.me()) != nil else { return }
                enterAdmin()
                (window?.rootViewController as? AdminTabBarController)?.open(url)
            }
        }
    }

    func enterAdmin() {
        guard let window, !(window.rootViewController is AdminTabBarController) else { return }
        AppMode.isAdmin = true
        swapRoot(AdminTabBarController())
    }

    /// 테마를 바꾸면 어드민 탭바를 새로 만들어 전 화면을 새 색으로(마이 › 테마로 돌아옴)
    func reloadAdmin(reopenTheme: Bool) {
        guard let window, window.rootViewController is AdminTabBarController else { return }
        let tabs = AdminTabBarController()
        tabs.loadViewIfNeeded()
        if reopenTheme { tabs.openThemeSettings() }
        swapRoot(tabs)
    }

    /// 고객 화면으로. openLogin 이면 마이 › 팀 어드민 로그인 화면을 띄운다(로그인이 풀렸을 때).
    func exitAdmin(openLogin: Bool) {
        guard let window, window.rootViewController is AdminTabBarController else { return }
        AppMode.isAdmin = false
        AdmLive.stop()
        AdmFonts.active = false   // 고객 화면은 기기 글꼴
        window.overrideUserInterfaceStyle = .dark   // 고객 화면은 다크 고정(어드민이 시스템 설정으로 바꿔 둔 것 되돌림)
        let tabs = customer()
        tabs.showMy(openAdminLogin: openLogin)
        swapRoot(tabs)
    }

    private func swapRoot(_ controller: UIViewController) {
        guard let window else { return }
        UIView.transition(with: window, duration: 0.3, options: [.transitionCrossDissolve, .allowAnimatedContent]) {
            window.rootViewController = controller
        }
    }
}
