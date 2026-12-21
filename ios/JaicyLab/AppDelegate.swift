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
        let admin = AppMode.isAdmin
        window.rootViewController = DuoRootViewController(primary: admin ? AdminTabBarController() : customer(), makeSecondary: secondaryMaker(admin: admin))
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

    /// 듀오 화면 틀(창 뿌리)과 그 왼쪽(원래) 탭 화면
    private var duo: DuoRootViewController? { window?.rootViewController as? DuoRootViewController }
    private var current: UIViewController? { duo?.primary }

    /// 듀오 오른쪽 칸 — 같은 모드의 탭 화면 하나 더(어드민 = 견적함, 고객 = 문의로 시작)
    private func secondaryMaker(admin: Bool) -> () -> UIViewController {
        if admin {
            return {
                let tabs = AdminTabBarController()
                tabs.open(Site.url("/admin/quotes", localized: false))
                return tabs
            }
        }
        return {
            let tabs = MainTabBarController()
            tabs.loadViewIfNeeded()
            tabs.select(.contact)
            return tabs
        }
    }

    private func customer() -> MainTabBarController {
        if let customerTabs { return customerTabs }
        let tabs = MainTabBarController()
        customerTabs = tabs
        return tabs
    }

    private func open(_ url: URL) {
        guard Site.isSite(url) else { return }
        if let admin = current as? AdminTabBarController {
            if url.path.hasPrefix("/admin") { admin.open(url); return }
            exitAdmin(openLogin: false)
        }
        customer().open(url)
    }

    /// 팀 계정으로 로그인됨 → 어드민 탭바(홈 = 캘린더)
    /// 푸시 누름 — 어드민 모드면 그 경로를 어드민 탭에서 연다(아니면 어드민으로 들어간 뒤)
    func openAdminPath(_ path: String) {
        let url = Site.url(path, localized: false)
        if let admin = current as? AdminTabBarController {
            admin.open(url)
        } else if AppMode.isAdmin == false {
            Task { @MainActor in
                guard (try? await AdminSession.me()) != nil else { return }
                enterAdmin()
                (self.current as? AdminTabBarController)?.open(url)
            }
        }
    }

    func enterAdmin() {
        guard window != nil, !(current is AdminTabBarController) else { return }
        AppMode.isAdmin = true
        swapRoot(AdminTabBarController(), admin: true)
    }

    /// 테마를 바꾸면 어드민 탭바를 새로 만들어 전 화면을 새 색으로(마이 › 테마로 돌아옴)
    func reloadAdmin(reopenTheme: Bool) {
        guard window != nil, current is AdminTabBarController else { return }
        let tabs = AdminTabBarController()
        tabs.loadViewIfNeeded()
        if reopenTheme { tabs.openThemeSettings() }
        swapRoot(tabs, admin: true)
    }

    /// 고객 화면으로. openLogin 이면 마이 › 팀 어드민 로그인 화면을 띄운다(로그인이 풀렸을 때).
    func exitAdmin(openLogin: Bool) {
        guard let window, current is AdminTabBarController else { return }
        AppMode.isAdmin = false
        AdmLive.stop()
        AdmFonts.active = false   // 고객 화면은 기기 글꼴
        window.overrideUserInterfaceStyle = .dark   // 고객 화면은 다크 고정(어드민이 시스템 설정으로 바꿔 둔 것 되돌림)
        let tabs = customer()
        tabs.showMy(openAdminLogin: openLogin)
        swapRoot(tabs, admin: false)
    }

    /// 모드 전환 — 듀오 화면 틀은 그대로 두고 두 칸의 탭 화면만 갈아끼운다
    private func swapRoot(_ controller: UIViewController, admin: Bool) {
        guard let window, let duo else { return }
        let maker = secondaryMaker(admin: admin)
        UIView.transition(with: window, duration: 0.3, options: [.transitionCrossDissolve, .allowAnimatedContent]) {
            duo.replace(primary: controller, makeSecondary: maker)
        }
    }
}

