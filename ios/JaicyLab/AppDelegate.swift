import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        true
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
    func enterAdmin() {
        guard let window, !(window.rootViewController is AdminTabBarController) else { return }
        AppMode.isAdmin = true
        swapRoot(AdminTabBarController())
    }

    /// 고객 화면으로. openLogin 이면 마이 › 팀 어드민 로그인 화면을 띄운다(로그인이 풀렸을 때).
    func exitAdmin(openLogin: Bool) {
        guard let window, window.rootViewController is AdminTabBarController else { return }
        AppMode.isAdmin = false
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
