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
    static let brand = UIColor(red: 0x31 / 255, green: 0x80 / 255, blue: 0xF7 / 255, alpha: 1)

    /// 웹 화면 언어(ko 는 접두어 없음). 머리의 지구본 메뉴로 바꾼다.
    static let locales: [(code: String, label: String)] = [("ko", "한국어"), ("en", "English"), ("ja", "日本語"), ("zh", "中文")]
    static var locale: String {
        get { UserDefaults.standard.string(forKey: "JaicyLabLocale") ?? "ko" }
        set { UserDefaults.standard.set(newValue, forKey: "JaicyLabLocale") }
    }

    static func isSite(_ url: URL?) -> Bool {
        guard let url, let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host?.lowercased() else { return false }
        return hosts.contains(host)
    }

    /// 사이트 주소. localized 면 고른 언어 접두어(/en …)를 붙인다. API·어드민은 붙이지 않는다.
    static func url(_ path: String, localized: Bool = true) -> URL {
        var p = path
        if localized, locale != "ko" {
            if p == "/" { p = "/\(locale)" }
            else if p.hasPrefix("/#") { p = "/\(locale)" + p.dropFirst() }
            else { p = "/\(locale)" + p }
        }
        return URL(string: p, relativeTo: origin)!.absoluteURL
    }

    /// 웹 경로에서 언어 접두어를 뗀 나머지("/en/estimate" → "/estimate")
    static func barePath(_ url: URL) -> String {
        let path = url.path
        for (code, _) in locales where code != "ko" {
            if path == "/\(code)" { return "/" }
            if path.hasPrefix("/\(code)/") { return String(path.dropFirst(code.count + 1)) }
        }
        return path.isEmpty ? "/" : path
    }
}

/// 하단 네이티브 탭바 공통(고객용·팀 어드민용). 탭마다 네이티브 글래스 머리(GlassNavigationController)를 두고,
/// 고른 탭의 웹 페이지가 밝으면 탭바도 밝은 유리로 맞춘다.
class GlassTabBarController: UITabBarController, UITabBarControllerDelegate {
    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
        view.backgroundColor = Site.background
        tabBar.tintColor = .label
        tabBar.unselectedItemTintColor = .secondaryLabel
        tabBar.overrideUserInterfaceStyle = .dark
    }

    /// 탭 하나 = 글래스 머리 + 첫 화면. 아이콘은 흑백아이콘 세트(토스 mono) 템플릿 이미지.
    /// "<이름>Line" 그림이 있으면 고르지 않은 탭 = 선(라인), 고른 탭 = 채운 그림(어드민 탭바, 사장 261209).
    func makeTabs(_ specs: [(UIViewController, String, String)]) {
        viewControllers = specs.enumerated().map { index, spec in
            let nav = GlassNavigationController(rootViewController: spec.0)
            let filled = UIImage(named: spec.2)
            let line = UIImage(named: spec.2 + "Line")
            nav.tabBarItem = UITabBarItem(title: spec.1, image: line ?? filled, selectedImage: line == nil ? nil : filled)
            nav.tabBarItem.tag = index
            return nav
        }
    }

    var selectedTop: UIViewController? { (selectedViewController as? UINavigationController)?.topViewController }

    /// 아이폰 듀오 두 칸일 때 왼쪽 칸은 탭 막대를 숨긴다 — 막대는 오른쪽 칸 세로 막대 하나만(사장 261221 '우측 네비만').
    var duoHidesBar = false {
        didSet {
            guard duoHidesBar != oldValue else { return }
            // 다시 보일 때, 밀어 넣은 화면(막대 숨김) 위면 그대로 둔다 — 돌아가면 시스템이 보이게 한다
            if !duoHidesBar, (selectedViewController as? UINavigationController)?.topViewController?.hidesBottomBarWhenPushed == true { return }
            applyDuoBar()
        }
    }

    private func applyDuoBar() {
        if #available(iOS 18.0, *) {
            if isTabBarHidden != duoHidesBar { setTabBarHidden(duoHidesBar, animated: false) }
        } else if tabBar.isHidden != duoHidesBar {
            tabBar.isHidden = duoHidesBar
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if duoHidesBar { applyDuoBar() }   // 밀어 넣은 화면에서 돌아오면 시스템이 막대를 다시 보이게 해서 또 숨긴다
    }

    /// 고른 탭의 페이지가 밝으면 탭바도 밝은 유리로
    func pageToneChanged(in tab: WebTabViewController) {
        guard tab === selectedTop else { return }
        updateTabBarTone()
    }

    func updateTabBarTone() {
        let light = (selectedTop as? WebTabViewController)?.pageIsLight ?? false
        tabBar.overrideUserInterfaceStyle = light ? .light : .dark
        setNeedsStatusBarAppearanceUpdate()
    }

    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        updateTabBarTone()
    }

    // 이미 고른 탭을 다시 누르면: 쌓인 화면이 있으면 시스템이 맨 앞으로 되돌리고, 없으면 맨 위로/첫 화면으로
    func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
        if viewController === selectedViewController, let nav = viewController as? UINavigationController, nav.viewControllers.count == 1 {
            (nav.topViewController as? Reselectable)?.reselect()
        }
        return true
    }
}