// MARK: - 아이폰 듀오 두 칸(261221 사장 "듀오용으로" · 고른 판 = "두 칸: 각자 탭")
//
// 창의 맨 뿌리 화면. 평소(접은 바깥 화면 · 다른 아이폰)엔 원래 탭 화면 하나만 꽉 채운다.
// 듀오를 펼친 안쪽 화면(iOS 27.1+ · 세로로 난 접는 선 = UIView.ReservedRegion .division)이면 접는 선 기준 두 칸.
//  · 왼쪽 = 원래 탭 화면(primary) — 푸시 누름·링크·모드 전환은 이 칸이 받는다.
//  · 오른쪽 = 같은 모드의 탭 화면 하나 더(어드민 = 견적함, 고객 = 문의로 시작).
//  · 탭 막대는 오른쪽 칸 것 하나만(화면 오른쪽 끝 세로 막대) — 왼쪽 칸은 막대를 숨기고 보던 화면을 그대로 둔다(사장 '우측 네비만').
//  · 칸마다 폰 너비(compact)라 웹·네이티브 화면이 폰 판 그대로 그려진다.
//  · 접는 선 자리는 비워 둔다(단추·글이 접히는 곳에 걸치지 않게).
//  · 글쓰기·팝업처럼 전체를 덮는 화면은 누른 칸 안에서만 뜬다(duoFit).
// 오른쪽 칸은 처음 펼칠 때 만들고, 접으면 떼어 두기만 한다(다시 펼치면 보던 그대로).
final class DuoRootViewController: UIViewController {
    private(set) var primary: UIViewController
    private var primaryPane: DuoPaneViewController
    private var secondaryPane: DuoPaneViewController?
    private var makeSecondary: () -> UIViewController
    /// 접는 선 자리 — 두 칸 사이 빈칸(왼쪽 칸 바탕색)
    private let seam = UIView()
    private(set) var isSplit = false
    /// 마지막에 손댄 칸(그 칸에서 팝업을 띄운다)
    private weak var activePane: DuoPaneViewController?

