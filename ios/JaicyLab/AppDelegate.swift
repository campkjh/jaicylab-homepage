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
        window.rootViewController = DuoRootViewController(primary: AppMode.isAdmin ? AdminTabBarController() : customer())
        window.makeKeyAndVisible()
        self.window = window
        if let url = connectionOptions.urlContexts.first?.url ?? connectionOptions.userActivities.first?.webpageURL {
            open(url)
        }
    }

    // 카카오톡 '대화 내보내기'에서 제이씨랩을 고른 경우
    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
        if let url = contexts.first?.url { open(url) }
    }

    // 유니버설 링크 / 다른 앱에서 jaicylab.com 링크로 들어온 경우
    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        if let url = userActivity.webpageURL { open(url) }
    }

    /// 듀오 화면 틀(창 뿌리)과 그 주 화면(탭 화면)
    private var duo: DuoRootViewController? { window?.rootViewController as? DuoRootViewController }
    private var current: UIViewController? { duo?.primary }

    private func customer() -> MainTabBarController {
        if let customerTabs { return customerTabs }
        let tabs = MainTabBarController()
        customerTabs = tabs
        return tabs
    }

    private func open(_ url: URL) {
        if url.isFileURL {
            let paper = AdmPaper(url)
            try? FileManager.default.removeItem(at: url)   // 앱 안에 복사된 대화를 남기지 않는다
            guard let paper else { return }
            return admin { $0.sortTalk(paper) }
        }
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
        admin { $0.open(url) }
    }

    /// 어드민 탭 화면에서 할 일 — 고객 화면이면 로그인이 살아 있을 때만 들어가서
    private func admin(_ work: @escaping (AdminTabBarController) -> Void) {
        if let admin = current as? AdminTabBarController {
            work(admin)
        } else if AppMode.isAdmin == false {
            Task { @MainActor in
                guard (try? await AdminSession.me()) != nil else { return }
                enterAdmin()
                (self.current as? AdminTabBarController).map(work)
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

    /// 모드 전환 — 듀오 화면 틀은 그대로 두고 주 화면(탭 화면)만 갈아끼운다
    private func swapRoot(_ controller: UIViewController, admin: Bool) {
        guard let window, let duo else { return }
        UIView.transition(with: window, duration: 0.3, options: [.transitionCrossDissolve, .allowAnimatedContent]) {
            duo.replace(primary: controller)
        }
    }
}

// MARK: - 아이폰 듀오(261221 사장: "세로형 네비만" · "처음엔 전체 화면이었다가 뭐 누르면 우측 화면(작성·상세)이 펼쳐지게")
//
// 창의 맨 뿌리 화면. 주 화면(탭 화면) 하나가 늘 창 전체를 쓴다 — 듀오는 화면 오른쪽 끝 상태줄 띠에 시스템이 탭 막대를
// 세로 막대로 세운다(접은 바깥 화면 · 펼친 안쪽 화면 모두). 화면 바탕은 끝까지 채우되 단추·글은 그 띠(안전 영역 밖)를 쓰지 않는다.
// 펼친 안쪽 화면(iOS 27.1+ · 세로 접는 선 = UIView.ReservedRegion .division)에서 주 화면이 무언가 열면(글쓰기·상세·달력 날짜)
// 접는 선 오른쪽 ~ 세로 띠 앞에 상세 칸이 밀려 나오고, 주 화면 내용은 접는 선 왼쪽으로 좁아진다(안전 영역을 더해서).
// 상세 칸을 닫으면(✕ · 취소 · 저장 · 첫 화면에서 뒤로 · 다른 탭) 주 화면이 다시 전체로.
// 접으면 상세 칸이 화면 전체를 덮어(밀어 넣은 화면처럼) 보던 것을 이어 보고, 다시 펴면 오른쪽으로 돌아간다.
// 주 화면 · 상세 칸 모두 폰 너비(compact) 판으로 그린다. 다른 아이폰은 접는 선이 없어 원래와 똑같다.
final class DuoRootViewController: UIViewController {
    private(set) var primary: UIViewController
    private var mainPane: DuoPaneViewController
    private var detailPane: DuoPaneViewController?
    /// 상세 칸 자리(잘라 보이기 — 밀려 나오고 들어가는 동안 세로 막대를 덮지 않게)
    private let detailClip = UIView()
    /// 접는 선 자리 — 상세 칸이 열렸을 때 두 칸 사이 빈칸(주 화면 바탕색)
    private let seam = UIView()
    /// 펼친 안쪽 화면(접는 선 있음)
    private(set) var isOpen = false
    private var fold: (left: CGFloat, right: CGFloat)?
    /// 마지막에 손댄 곳(창 좌표 x) — 펼친 화면에서 팝업을 그쪽 반에 띄운다
    private var lastTouchX: CGFloat = 0
    private weak var activePane: DuoPaneViewController?

    init(primary: UIViewController) {
        self.primary = primary
        self.mainPane = DuoPaneViewController(primary)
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
        detailClip.clipsToBounds = true
        detailClip.isHidden = true
        view.addSubview(seam)
        view.addSubview(detailClip)
        attach(mainPane, in: view, below: seam)
    }

    private func attach(_ pane: DuoPaneViewController, in container: UIView, below: UIView?) {
        addChild(pane)
        if let below { container.insertSubview(pane.view, belowSubview: below) } else { container.addSubview(pane.view) }
        pane.didMove(toParent: self)
        pane.onTouch = { [weak self, weak pane] x in
            self?.activePane = pane
            self?.lastTouchX = x
        }
    }

    private func detach(_ pane: DuoPaneViewController?) {
        guard let pane else { return }
        pane.willMove(toParent: nil)
        pane.view.removeFromSuperview()
        pane.removeFromParent()
    }

    /// 모드 전환(고객 ↔ 어드민 · 테마 바꿈) — 주 화면을 새 탭 화면으로(상세 칸은 닫음)
    func replace(primary new: UIViewController) {
        closeDetail(animated: false)
        setMainInset(0, of: primary)
        detach(mainPane)
        activePane = nil
        primary = new
        mainPane = DuoPaneViewController(new)
        attach(mainPane, in: view, below: seam)
        mainPane.isSplit = isOpen
        view.setNeedsLayout()
        view.layoutIfNeeded()
        setNeedsStatusBarAppearanceUpdate()
    }

    // MARK: 상세 칸

    /// 이 화면이 주 화면 칸 안(밀어 넣기·자식으로)인지 — 띄운 화면은 아님
    func isInMain(_ vc: UIViewController) -> Bool { Self.chain(vc, contains: mainPane) }
    /// 이 화면이 상세 칸 안(자식으로)인지
    func isInDetail(_ vc: UIViewController) -> Bool { detailPane.map { Self.chain(vc, contains: $0) } ?? false }
    var hasDetail: Bool { detailPane != nil }

    private static func chain(_ vc: UIViewController, contains pane: UIViewController) -> Bool {
        var v: UIViewController? = vc
        while let c = v {
            if c === pane { return true }
            v = c.parent
        }
        return false
    }

    /// 펼친 화면에서 주 화면이 연 화면(글쓰기·상세)을 오른쪽 상세 칸에. 접힌 화면이면 false(평소처럼 띄우기·밀어 넣기).
    /// 내비 화면이 아니면 유리 머리를 씌우고 왼쪽에 ✕(닫기)를 단다. 이미 열린 상세 칸이면 내용만 바꿔 끼운다.
    @discardableResult
    func showDetail(_ vc: UIViewController) -> Bool {
        guard isOpen, fold != nil else { return false }
        let content: UIViewController
        if vc is UINavigationController {
            content = vc
        } else {
            let nav = GlassNavigationController(rootViewController: vc)
            let item = vc.navigationItem
            if item.leftBarButtonItem == nil, item.leftBarButtonItems?.isEmpty ?? true { item.leftBarButtonItem = Self.closeItem(for: nav) }
            content = nav
        }
        let old = detailPane
        let pane = DuoPaneViewController(content)
        pane.isSplit = true
        if #available(iOS 17.0, *) { pane.traitOverrides.horizontalSizeClass = .compact }
        detailPane = pane
        attach(pane, in: detailClip, below: nil)
        activePane = pane
        let slot = detailSlot()
        detailClip.frame = slot
        detailClip.isHidden = false
        if let old {
            // 바꿔 끼움 — 새 칸이 살짝 떠오르며 덮고 옛 칸은 뗀다
            pane.view.frame = detailClip.bounds
            pane.view.alpha = 0
            UIView.animate(withDuration: 0.22, animations: { pane.view.alpha = 1 }, completion: { _ in self.detach(old) })
        } else {
            // 처음 열림 — 오른쪽에서 밀려 나오고 주 화면 내용은 왼쪽으로 좁아진다
            pane.view.frame = detailClip.bounds.offsetBy(dx: slot.width, dy: 0)
            pane.view.layoutIfNeeded()
            UIView.animate(withDuration: 0.42, delay: 0, usingSpringWithDamping: 0.92, initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                pane.view.frame = self.detailClip.bounds
                self.layoutPanes()
                self.primary.view.layoutIfNeeded()
            }
        }
        setNeedsStatusBarAppearanceUpdate()
        return true
    }

    /// 상세 칸 왼쪽 위 ✕(칸 닫기)
    static func closeItem(for nav: UINavigationController) -> UIBarButtonItem {
        let close = UIBarButtonItem(image: UIImage(systemName: "xmark"), primaryAction: UIAction { [weak nav] _ in
            guard let nav else { return }
            (OLPopup.keyWindow()?.rootViewController as? DuoRootViewController)?.closeDetail(containing: nav, animated: true)
        })
        close.accessibilityLabel = "닫기"
        return close
    }

    /// 상세 칸을 닫고 주 화면을 다시 전체로
    func closeDetail(animated: Bool) {
        guard let pane = detailPane else { return }
        detailPane = nil
        if activePane === pane { activePane = mainPane }
        pane.view.endEditing(true)
        guard animated, isOpen else {
            detach(pane)
            detailClip.isHidden = true
            layoutPanes()
            setNeedsStatusBarAppearanceUpdate()
            return
        }
        UIView.animate(withDuration: 0.34, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: [.beginFromCurrentState]) {
            pane.view.frame = self.detailClip.bounds.offsetBy(dx: self.detailClip.bounds.width, dy: 0)
            self.layoutPanes()
            self.primary.view.layoutIfNeeded()
        } completion: { _ in
            self.detach(pane)
            if self.detailPane == nil { self.detailClip.isHidden = true }
        }
        setNeedsStatusBarAppearanceUpdate()
    }

    /// 이 화면이 상세 칸 안이면 칸을 닫고 true(글쓰기 취소·저장, 첫 화면에서 뒤로)
    @discardableResult
    func closeDetail(containing vc: UIViewController, animated: Bool) -> Bool {
        guard isInDetail(vc) else { return false }
        closeDetail(animated: animated)
        return true
    }

    /// 상세 칸 자리 — 펼친 화면: 접는 선 오른쪽 ~ 세로 띠 앞 · 접힌 화면: 화면 전체(밀어 넣은 화면처럼)
    private func detailSlot() -> CGRect {
        let b = view.bounds
        guard isOpen, let fold else { return b }
        return CGRect(x: fold.right, y: 0, width: max(0, b.width - view.safeAreaInsets.right - fold.right), height: b.height)
    }

    // MARK: 팝업 · 상태줄

    /// 팝업을 띄울 화면 — 마지막에 손댄 칸(그 칸 안에서 뜸)
    var popupHost: UIViewController { (activePane ?? detailPane ?? mainPane).presentingHost }

    /// 펼친 화면에서 주 화면이 띄우는 팝업을 접는 선 한쪽 반 안에 — 상세 칸이 열려 있으면 왼쪽, 아니면 마지막에 손댄 쪽
    func popupInsets(for pane: DuoPaneViewController) -> UIEdgeInsets {
        guard pane === mainPane, isOpen, let fold else { return .zero }
        let b = view.bounds, s = view.safeAreaInsets
        let left = detailPane != nil || lastTouchX < (fold.left + fold.right) / 2
        return left ? UIEdgeInsets(top: 0, left: 0, bottom: 0, right: max(0, b.width - fold.left - s.right))
                    : UIEdgeInsets(top: 0, left: max(0, fold.right - s.left), bottom: 0, right: 0)
    }

    private var statusOwner: UIViewController { (!isOpen && detailPane != nil) ? detailPane! : mainPane }
    override var childForStatusBarStyle: UIViewController? { statusOwner }
    override var childForStatusBarHidden: UIViewController? { statusOwner }
    override var childForHomeIndicatorAutoHidden: UIViewController? { mainPane }

    // MARK: 배치

    private func layoutPanes() {
        let b = view.bounds
        mainPane.view.frame = b
        let f = Self.foldSplit(in: view)
        if (f != nil) != isOpen { print("📱 [duo] \(f != nil ? "펼침" : "접음") \(Int(b.width))x\(Int(b.height))") }
        fold = f
        if isOpen != (f != nil) {
            isOpen = f != nil
            mainPane.isSplit = isOpen
            detailPane?.isSplit = isOpen
            if #available(iOS 17.0, *) {
                if isOpen { mainPane.traitOverrides.horizontalSizeClass = .compact } else { mainPane.traitOverrides.remove(UITraitHorizontalSizeClass.self) }
            }
            setNeedsStatusBarAppearanceUpdate()
        }
        if detailPane != nil {
            let slot = detailSlot()
            if detailClip.frame != slot { detailClip.frame = slot }
            detailPane?.view.frame = detailClip.bounds
        }
        // 상세 칸이 열리면 주 화면 내용은 접는 선 왼쪽까지만(안전 영역을 더한다 — 바탕은 그대로 끝까지)
        var inset: CGFloat = 0
        if let f, detailPane != nil { inset = max(0, b.width - f.left - view.safeAreaInsets.right) }
        setMainInset(inset, of: primary)
        if let f, detailPane != nil, f.right - f.left > 0.5 {
            seam.frame = CGRect(x: f.left, y: 0, width: f.right - f.left, height: b.height)
            seam.backgroundColor = primary.view.backgroundColor ?? Site.background
            seam.isHidden = false
        } else {
            seam.isHidden = true
        }
    }

    /// 주 화면의 탭 화면마다 오른쪽 안전 영역을 더한다(탭 막대 자체는 건드리지 않음)
    private func setMainInset(_ inset: CGFloat, of root: UIViewController) {
        let targets = (root as? UITabBarController)?.viewControllers ?? [root]
        for vc in targets where vc.additionalSafeAreaInsets.right != inset { vc.additionalSafeAreaInsets.right = inset }
    }

    /// 접는 선 자리(왼쪽 끝 · 오른쪽 끝) — 아이폰이고, iOS 27.1+ 에서 세로로 난 접는 선이 있고, 양쪽이 폰 너비(320+)일 때만.
    /// 접는 선 영역이 꺼져 있으면(펼쳐 평평하게 둔 때 등) 그 가운데를 칸 경계로 쓰고 틈은 두지 않는다. (원라인 앱 듀오와 같은 판정)
    static func foldSplit(in view: UIView) -> (left: CGFloat, right: CGFloat)? {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return nil }
        guard #available(iOS 27.1, *) else { return nil }
        let b = view.bounds
        guard b.width >= 640, b.width > b.height else { return nil }
        let regions = view.reservedRegions(kind: .division, options: .includeInactive)
        // 세로로 긴 접는 선(화면 높이의 절반 이상) — 가로로 눕힌 접는 선이면 나누지 않는다
        let vertical = regions.filter { $0.frame.height >= b.height * 0.5 && $0.frame.width < b.width * 0.3 }
        guard let r = vertical.first(where: { $0.isActive }) ?? vertical.first else { return nil }
        var left = r.frame.minX, right = r.frame.maxX
        if !r.isActive { left = r.frame.midX; right = r.frame.midX }
        left = max(0, floor(left)); right = min(b.width, ceil(right))
        guard left >= 320, b.width - view.safeAreaInsets.right - right >= 320 else { return nil }
        return (left, right)
    }
}

