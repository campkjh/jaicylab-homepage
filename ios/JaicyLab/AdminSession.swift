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

/// 팀 로그인 표(서버의 jl_admin 값) — 이 기기 키체인에만, 서버 주소마다 하나.
/// 예전에는 웹뷰 쿠키함에 뒀는데, 그러면 앱을 켤 때마다 WebKit 이 뜨기를 기다려 첫 화면이 늦었다.
@MainActor
enum AdminToken {
    private static let service = "com.jaicylab.app.admin-session"
    private static let movedKey = "JaicyLabAdminTokenMoved"
    private static var cached: String?
    private static var moving: Task<Void, Never>?

    private static var host: String { Site.origin.host?.lowercased() ?? "" }
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: host]
    }

    static func read() async -> String? {
        if !UserDefaults.standard.bool(forKey: movedKey) {
            let task = moving ?? Task { await move() }   // 여럿이 한꺼번에 물어도 한 번만
            moving = task
            await task.value
        }
        if let cached { return cached }
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        cached = String(data: data, encoding: .utf8)
        return cached
    }

    @discardableResult
    static func save(_ value: String) -> Bool {
        SecItemDelete(query as CFDictionary)
        var q = query
        q[kSecValueData as String] = Data(value.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        cached = value
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func delete() {
        cached = nil
        SecItemDelete(query as CFDictionary)
    }

    /// 처음 한 번 — 웹뷰 쿠키함의 로그인을 옮기고 거기서는 지운다. 지웠다 다시 깐 앱이면 앞에 남은 표도 여기서 버린다.
    /// 키체인에 못 넣었으면 쿠키를 그대로 두고 다음에 다시 옮긴다(로그인이 사라지지 않게).
    private static func move() async {
        delete()
        let store = WKWebsiteDataStore.default().httpCookieStore
        let old = await store.allCookies().filter { $0.name == "jl_admin" || $0.name == "jl_member" }
        let mine = old.first { c in
            let domain = c.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
            return c.name == "jl_admin" && (host == domain || host.hasSuffix("." + domain))
        }
        if let mine, !save(mine.value) { return }
        for c in old { await store.deleteCookie(c) }
        UserDefaults.standard.set(true, forKey: movedKey)
    }
}

/// 팀 어드민 로그인.
enum AdminSession {
    struct Me: Decodable {
        let name: String
        let position: String?
        let avatarUrl: String?
        /// 거래처 계정(메디니티) — 협업은 안 보인다
        let restricted: Bool?
    }

    /// 로그인한 팀원 정보. 로그인 표가 없거나 풀렸으면 401.
    @MainActor
    static func me() async throws -> Me {
        guard let token = await AdminToken.read() else { throw APIError.http(401, nil) }
        var req = URLRequest(url: Site.url("/api/admin/me", localized: false))
        req.timeoutInterval = 15
        req.httpShouldHandleCookies = false
        req.setValue("jl_admin=\(token)", forHTTPHeaderField: "Cookie")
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

    /// 승인 대기(가입 신청만 됐거나, 처음 소셜 로그인으로 신청이 만들어짐) — 화면은 안내 팝업으로 보여 준다
    struct PendingApproval: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    /// 원라인식 아이디·비밀번호 로그인(팀원 계정은 승인돼야 통과 · 기존 팀 계정은 아이디 = 이름). id 가 비면 예전 비밀번호만 로그인.
    @MainActor
    static func login(id: String, password: String) async throws -> String {
        var body: [String: Any] = ["password": password]
        if !id.isEmpty { body["id"] = id }
        return try await postForSession("/api/admin/login", json: body, bearer: nil)
    }

    /// (예전 호출 호환) 비밀번호만 — 기존 팀 계정(ADMIN_USERS)만 통과
    @MainActor
    static func login(password: String) async throws -> String { try await login(id: "", password: password) }

    /// Apple·카카오 — 고객 로그인으로 받은 회원 토큰을 팀원 세션으로 바꾼다(처음이면 승인 대기 신청 → PendingApproval)
    @MainActor
    static func social(memberToken: String) async throws -> String {
        try await postForSession("/api/admin/social", json: [:], bearer: memberToken)
    }

    /// 가입 신청(승인 대기) — 성공하면 그냥 끝(로그인은 승인 뒤)
    @MainActor
    static func signUp(loginId: String, password: String, name: String) async throws {
        let url = Site.url("/api/admin/signup", localized: false)
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.httpShouldHandleCookies = false
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["loginId": loginId, "password": password, "name": name])
        let (data, response): (Data, URLResponse)
        do { (data, response) = try await URLSession.shared.data(for: req) } catch { throw APIError.offline }
        struct Body: Decodable { let error: String? }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw APIError.http(code, (try? JSONDecoder().decode(Body.self, from: data))?.error) }
    }

    /// 로그인 응답 공통 — { name } + Set-Cookie(jl_admin) 값을 키체인에 넣는다
    @MainActor
    private static func postForSession(_ path: String, json: [String: Any], bearer: String?) async throws -> String {
        let url = Site.url(path, localized: false)
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.httpShouldHandleCookies = false
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let bearer { req.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }
        req.httpBody = try JSONSerialization.data(withJSONObject: json)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw APIError.offline
        }
        struct Body: Decodable { let name: String?; let error: String?; let pending: Bool? }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        let body = try? JSONDecoder().decode(Body.self, from: data)
        if body?.pending == true { throw PendingApproval(message: body?.error ?? "팀원 승인을 기다리고 있어요.") }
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
        _ = await AdminToken.read()   // 예전 쿠키를 옮기는 일이 아직이면 먼저 끝낸다(나중에 새 표를 덮지 않게)
        guard AdminToken.save(cookie.value) else { throw APIError.http(code, "로그인 정보를 저장하지 못했어요. 다시 시도해 주세요.") }
        return name
    }

    /// 이 기기의 로그인 표를 지운다(서명 값이라 지우면 끝).
    @MainActor
    static func signOut() async {
        AdmWork.forget()
        await AdminPush.didLogout()
        AdminToken.delete()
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

    struct Credential: Codable { let id: String; let password: String }

    /// (예전 호출 호환) 비밀번호만 보관
    @discardableResult
    static func save(_ password: String) -> Bool { save(id: "", password: password) }

    /// 아이디·비밀번호를 생체 인증 잠금으로 보관(넣을 때는 얼굴 확인을 묻지 않는다)
    @discardableResult
    static func save(id: String, password: String) -> Bool {
        guard let data = try? JSONEncoder().encode(Credential(id: id, password: password)) else { return false }
        SecItemDelete(baseQuery as CFDictionary)
        guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .biometryCurrentSet, nil) else { return false }
        var query = baseQuery
        query[kSecValueData as String] = data
        query[kSecAttrAccessControl as String] = access
        let ok = SecItemAdd(query as CFDictionary, nil) == errSecSuccess
        UserDefaults.standard.set(ok, forKey: flagKey)
        return ok
    }

    static func turnOff() {
        SecItemDelete(baseQuery as CFDictionary)
        UserDefaults.standard.set(false, forKey: flagKey)
    }

    /// 얼굴 확인 → 보관한 아이디·비밀번호. 사용자가 취소하면 .cancelled
    static func unlock() async throws -> Credential {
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
                if status == errSecSuccess, let data = item as? Data {
                    if let credential = try? JSONDecoder().decode(Credential.self, from: data) {
                        continuation.resume(returning: credential)
                    } else {
                        continuation.resume(returning: Credential(id: "", password: String(decoding: data, as: UTF8.self)))
                    }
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