    init(primary: UIViewController, makeSecondary: @escaping () -> UIViewController) {
        self.primary = primary
        self.primaryPane = DuoPaneViewController(primary)
        self.makeSecondary = makeSecondary
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 접는 선 자리는 뷰의 layoutSubviews 안에서 읽어야 자리가 바뀔 때(펼침·접음) UIKit 이 다시 배치를 불러 준다(자동 관찰).
    override func loadView() {
        let v = LayoutView()
        v.onLayout = { [weak self] in self?.layoutPanes() }
        view = v
    }

    private final class LayoutView: UIView {
        var onLayout: (() -> Void)?
        override func layoutSubviews() {
            super.layoutSubviews()
            onLayout?()
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Site.background
        seam.isHidden = true
        view.addSubview(seam)
        attach(primaryPane)
    }

    private func attach(_ pane: DuoPaneViewController) {
        addChild(pane)
        view.insertSubview(pane.view, belowSubview: seam)
        pane.didMove(toParent: self)
        pane.onTouch = { [weak self, weak pane] in self?.activePane = pane }
    }

    private func detach(_ pane: DuoPaneViewController?) {
        guard let pane else { return }
        pane.willMove(toParent: nil)
        pane.view.removeFromSuperview()
        pane.removeFromParent()
    }

    /// 모드 전환(고객 ↔ 어드민 · 테마 바꿈) — 두 칸 다 새 화면으로
    func replace(primary new: UIViewController, makeSecondary: @escaping () -> UIViewController) {
        (primary as? GlassTabBarController)?.duoHidesBar = false   // 고객 탭은 남겨 두었다 다시 쓰니 막대를 되돌려 둔다
        detach(primaryPane)
        detach(secondaryPane)
        secondaryPane = nil
        activePane = nil
        primary = new
        primaryPane = DuoPaneViewController(new)
        self.makeSecondary = makeSecondary
        attach(primaryPane)
        isSplit = false
        view.setNeedsLayout()
        view.layoutIfNeeded()
        setNeedsStatusBarAppearanceUpdate()
    }

    /// 팝업을 띄울 화면 — 두 칸이면 마지막에 손댄 칸, 아니면 창 전체
    var popupHost: UIViewController { isSplit ? (activePane ?? primaryPane).presentingHost : self }

    override var childForStatusBarStyle: UIViewController? { isSplit ? (secondaryPane ?? primaryPane) : primaryPane }   // 펼치면 상태줄이 오른쪽 칸 위
    override var childForStatusBarHidden: UIViewController? { childForStatusBarStyle }
    override var childForHomeIndicatorAutoHidden: UIViewController? { primaryPane }

    private func layoutPanes() {
        let b = view.bounds
        // 화면 옆 상태줄 띠(아이폰 듀오: 오른쪽 끝 세로 띠)는 앱 화면이 쓰지 않는다 — 그 띠에 닿으면 시스템이 탭 막대·머리 단추를
        // 띠로 옮겨 칸 안 단추(칩·달력 끝 줄 등) 위에 얹어 겹쳤다. 비워 두면 탭 막대는 칸 아래 막대로 선다. 보통 아이폰은 좌우 0 이라 그대로.
        let safe = view.safeAreaInsets
        let area = CGRect(x: safe.left, y: 0, width: max(0, b.width - safe.left - safe.right), height: b.height)
        guard let fold = Self.foldSplit(in: view, area: area) else {
            if isSplit { print("📱 [duo] 한 칸으로 \(Int(b.width))x\(Int(b.height))") }
            setSplit(false)
            if #available(iOS 17.0, *) { primaryPane.traitOverrides.remove(UITraitHorizontalSizeClass.self) }
            primaryPane.view.frame = area
            view.backgroundColor = primary.view.backgroundColor ?? Site.background
            seam.isHidden = true
            if let s = secondaryPane, s.view.superview != nil { s.view.removeFromSuperview() }
            return
        }
        if !isSplit { print("📱 [duo] 두 칸으로 \(Int(b.width))x\(Int(b.height)) 접는 선 \(Int(fold.left))~\(Int(fold.right))") }
        let s = ensureSecondary()
        if #available(iOS 17.0, *) {
            primaryPane.traitOverrides.horizontalSizeClass = .compact
            s.traitOverrides.horizontalSizeClass = .compact
        }
        if s.view.superview == nil { view.insertSubview(s.view, belowSubview: seam) }
        primaryPane.view.frame = CGRect(x: area.minX, y: 0, width: fold.left - area.minX, height: b.height)
        s.view.frame = CGRect(x: fold.right, y: 0, width: area.maxX - fold.right, height: b.height)
        view.backgroundColor = s.content.view.backgroundColor ?? Site.background   // 오른쪽 띠 = 오른쪽 칸 바탕
        seam.frame = CGRect(x: fold.left, y: 0, width: max(0, fold.right - fold.left), height: b.height)
        seam.backgroundColor = primary.view.backgroundColor ?? Site.background
        seam.isHidden = fold.right - fold.left < 0.5
        setSplit(true)
    }

    private func setSplit(_ split: Bool) {
        guard isSplit != split else { return }
        isSplit = split
        (primary as? GlassTabBarController)?.duoHidesBar = split   // 펼치면 왼쪽 칸 막대 숨김 — 오른쪽 세로 막대 하나만
        primaryPane.isSplit = split
        secondaryPane?.isSplit = split
        setNeedsStatusBarAppearanceUpdate()
    }

    private func ensureSecondary() -> DuoPaneViewController {
        if let s = secondaryPane { return s }
        let s = DuoPaneViewController(makeSecondary())
        secondaryPane = s
        attach(s)
        return s
    }

    /// 두 칸으로 나눌 자리(접는 선 왼쪽 끝 · 오른쪽 끝) — 아이폰이고, iOS 27.1+ 에서 세로로 난 접는 선이 있고, 양쪽이 폰 너비(320+)일 때만.
    /// 접는 선 영역이 꺼져 있으면(펼쳐 평평하게 둔 때 등) 그 가운데를 칸 경계로 쓰고 틈은 두지 않는다. (원라인 앱 듀오와 같은 판정)
    static func foldSplit(in view: UIView, area: CGRect) -> (left: CGFloat, right: CGFloat)? {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return nil }
        guard #available(iOS 27.1, *) else { return nil }
        let b = view.bounds
        guard b.width >= 640, b.width > b.height else { return nil }
        let regions = view.reservedRegions(kind: .division, options: .includeInactive)
        // 세로로 긴 접는 선(화면 높이의 절반 이상) — 가로로 눕힌 접는 선이면 두 칸으로 안 나눈다
        let vertical = regions.filter { $0.frame.height >= b.height * 0.5 && $0.frame.width < b.width * 0.3 }
        guard let r = vertical.first(where: { $0.isActive }) ?? vertical.first else { return nil }
        var left = r.frame.minX, right = r.frame.maxX
        if !r.isActive { left = r.frame.midX; right = r.frame.midX }
        left = max(0, floor(left)); right = min(b.width, ceil(right))
        guard left - area.minX >= 320, area.maxX - right >= 320 else { return nil }
        return (left, right)
    }
}

