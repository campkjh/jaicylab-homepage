import UIKit
import WebKit

/// 팀 어드민 모드. 팀 계정으로 로그인하면 앱 전체가 어드민 탭바(캘린더·계정·메모·견적함·마이페이지)로 바뀐다.
/// 다음 실행 때도 어드민으로 열리고(UserDefaults), 로그인이 풀리면 고객 화면의 어드민 로그인으로 돌아간다.
enum AppMode {
    private static let key = "JaicyLabAdminMode"
    static var isAdmin: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

/// 웹뷰의 팀 어드민 로그인(jl_admin 쿠키)을 네이티브 화면에서도 쓴다.
enum AdminSession {
    struct Me: Decodable {
        let name: String
        let position: String?
        let avatarUrl: String?
    }

    @MainActor
    private static func cookie() async -> HTTPCookie? {
        let host = Site.origin.host?.lowercased() ?? ""
        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        return cookies.first { c in
            let domain = c.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
            return c.name == "jl_admin" && (host == domain || host.hasSuffix("." + domain))
        }
    }

    /// 로그인한 팀원 정보. 쿠키가 없거나 풀렸으면 401.
    @MainActor
    static func me() async throws -> Me {
        guard let cookie = await cookie() else { throw APIError.http(401, nil) }
        var req = URLRequest(url: Site.url("/api/admin/me", localized: false))
        req.timeoutInterval = 15
        req.httpShouldHandleCookies = false
        req.setValue("jl_admin=\(cookie.value)", forHTTPHeaderField: "Cookie")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw APIError.offline
        }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw APIError.http(code, nil) }
        return try JSONDecoder().decode(Me.self, from: data)
    }

    /// 네이티브 로그인: 비밀번호를 서버(/api/admin/login)에 보내고, 받은 jl_admin 쿠키를
    /// 웹뷰 쿠키 저장소에 넣는다(어드민 웹 화면이 그대로 로그인된다). 돌려주는 값 = 팀원 이름.
    @MainActor
    static func login(password: String) async throws -> String {
        let url = Site.url("/api/admin/login", localized: false)
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.httpShouldHandleCookies = false
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["password": password])
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw APIError.offline
        }
        struct Body: Decodable { let name: String?; let error: String? }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        let body = try? JSONDecoder().decode(Body.self, from: data)
        guard (200..<300).contains(code), let name = body?.name, let http = response as? HTTPURLResponse else {
            throw APIError.http(code, body?.error)
        }
        var headers: [String: String] = [:]
        for (key, value) in http.allHeaderFields {
            if let key = key as? String, let value = value as? String { headers[key] = value }
        }
        guard let cookie = HTTPCookie.cookies(withResponseHeaderFields: headers, for: url).first(where: { $0.name == "jl_admin" }) else {
            throw APIError.http(code, "로그인 정보를 받지 못했어요. 다시 시도해 주세요.")
        }
        await WKWebsiteDataStore.default().httpCookieStore.setCookie(cookie)
        return name
    }

    /// 앱의 어드민 로그인 쿠키를 지운다(서명 쿠키라 지우면 끝).
    @MainActor
    static func signOut() async {
        let store = WKWebsiteDataStore.default().httpCookieStore
        for c in await store.allCookies() where c.name == "jl_admin" {
            await store.deleteCookie(c)
        }
    }
}

extension UIViewController {
    var sceneDelegate: SceneDelegate? {
        (view.window?.windowScene ?? UIApplication.shared.connectedScenes.first as? UIWindowScene)?.delegate as? SceneDelegate
    }
}

/// 팀 어드민 탭바. 홈 = 캘린더(스케줄). 앞 4개는 어드민 웹(앱 표시 html.jl-admin-app — 웹의 모바일 상단 바·옆 메뉴를 숨긴다),
/// 마이페이지는 네이티브.
final class AdminTabBarController: GlassTabBarController {
    private static let webSpecs: [(path: String, title: String, icon: String)] = [
        ("/admin/schedule", "캘린더", "TabAdminCalendar"),
        ("/admin/clients", "계정", "TabAdminAccount"),
        ("/admin/phrases", "메모", "TabAdminMemo"),
        ("/admin/quotes", "견적함", "TabAdminQuote"),
    ]

    private(set) var webTabs: [WebTabViewController] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        webTabs = Self.webSpecs.map { WebTabViewController(path: $0.path, title: $0.title, kind: .adminTab) }
        var specs: [(UIViewController, String, String)] = zip(webTabs, Self.webSpecs).map { ($0, $1.title, $1.icon) }
        specs.append((AdminMyViewController(), "마이페이지", "TabMy"))
        makeTabs(specs)
    }

    /// 바깥에서 들어온 어드민 링크를 알맞은 탭에서 연다(탭에 없는 화면은 지금 탭 위에 밀어 넣는다).
    func open(_ url: URL) {
        loadViewIfNeeded()
        let path = url.path
        if let index = Self.webSpecs.firstIndex(where: { path == $0.path || path.hasPrefix($0.path + "/") }) {
            (viewControllers?[index] as? UINavigationController)?.popToRootViewController(animated: false)
            selectedIndex = index
            updateTabBarTone()
            webTabs[index].load(url)
        } else {
            let page = WebTabViewController(path: path, title: nil, kind: .adminTab)
            page.load(url)
            (selectedViewController as? UINavigationController)?.pushViewController(page, animated: true)
        }
    }
}

