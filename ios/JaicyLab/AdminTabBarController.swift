import LocalAuthentication
import Security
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

/// Face ID(또는 Touch ID) 로그인. 비밀번호로 로그인한 뒤 켜면 그 비밀번호를 이 기기 키체인에 "생체 인증으로만 꺼낼 수 있게" 넣어 두고,
/// 다음부터 얼굴 확인 → 키체인 비밀번호 → 같은 /api/admin/login 으로 로그인한다(서버는 그대로).
/// 얼굴을 새로 등록하면 항목이 무효가 된다(.biometryCurrentSet) — 그때는 지우고 비밀번호로 다시 켜게 한다.
enum BiometricLogin {
    private static let service = "com.jaicylab.app.admin-login"
    private static let account = "team-admin"
    private static let flagKey = "JaicyLabAdminBiometric"
    private static let askedKey = "JaicyLabAdminBiometricAsked"

    enum Failure: LocalizedError {
        case cancelled
        case reset
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .cancelled: return nil
            case .reset: return "얼굴 정보가 바뀌어 \(BiometricLogin.name) 로그인이 꺼졌어요. 비밀번호로 로그인해 주세요."
            case .failed(let message): return message
            }
        }
    }

    private static var kind: LABiometryType {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return context.biometryType
    }

    static var isAvailable: Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) }
    static var name: String { kind == .touchID ? "Touch ID" : "Face ID" }
    static var symbol: String { kind == .touchID ? "touchid" : "faceid" }
    /// 켜져 있고 지금 쓸 수 있는지(얼굴 등록을 지웠으면 false)
    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: flagKey) && isAvailable }
    /// 로그인 뒤 "켤까요?"를 이미 물었는지 — 거절하면 다시 묻지 않는다(마이페이지에서 켤 수 있음)
    static var asked: Bool {
        get { UserDefaults.standard.bool(forKey: askedKey) }
        set { UserDefaults.standard.set(newValue, forKey: askedKey) }
    }

    private static var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    /// 비밀번호를 생체 인증 잠금으로 보관(넣을 때는 얼굴 확인을 묻지 않는다)
    @discardableResult
    static func save(_ password: String) -> Bool {
        SecItemDelete(baseQuery as CFDictionary)
        guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .biometryCurrentSet, nil) else { return false }
        var query = baseQuery
        query[kSecValueData as String] = Data(password.utf8)
        query[kSecAttrAccessControl as String] = access
        let ok = SecItemAdd(query as CFDictionary, nil) == errSecSuccess
        UserDefaults.standard.set(ok, forKey: flagKey)
        return ok
    }

    static func turnOff() {
        SecItemDelete(baseQuery as CFDictionary)
        UserDefaults.standard.set(false, forKey: flagKey)
    }

    /// 얼굴 확인 → 보관한 비밀번호. 사용자가 취소하면 .cancelled
    static func unlock() async throws -> String {
        let context = LAContext()
        context.localizedCancelTitle = "비밀번호로 로그인"
        context.localizedFallbackTitle = ""
        do {
            _ = try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "팀 어드민에 로그인해요")
        } catch {
            switch (error as? LAError)?.code {
            case .userCancel?, .appCancel?, .systemCancel?, .userFallback?:
                throw Failure.cancelled
            case .biometryLockout?:
                throw Failure.failed("\(name) 시도가 너무 많아 잠겼어요. 비밀번호로 로그인해 주세요.")
            default:
                throw Failure.failed("\(name)로 확인하지 못했어요. 비밀번호로 로그인해 주세요.")
            }
        }
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        query[kSecUseAuthenticationContext as String] = context  // 방금 확인한 얼굴로 바로 꺼낸다(두 번 묻지 않음)
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                var item: CFTypeRef?
                let status = SecItemCopyMatching(query as CFDictionary, &item)
                if status == errSecSuccess, let data = item as? Data, let password = String(data: data, encoding: .utf8) {
                    continuation.resume(returning: password)
                } else if status == errSecUserCanceled {
                    continuation.resume(throwing: Failure.cancelled)
                } else {
                    turnOff()
                    continuation.resume(throwing: Failure.reset)
                }
            }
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
        case biometric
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
        ]
        if BiometricLogin.isAvailable {
            sections.append(("로그인", "켜 두면 로그아웃한 뒤에도 비밀번호 없이 \(BiometricLogin.name)로 바로 로그인해요. 비밀번호는 이 기기에만 잠가 둬요.", [.biometric]))
        }
        sections += [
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

    @objc private func biometricSwitched(_ toggle: UISwitch) {
        guard toggle.isOn else {
            BiometricLogin.turnOff()
            return
        }
        // 켜려면 비밀번호를 한 번 확인해 그대로 보관한다
        let alert = UIAlertController(title: "\(BiometricLogin.name)로 로그인", message: "확인을 위해 비밀번호를 한 번 입력해 주세요.", preferredStyle: .alert)
        alert.addTextField { field in
            field.isSecureTextEntry = true
            field.textContentType = .password
            field.placeholder = "비밀번호"
        }
        alert.addAction(UIAlertAction(title: "취소", style: .cancel) { _ in toggle.setOn(false, animated: true) })
        alert.addAction(UIAlertAction(title: "켜기", style: .default) { [weak self, weak alert] _ in
            let password = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespaces) ?? ""
            Task {
                do {
                    guard !password.isEmpty else { throw APIError.http(400, "비밀번호를 입력해 주세요.") }
                    _ = try await AdminSession.login(password: password)
                    if !BiometricLogin.save(password) { throw APIError.http(0, "\(BiometricLogin.name)를 켜지 못했어요. 기기 암호가 설정돼 있는지 확인해 주세요.") }
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } catch {
                    toggle.setOn(false, animated: true)
                    let fail = UIAlertController(title: "켜지 못했어요", message: error.localizedDescription, preferredStyle: .alert)
                    fail.addAction(UIAlertAction(title: "확인", style: .default))
                    self?.present(fail, animated: true)
                }
            }
        })
        present(alert, animated: true)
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
        cell.accessoryView = nil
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
        case .biometric:
            content = UIListContentConfiguration.cell()
            content.text = "\(BiometricLogin.name)로 로그인"
            content.image = UIImage(systemName: BiometricLogin.symbol)
            content.imageProperties.tintColor = .label
            let toggle = UISwitch()
            toggle.isOn = BiometricLogin.isEnabled
            toggle.addTarget(self, action: #selector(biometricSwitched(_:)), for: .valueChanged)
            cell.accessoryView = toggle
            cell.selectionStyle = .none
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
        case .profile, .biometric: break
        }
    }
}