/// 듀오 칸 하나(주 화면 · 상세 칸). 칸 안에서 띄우는 화면(글쓰기·팝업)이 이 칸만 덮도록, 안쪽 표시 기준(contextHost)을 하나 더 둔다.
/// UIKit 은 '이 칸에서 덮기(over current context)' 화면을 표시 기준 뷰의 부모 뷰에 붙인다 → 부모 = 이 칸 뷰라
/// 띄운 화면도 칸과 함께 움직이고 칸 크기를 따라간다. (표시 기준을 칸 자체로 두면 틀 뷰에 붙어 칸 밑에 깔림)
final class DuoPaneViewController: UIViewController {
    let content: UIViewController
    private let contextHost = ContextHost()
    /// 이 칸 안에서 무언가를 띄울 때의 기준 화면
    var presentingHost: UIViewController { contextHost }
    /// 펼친 화면이면 덮는 화면을 칸 안에서 띄운다(duoFit)
    var isSplit = false
    /// 칸 안을 누름(창 좌표 x)
    var onTouch: ((CGFloat) -> Void)?

    init(_ content: UIViewController) {
        self.content = content
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        let v = TouchView()
        v.onTouch = { [weak self] x in self?.onTouch?(x) }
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
        var onTouch: ((CGFloat) -> Void)?
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            let hit = super.hitTest(point, with: event)
            if hit != nil, event?.type == .touches { onTouch?(convert(point, to: nil).x) }
            return hit
        }
    }
}

