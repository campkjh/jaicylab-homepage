import AuthenticationServices
import Security
import UIKit
import WebKit

extension Notification.Name {
    /// 로그인·로그아웃·관심 저장이 바뀌면 화면들이 다시 그린다.
    static let jlAuthChanged = Notification.Name("JLAuthChanged")
}

/// 고객 회원 로그인(카카오·Apple). 토큰은 Keychain 에, 같은 값을 웹뷰 쿠키(jl_member)로도 넣어
/// 웹 문의 양식이 회원 문의로 남게 한다.
@MainActor
final class AuthManager: NSObject {
    static let shared = AuthManager()

    nonisolated static var token: String? { Keychain.read() }

    private(set) var member: MemberInfo?
    private(set) var savedProgramIds: Set<Int> = []
    /// 서버에 카카오 키가 들어가 있을 때만 카카오 단추를 보인다(/api/auth/providers).
    private(set) var kakaoAvailable = false
    var isLoggedIn: Bool { Self.token != nil }

    private var appleContinuation: CheckedContinuation<ASAuthorization, Error>?
    private var webSession: ASWebAuthenticationSession?
    private weak var anchor: UIWindow?

    func restore() {
        syncCookie()
        Task { await loadProviders() }
        guard Self.token != nil else { return }
        Task { await refresh() }
    }

    private struct Providers: Decodable { let kakao: Bool? }

    func loadProviders() async {
        guard let p: Providers = try? await API.request("/api/auth/providers") else { return }
        let available = p.kakao ?? false
        if available != kakaoAvailable {
            kakaoAvailable = available
            notify()
        }
    }

    func refresh() async {
        guard Self.token != nil else { return }
        do {
            let me: MeResponse = try await API.request("/api/member/me")
            member = me.member
            savedProgramIds = Set(me.savedProgramIds ?? [])
            notify()
        } catch let error as APIError where error.status == 401 {
            clearLocal()
        } catch {}
    }

    // MARK: Apple

    func signInWithApple(from window: UIWindow?) async throws {
        anchor = window
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        let authorization = try await withCheckedThrowingContinuation { (cont: CheckedContinuation<ASAuthorization, Error>) in
            appleContinuation = cont
            controller.performRequests()
        }
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let tokenData = credential.identityToken,
              let identityToken = String(data: tokenData, encoding: .utf8) else {
            throw APIError.http(0, "Apple 로그인 정보를 받지 못했어요.")
        }
        // 이름은 처음 로그인할 때만 온다. 한국식으로 성+이름.
        let name = [credential.fullName?.familyName, credential.fullName?.givenName].compactMap { $0 }.joined()
        var body: [String: Any] = ["identityToken": identityToken]
        if !name.isEmpty { body["name"] = name }
        let res: AuthResponse = try await API.request("/api/auth/apple", method: "POST", json: body)
        store(res)
    }

    // MARK: Kakao — 시스템 브라우저 시트(ASWebAuthenticationSession)로 카카오 계정 로그인 후 jaicylab://auth 로 복귀

    func signInWithKakao(from window: UIWindow?) async throws {
        anchor = window
        let start = Site.url("/api/auth/kakao/start?app=1", localized: false)
        let callback: URL = try await withCheckedThrowingContinuation { cont in
            let session = ASWebAuthenticationSession(url: start, callbackURLScheme: "jaicylab") { url, error in
                if let url { cont.resume(returning: url) } else { cont.resume(throwing: error ?? APIError.http(0, nil)) }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            webSession = session
            if !session.start() { cont.resume(throwing: APIError.http(0, "로그인 창을 열지 못했어요.")) }
        }
        webSession = nil
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let error = items.first(where: { $0.name == "error" })?.value {
            if error == "cancelled" { throw CancellationError() }
            throw APIError.http(0, error == "unavailable" ? "카카오 로그인을 준비 중이에요. 잠시 후 다시 시도해 주세요." : "카카오 로그인에 실패했어요.")
        }
        guard let token = items.first(where: { $0.name == "token" })?.value else { throw APIError.http(0, "카카오 로그인에 실패했어요.") }
        Keychain.save(token)
        syncCookie()
        await refresh()
    }

    // MARK: 로그아웃·탈퇴·관심 저장

    func signOut() async {
        let _: API.OK? = try? await API.request("/api/member/logout", method: "POST")
        clearLocal()
    }

    func deleteAccount() async throws {
        let _: API.OK = try await API.request("/api/member/me", method: "DELETE")
        clearLocal()
    }

    /// 관심 목록에서 뺀다(마이 화면 밀어서 삭제).
    func removeSaved(_ programId: Int) async throws {
        let _: API.OK = try await API.request("/api/member/saved?programId=\(programId)", method: "DELETE")
        savedProgramIds.remove(programId)
        notify()
    }

    /// 저장 상태를 뒤집고 새 상태를 돌려준다.
    @discardableResult
    func toggleSaved(_ programId: Int) async throws -> Bool {
        if savedProgramIds.contains(programId) {
            let _: API.OK = try await API.request("/api/member/saved?programId=\(programId)", method: "DELETE")
            savedProgramIds.remove(programId)
        } else {
            let _: API.OK = try await API.request("/api/member/saved", method: "POST", json: ["programId": programId])
            savedProgramIds.insert(programId)
        }
        notify()
        return savedProgramIds.contains(programId)
    }

    // MARK: 내부

    private func store(_ res: AuthResponse) {
        Keychain.save(res.token)
        member = res.member
        syncCookie()
        notify()
        Task { await refresh() }
    }

    private func clearLocal() {
        Keychain.delete()
        member = nil
        savedProgramIds = []
        syncCookie()
        notify()
    }

    private func notify() { NotificationCenter.default.post(name: .jlAuthChanged, object: nil) }

    /// 웹뷰(같은 기본 저장소)에 회원 쿠키를 맞춰 둔다.
    private func syncCookie() {
        guard let host = Site.origin.host else { return }
        let store = WKWebsiteDataStore.default().httpCookieStore
        store.getAllCookies { cookies in
            for cookie in cookies where cookie.name == "jl_member" { store.delete(cookie) }
            guard let token = Self.token else { return }
            var props: [HTTPCookiePropertyKey: Any] = [
                .domain: host, .path: "/", .name: "jl_member", .value: token,
                .expires: Date().addingTimeInterval(60 * 60 * 24 * 400),
                HTTPCookiePropertyKey("HttpOnly"): "TRUE",
            ]
            if Site.origin.scheme == "https" { props[.secure] = "TRUE" }
            if let cookie = HTTPCookie(properties: props) { store.setCookie(cookie) }
        }
    }
}

extension AuthManager: ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding, ASWebAuthenticationPresentationContextProviding {
    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        MainActor.assumeIsolated {
            appleContinuation?.resume(returning: authorization)
            appleContinuation = nil
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        MainActor.assumeIsolated {
            let cancelled = (error as? ASAuthorizationError)?.code == .canceled
            appleContinuation?.resume(throwing: cancelled ? CancellationError() : error)
            appleContinuation = nil
        }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated { anchor ?? UIWindow() }
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated { anchor ?? UIWindow() }
    }
}

/// 회원 토큰 한 개만 담는 Keychain 칸.
enum Keychain {
    private static let service = "com.jaicylab.app.member"
    private static let account = "token"

    static func read() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ token: String) {
        delete()
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
            kSecValueData as String: Data(token.utf8),
        ]
        SecItemAdd(item as CFDictionary, nil)
    }

    static func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
