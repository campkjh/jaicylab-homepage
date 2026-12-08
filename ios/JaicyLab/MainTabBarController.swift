import UIKit

enum Site {
    static let origin: URL = {
        #if DEBUG
        // 개발용: xcrun simctl launch … com.jaicylab.app -JaicyLabOrigin http://localhost:3100
        if let value = UserDefaults.standard.string(forKey: "JaicyLabOrigin"), let url = URL(string: value) { return url }
        #endif
        return URL(string: "https://jaicylab.com")!
    }()
    static let hosts: Set<String> = {
        var hosts: Set<String> = ["jaicylab.com", "www.jaicylab.com"]
        if let host = origin.host?.lowercased() { hosts.insert(host) }
        return hosts
    }()
    static let background = UIColor(red: 5 / 255, green: 5 / 255, blue: 5 / 255, alpha: 1)

    static func isSite(_ url: URL?) -> Bool {
        guard let url, let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host?.lowercased() else { return false }
        return hosts.contains(host)
    }

    static func url(_ path: String) -> URL { URL(string: path, relativeTo: origin)!.absoluteURL }
}

/// 하단 네이티브 탭바: 탭마다 자기 웹뷰와 방문 기록을 따로 가진다.
final class MainTabBarController: UITabBarController, UITabBarControllerDelegate {
    private struct Tab { let title: String; let icon: String; let path: String }

    private let tabsSpec: [Tab] = [
        Tab(title: "홈", icon: "TabHome", path: "/"),
        Tab(title: "자가견적", icon: "TabEstimate", path: "/estimate"),
        Tab(title: "가이드", icon: "TabGuide", path: "/guides"),
        Tab(title: "문의", icon: "TabContact", path: "/#contact"),
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
        view.backgroundColor = Site.background
        viewControllers = tabsSpec.enumerated().map { index, tab in
            let vc = WebTabViewController(rootURL: Site.url(tab.path))
            // 흑백아이콘 세트(토스 mono) — 템플릿 이미지라 탭바 색을 따른다
            vc.tabBarItem = UITabBarItem(title: tab.title, image: UIImage(named: tab.icon), selectedImage: nil)
            vc.tabBarItem.tag = index
            return vc
        }
        tabBar.tintColor = .label
        tabBar.unselectedItemTintColor = .secondaryLabel
        tabBar.overrideUserInterfaceStyle = .dark
    }

    /// 고른 탭의 페이지가 밝으면 탭바도 밝은 유리로
    func pageToneChanged(in tab: WebTabViewController) {
        guard tab === selectedViewController else { return }
        updateTabBarTone()
    }

    private func updateTabBarTone() {
        let light = (selectedViewController as? WebTabViewController)?.pageIsLight ?? false
        tabBar.overrideUserInterfaceStyle = light ? .light : .dark
        setNeedsStatusBarAppearanceUpdate()
    }

    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        updateTabBarTone()
    }

    /// 바깥에서 들어온 jaicylab.com 링크를 알맞은 탭에서 연다.
    func open(_ url: URL) {
        guard Site.isSite(url) else { return }
        let path = url.path
        let index: Int
        if path.contains("/estimate") { index = 1 }
        else if path.contains("/guides") { index = 2 }
        else if url.fragment == "contact" { index = 3 }
        else { index = 0 }
        loadViewIfNeeded()
        selectedIndex = index
        (viewControllers?[index] as? WebTabViewController)?.load(url)
    }

    // 이미 고른 탭을 다시 누르면 맨 위로, 맨 위면 첫 화면으로
    func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
        if viewController === selectedViewController, let web = viewController as? WebTabViewController {
            web.reselect()
        }
        return true
    }
}