extension UIViewController {
    /// 창 뿌리 듀오 틀
    var duoRoot: DuoRootViewController? { (viewIfLoaded?.window ?? OLPopup.keyWindow())?.rootViewController as? DuoRootViewController }

    /// 이 화면이 든 듀오 칸(칸 안에 띄운 화면이면 그 칸)
    var duoPane: DuoPaneViewController? {
        var v: UIViewController? = self
        while let c = v {
            if let pane = c as? DuoPaneViewController { return pane }
            v = c.parent ?? c.presentingViewController
        }
        return nil
    }

    /// 펼친 화면에서 덮는 화면(팝업 등)을 이 칸 안에서만 띄우게 바꾼다. 띄우기 직전에 부른다.
    /// 주 화면에서 띄우는 팝업은 접는 선 한쪽 반 안에(가운데 접는 선에 걸치지 않게).
    func duoFit(_ presented: UIViewController) {
        guard let pane = duoPane, pane.isSplit else { return }
        // 칸 안에 띄운 화면 위에 또 띄우면 = 그 화면 안에서
        var root: UIViewController = self
        while let p = root.parent, !(root is DuoPaneViewController) { root = p }
        if root !== pane { root.definesPresentationContext = true }
        // 칸 위에 덮기(over) — 아래 칸 화면을 떼지 않는다. 시트(.pageSheet 등)·사파리는 시스템 판 그대로 둔다(사파리를 칸에 넣으면 위 막대가 비치고 닫기 단추 자리가 어긋남).
        switch presented.modalPresentationStyle {
        case .fullScreen, .overFullScreen:
            presented.modalPresentationStyle = .overCurrentContext
            if root === pane, let insets = duoRoot?.popupInsets(for: pane), insets != .zero { presented.additionalSafeAreaInsets = insets }
        default: break
        }
    }