/// 고객용 탭바. 홈·자가견적·문의는 웹, 정부지원·마이는 네이티브 화면이다.
final class MainTabBarController: GlassTabBarController {
    enum TabIndex: Int { case home, estimate, gov, contact, my }

    private(set) var webTabs: [WebTabViewController] = []
    private let gov = GovListViewController()
    private let my = MyViewController()

    override func viewDidLoad() {
        super.viewDidLoad()
        let home = WebTabViewController(path: "/", title: "홈", kind: .home)
        let estimate = WebTabViewController(path: "/estimate", title: "자가견적", kind: .tab)
        let contact = WebTabViewController(path: "/#contact", title: "문의", kind: .tab)
        webTabs = [home, estimate, contact]
        makeTabs([
            (home, "홈", "TabHome"),
            (estimate, "자가견적", "TabEstimate"),
            (gov, "정부지원", "TabGov"),
            (contact, "문의", "TabContact"),
            (my, "마이", "TabMy"),
        ])
    }

    func select(_ tab: TabIndex) {
        selectedIndex = tab.rawValue
        updateTabBarTone()
    }

    /// 마이 탭을 첫 화면으로 되돌리고, 필요하면 팀 어드민 로그인 화면을 다시 띄운다.
    func showMy(openAdminLogin: Bool) {
        loadViewIfNeeded()
        let nav = viewControllers?[TabIndex.my.rawValue] as? UINavigationController
        nav?.popToRootViewController(animated: false)
        select(.my)
        if openAdminLogin {
            nav?.pushViewController(AdminLoginViewController(), animated: false)
        }
    }

    /// 바깥에서 들어온 jaicylab.com 링크(또는 웹 안의 /gov·/my 링크)를 알맞은 탭에서 연다.
    func open(_ url: URL) {
        guard Site.isSite(url) else { return }
        loadViewIfNeeded()
        let path = Site.barePath(url)
        if path.hasPrefix("/gov") { select(.gov); return }
        if path.hasPrefix("/my") { select(.my); return }
        let tab: TabIndex
        let web: WebTabViewController
        if path.hasPrefix("/estimate") { tab = .estimate; web = webTabs[1] }
        else if url.fragment == "contact" || url.fragment == "문의" { tab = .contact; web = webTabs[2] }
        else { tab = .home; web = webTabs[0] }
        (viewControllers?[tab.rawValue] as? UINavigationController)?.popToRootViewController(animated: false)
        select(tab)
        web.load(url)
    }

    /// 언어를 바꾸면 웹 탭을 모두 새 언어 첫 화면으로
    func reloadWebTabsForLocale() {
        webTabs.forEach { $0.loadRoot() }
    }
}

/// 탭을 다시 눌렀을 때 맨 위로 올리는 화면
protocol Reselectable: AnyObject { func reselect() }
