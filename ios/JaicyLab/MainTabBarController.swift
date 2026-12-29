import Combine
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

/// 하단 네이티브 탭바 공통(고객용·팀 어드민용). 탭마다 네이티브 글래스 머리(GlassNavigationController)를 둔다.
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

    /// 탭바 유리 톤 — 고객 화면은 늘 어둡다(어드민은 AdminTabBarController 가 라이트/다크를 고른다)
    func updateTabBarTone() {
        tabBar.overrideUserInterfaceStyle = .dark
        setNeedsStatusBarAppearanceUpdate()
    }

    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        updateTabBarTone()
    }

    // 이미 고른 탭을 다시 누르면: 쌓인 화면이 있으면 시스템이 맨 앞으로 되돌리고, 없으면 맨 위로/첫 화면으로
    func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
        // 듀오 펼친 화면: 다른 탭으로 가면 그 탭과 상관없는 상세 칸은 닫는다
        if viewController !== selectedViewController, let duo = duoRoot, duo.isInMain(self) { duo.closeDetail(animated: true) }
        if viewController === selectedViewController, let nav = viewController as? UINavigationController, nav.viewControllers.count == 1 {
            (nav.topViewController as? Reselectable)?.reselect()
        }
        return true
    }
}

/// 고객용 탭바. 다섯 탭 모두 네이티브 화면이다(웹뷰 없음 — 사장 261229 "프리티풀처럼 네이티브로 다").
final class MainTabBarController: GlassTabBarController {
    enum TabIndex: Int { case home, estimate, gov, contact, my }

    private var watch: AnyCancellable?

    override func viewDidLoad() {
        super.viewDidLoad()
        makeTabs([
            (HomeViewController(), T.home, "TabHome"),
            (EstimateViewController(), T.estimate, "TabEstimate"),
            (GovListViewController(), T.gov, "TabGov"),
            (InquiryViewController(), T.contact, "TabContact"),
            (MyViewController(), T.my, "TabMy"),
        ])
        // 언어를 바꾸면 탭 이름·머리 제목도 같이
        watch = AppContentStore.shared.$content.map(\.locale).removeDuplicates().dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in self?.retitle() }
        AppContentStore.shared.refresh()
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in AppContentStore.shared.refresh() }
        }
    }

    private func retitle() {
        duoRoot?.closeDetail(animated: true)   // 옆 칸에 열어 둔 화면은 옛 언어 제목이라 닫는다
        for (nav, title) in zip(viewControllers ?? [], [T.home, T.estimate, T.gov, T.contact, T.my]) {
            nav.tabBarItem.title = title
            guard let root = (nav as? UINavigationController)?.viewControllers.first else { continue }
            root.navigationItem.title = title
        }
    }

    func select(_ tab: TabIndex) {
        selectedIndex = tab.rawValue
        updateTabBarTone()
    }

    private func root(_ tab: TabIndex) -> UINavigationController? {
        let nav = viewControllers?[tab.rawValue] as? UINavigationController
        nav?.popToRootViewController(animated: false)
        select(tab)
        return nav
    }

    /// 마이 탭을 첫 화면으로 되돌리고, 필요하면 팀 어드민 로그인 화면을 다시 띄운다.
    func showMy(openAdminLogin: Bool) {
        loadViewIfNeeded()
        let nav = root(.my)
        if openAdminLogin {
            nav?.pushViewController(AdminLoginViewController(), animated: false)
        }
    }

    /// 바깥에서 들어온 jaicylab.com 링크를 알맞은 네이티브 화면으로 연다.
    func open(_ url: URL) {
        guard Site.isSite(url) else { return }
        loadViewIfNeeded()
        let path = Site.barePath(url)
        if path.hasPrefix("/gov") { select(.gov) }
        else if path.hasPrefix("/my") { select(.my) }
        else if path.hasPrefix("/estimate") { _ = root(.estimate) }
        else if path.hasPrefix("/privacy") { root(.my)?.pushViewController(DocumentViewController(.privacy), animated: false) }
        else if path.hasPrefix("/guides") {
            let nav = root(.my)
            nav?.pushViewController(GuideListViewController(), animated: false)
            let slug = path.split(separator: "/").dropFirst().first.map(String.init)
            if let guide = AppContentStore.shared.content.guides.first(where: { $0.slug == slug }) { nav?.pushViewController(GuideViewController(guide), animated: false) }
        }
        else if url.fragment == "contact" || url.fragment == "문의" { _ = root(.contact) }
        else { _ = root(.home) }
    }
}

/// 탭을 다시 눌렀을 때 맨 위로 올리는 화면
protocol Reselectable: AnyObject { func reselect() }