    /// 글쓰기·상세 띄우기 — 펼친 듀오에서 주 화면이 열면 오른쪽 상세 칸에, 그 밖은 평소처럼 맨 위 화면에서 띄움(상세 칸 안이면 그 칸 안에서).
    func duoPresent(_ vc: UIViewController) {
        if let duo = duoRoot, duo.isInMain(self), presentedViewController == nil, duo.showDetail(vc) { return }
        var top: UIViewController = self
        while let next = top.presentedViewController { top = next }
        top.duoFit(vc)
        top.present(vc, animated: true)
    }

    /// 듀오 상세 칸 첫 화면이면 왼쪽 위 ✕ — 왼쪽 단추를 스스로 고치는 화면(웹)이 비울 때 대신 넣는다
    func duoCloseItem() -> UIBarButtonItem? {
        guard let nav = navigationController, nav.viewControllers.first === self, let duo = duoRoot, duo.isInDetail(nav) else { return nil }
        return DuoRootViewController.closeItem(for: nav)
    }

    /// 상세 칸 안의 글쓰기면 칸을 닫는다(dismiss 대신) — 닫았으면 true
    func duoCloseIfDetail(animated: Bool) -> Bool {
        guard presentedViewController == nil, let duo = duoRoot else { return false }
        return duo.closeDetail(containing: self, animated: animated)
    }
}