/// 듀오 칸 하나. 칸 안에서 띄우는 화면(글쓰기·팝업)이 이 칸만 덮도록, 안쪽 표시 기준(contextHost)을 하나 더 둔다.
/// UIKit 은 '이 칸에서 덮기(over current context)' 화면을 표시 기준 뷰의 부모 뷰에 붙인다 → 부모 = 이 칸 뷰라
/// 띄운 화면도 칸과 함께 접히고(떼임) 펴지며(붙음) 칸 크기를 따라간다. (표시 기준을 칸 자체로 두면 틀 뷰에 붙어 접었다 펴면 칸 밑에 깔림)
final class DuoPaneViewController: UIViewController {
    let content: UIViewController
    private let contextHost = ContextHost()
    /// 이 칸 안에서 무언가를 띄울 때의 기준 화면
    var presentingHost: UIViewController { contextHost }
    var isSplit = false
    var onTouch: (() -> Void)?

    init(_ content: UIViewController) {
        self.content = content
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        let v = TouchView()
        v.onTouch = { [weak self] in self?.onTouch?() }
        view = v
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.clipsToBounds = true
        addChild(contextHost)
        contextHost.view.frame = view.bounds
        contextHost.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(contextHost.view)
        contextHost.didMove(toParent: self)
        contextHost.addChild(content)
        content.view.frame = contextHost.view.bounds
        content.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        contextHost.view.addSubview(content.view)
        content.didMove(toParent: contextHost)
    }

    /// 칸 안에 띄운 화면(시스템이 칸 뷰에 붙인 덮개)도 칸 크기를 따라가게
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        for sub in view.subviews where sub.frame != view.bounds { sub.frame = view.bounds }
    }

    override var childForStatusBarStyle: UIViewController? { contextHost }
    override var childForStatusBarHidden: UIViewController? { contextHost }
    override var childForHomeIndicatorAutoHidden: UIViewController? { contextHost }

    private final class ContextHost: UIViewController {
        override init(nibName: String?, bundle: Bundle?) {
            super.init(nibName: nil, bundle: nil)
            definesPresentationContext = true
        }
        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        private var top: UIViewController? { presentedViewController ?? children.first }
        override var childForStatusBarStyle: UIViewController? { top }
        override var childForStatusBarHidden: UIViewController? { top }
        override var childForHomeIndicatorAutoHidden: UIViewController? { children.first }
    }

    /// 칸 안을 누르면 '마지막에 손댄 칸'으로
    private final class TouchView: UIView {
        var onTouch: (() -> Void)?
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            let hit = super.hitTest(point, with: event)
            if hit != nil, event?.type == .touches { onTouch?() }
            return hit
        }
    }
}

extension UIViewController {
    /// 이 화면이 든 듀오 칸(칸 안에 띄운 화면이면 그 칸)
    var duoPane: DuoPaneViewController? {
        var v: UIViewController? = self
        while let c = v {
            if let pane = c as? DuoPaneViewController { return pane }
            v = c.parent ?? c.presentingViewController
        }
        return nil
    }

    /// 두 칸일 때 전체를 덮는 화면(글쓰기·팝업)을 이 칸 안에서만 띄우게 바꾼다. 띄우기 직전에 부른다.
    func duoFit(_ presented: UIViewController) {
        guard let pane = duoPane, pane.isSplit else { return }
        // 칸 안에 띄운 화면 위에 또 띄우면 = 그 화면 안에서
        var root: UIViewController = self
        while let p = root.parent, !(root is DuoPaneViewController) { root = p }
        if root !== pane { root.definesPresentationContext = true }
        // 칸 위에 덮기(over) — 아래 칸 화면을 떼지 않아 접었다 펴도 그대로. 시트(.pageSheet 등)·사파리는 시스템 판 그대로 둔다(사파리를 칸에 넣으면 위 막대가 비치고 닫기 단추 자리가 어긋남).
        switch presented.modalPresentationStyle {
        case .fullScreen, .overFullScreen: presented.modalPresentationStyle = .overCurrentContext
        default: break
        }
    }
}