/// 어드민 마이페이지(네이티브): 내 정보 / 어드민 메뉴(대시보드·프로젝트·계약서·설정) / 고객 화면 보기 / 로그아웃.
final class AdminMyViewController: UITableViewController, Reselectable {
    private enum Row {
        case profile
        case link(String, String, () -> Void)
        case signOut
    }

    private var sections: [(title: String?, footer: String?, rows: [Row])] = []
    private var me: AdminSession.Me?
    private var avatar: UIImage?
    private var loading = false

    init() {
        super.init(style: .insetGrouped)
        title = "마이페이지"
        navigationItem.largeTitleDisplayMode = .always
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationController?.navigationBar.prefersLargeTitles = true
        tableView.backgroundColor = Site.background
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        refreshControl = UIRefreshControl()
        refreshControl?.addTarget(self, action: #selector(pulled), for: .valueChanged)
        rebuild()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.navigationBar.overrideUserInterfaceStyle = .dark
        if me == nil { load() }
    }

    func reselect() {
        tableView.setContentOffset(CGPoint(x: 0, y: -tableView.adjustedContentInset.top), animated: true)
    }

    @objc private func pulled() { load() }

    private func load() {
        guard !loading else { return }
        loading = true
        Task {
            defer {
                loading = false
                refreshControl?.endRefreshing()
            }
            do {
                let info = try await AdminSession.me()
                me = info
                rebuild()
                await loadAvatar(info.avatarUrl)
            } catch let error as APIError where error.status == 401 {
                // 로그인이 풀렸다 → 고객 화면의 어드민 로그인으로
                sceneDelegate?.exitAdmin(openLogin: true)
            } catch {}
        }
    }

    private func loadAvatar(_ string: String?) async {
        guard let string, !string.isEmpty,
              let url = URL(string: string, relativeTo: Site.origin)?.absoluteURL,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: data) else { return }
        avatar = image
        rebuild()
    }

    private func rebuild() {
        sections = [
            (nil, nil, [.profile]),
            ("어드민", nil, [
                .link("대시보드", "square.grid.2x2", { [weak self] in self?.pushAdmin("/admin", title: "대시보드") }),
                .link("프로젝트", "folder", { [weak self] in self?.pushAdmin("/admin/projects", title: "프로젝트") }),
                .link("계약서", "signature", { [weak self] in self?.pushAdmin("/admin/contracts", title: "계약서") }),
                .link("설정", "gearshape", { [weak self] in self?.pushAdmin("/admin/settings", title: "설정") }),
            ]),
            (nil, "제이씨랩 홈페이지 화면(고객용 탭)으로 돌아가요. 팀 로그인은 그대로 남아요.", [
                .link("고객 화면 보기", "arrow.left.arrow.right", { [weak self] in self?.sceneDelegate?.exitAdmin(openLogin: false) }),
            ]),
            (nil, versionText, [.signOut]),
        ]
        tableView.reloadData()
    }

    private var versionText: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return "제이씨랩 \(v) (\(b))"
    }

    private func pushAdmin(_ path: String, title: String) {
        navigationController?.pushViewController(WebTabViewController(path: path, title: title, kind: .adminTab), animated: true)
    }

    private func confirmSignOut() {
        let sheet = UIAlertController(title: "로그아웃할까요?", message: "팀 어드민에서 로그아웃하고 고객 화면으로 돌아가요.", preferredStyle: .alert)
        sheet.addAction(UIAlertAction(title: "취소", style: .cancel))
        sheet.addAction(UIAlertAction(title: "로그아웃", style: .destructive) { [weak self] _ in
            Task {
                await AdminSession.signOut()
                self?.sceneDelegate?.exitAdmin(openLogin: false)
            }
        })
        present(sheet, animated: true)
    }

    // MARK: 표

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].rows.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { sections[section].title }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? { sections[section].footer }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        cell.accessoryType = .none
        cell.selectionStyle = .default
        var content: UIListContentConfiguration
        switch sections[indexPath.section].rows[indexPath.row] {
        case .profile:
            content = UIListContentConfiguration.subtitleCell()
            content.text = me.map { "\($0.name)님" } ?? "팀원"
            content.textProperties.font = .systemFont(ofSize: 20, weight: .bold)
            content.secondaryText = [me?.position, "제이씨랩 팀 어드민"].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · ")
            content.secondaryTextProperties.color = .secondaryLabel
            if let avatar {
                content.image = avatar
                content.imageProperties.maximumSize = CGSize(width: 48, height: 48)
                content.imageProperties.reservedLayoutSize = CGSize(width: 48, height: 48)
                content.imageProperties.cornerRadius = 24
            } else {
                content.image = UIImage(systemName: "person.crop.circle.fill")
                content.imageProperties.tintColor = Site.brand
                content.imageProperties.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 40)
            }
            content.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 14, leading: 0, bottom: 14, trailing: 0)
            cell.selectionStyle = .none
        case .link(let title, let icon, _):
            content = UIListContentConfiguration.cell()
            content.text = title
            content.image = UIImage(systemName: icon)
            content.imageProperties.tintColor = .label
            cell.accessoryType = .disclosureIndicator
        case .signOut:
            content = UIListContentConfiguration.cell()
            content.text = "로그아웃"
            content.textProperties.color = .systemRed
        }
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch sections[indexPath.section].rows[indexPath.row] {
        case .link(_, _, let action): action()
        case .signOut: confirmSignOut()
        case .profile: break
        }
    }
}
