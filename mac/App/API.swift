import AppKit
import AuthenticationServices
import Security

// 서버 연결 — 아이폰 앱과 같은 길(/api/admin/…). 로그인 표(jl_admin)는 이 맥의 키체인에만 둔다.

enum Site {
    static let origin: URL = {
        #if DEBUG
        if let s = ProcessInfo.processInfo.environment["JL_ORIGIN"], let u = URL(string: s) { return u }
        #endif
        return URL(string: "https://jaicylab.com")!
    }()

    static func url(_ path: String) -> URL { URL(string: path, relativeTo: origin)!.absoluteURL }
    static func image(_ s: String?) -> URL? { s.flatMap { $0.isEmpty ? nil : URL(string: $0, relativeTo: origin)?.absoluteURL } }
}

struct APIError: LocalizedError {
    let status: Int
    let message: String
    var pending = false
    var errorDescription: String? { message }
    static let offline = APIError(status: 0, message: "인터넷 연결을 확인해 주세요.")
}

enum Vault {
    private static let service = "com.jaicylab.mac.session"
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: Site.origin.host ?? "jaicylab"]
    }
    private static var cache: String?? = nil

    static var token: String? {
        if let cache { return cache }
        var q = query
        q[kSecReturnData as String] = true
        var item: CFTypeRef?
        let found = SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess ? (item as? Data).map { String(decoding: $0, as: UTF8.self) } : nil
        cache = .some(found)
        return found
    }

    #if DEBUG
    static func hold(_ token: String) { cache = .some(token) }
    #endif

    static func save(_ token: String?) {
        SecItemDelete(query as CFDictionary)
        cache = .some(token)
        guard let token else { return }
        var q = query
        q[kSecValueData as String] = Data(token.utf8)
        SecItemAdd(q as CFDictionary, nil)
    }
}

enum API {
    /// path 가 '/' 로 시작하면 그대로, 아니면 /api/admin/app/ 아래
    @discardableResult
    static func call(_ method: String, _ path: String, _ body: [String: Any]? = nil, wait: TimeInterval = 20) async throws -> AdmJSON {
        guard let token = Vault.token else { throw APIError(status: 401, message: "로그인이 필요해요.") }
        var req = request(method, path.hasPrefix("/") ? path : "/api/admin/app/" + path)
        req.timeoutInterval = wait
        req.setValue("jl_admin=\(token)", forHTTPHeaderField: "Cookie")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return try await send(req).0
    }

    private static func request(_ method: String, _ path: String) -> URLRequest {
        var req = URLRequest(url: Site.url(path))
        req.httpMethod = method
        req.timeoutInterval = 20
        req.httpShouldHandleCookies = false
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        return req
    }

    private static func send(_ req: URLRequest) async throws -> (AdmJSON, HTTPURLResponse) {
        let data: Data, response: URLResponse
        do { (data, response) = try await URLSession.shared.data(for: req) } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            throw APIError.offline
        }
        guard let http = response as? HTTPURLResponse else { throw APIError.offline }
        let json = AdmJSON(try? JSONSerialization.jsonObject(with: data))
        if json["pending"].bool { throw APIError(status: http.statusCode, message: json["error"].text ?? "팀원 승인을 기다리고 있어요.", pending: true) }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError(status: http.statusCode, message: json["error"].text ?? (http.statusCode >= 500 ? "서버에 문제가 생겼어요. 잠시 후 다시 해 주세요." : "처리하지 못했어요."))
        }
        return (json, http)
    }

    // MARK: 로그인

    private static func session(_ path: String, _ body: [String: Any], bearer: String? = nil) async throws {
        var req = request("POST", path)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let bearer { req.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (_, http) = try await send(req)
        let headers = Dictionary(uniqueKeysWithValues: http.allHeaderFields.compactMap { k, v in (k as? String).flatMap { k in (v as? String).map { (k, $0) } } })
        guard let cookie = HTTPCookie.cookies(withResponseHeaderFields: headers, for: Site.url(path)).first(where: { $0.name == "jl_admin" }) else {
            throw APIError(status: 0, message: "로그인 정보를 받지 못했어요. 다시 시도해 주세요.")
        }
        Vault.save(cookie.value)
    }

    static func login(id: String, password: String) async throws {
        try await session("/api/admin/login", id.isEmpty ? ["password": password] : ["id": id, "password": password])
    }

    static func signUp(id: String, password: String, name: String) async throws {
        var req = request("POST", "/api/admin/signup")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["loginId": id, "password": password, "name": name])
        _ = try await send(req)
    }

    /// 카카오 — 시스템 로그인 창에서 회원 표를 받아 팀원 로그인으로 바꾼다
    @MainActor
    static func kakao() async throws {
        let callback: URL = try await withCheckedThrowingContinuation { cont in
            let s = ASWebAuthenticationSession(url: Site.url("/api/auth/kakao/start?app=1"), callbackURLScheme: "jaicylab") { url, error in
                if let url { cont.resume(returning: url) } else { cont.resume(throwing: (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin ? CancellationError() : error ?? APIError.offline) }
            }
            s.presentationContextProvider = Anchor.shared
            Anchor.shared.session = s
            if !s.start() { cont.resume(throwing: APIError(status: 0, message: "로그인 창을 열지 못했어요.")) }
        }
        Anchor.shared.session = nil
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let error = items.first(where: { $0.name == "error" })?.value {
            if error == "cancelled" { throw CancellationError() }
            throw APIError(status: 0, message: "카카오 로그인에 실패했어요.")
        }
        guard let token = items.first(where: { $0.name == "token" })?.value else { throw APIError(status: 0, message: "카카오 로그인에 실패했어요.") }
        try await session("/api/admin/social", [:], bearer: token)
    }

    private final class Anchor: NSObject, ASWebAuthenticationPresentationContextProviding {
        static let shared = Anchor()
        var session: ASWebAuthenticationSession?
        func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { NSApp.keyWindow ?? NSApp.windows.first ?? ASPresentationAnchor() }
    }

    // MARK: 그림

    /// 그림 올리기 — folder = event | avatar | meal. 돌려주는 값 = 공개 주소
    static func upload(_ image: NSImage, folder: String) async throws -> String {
        guard let token = Vault.token, let jpeg = image.jpeg(maxSide: 1600) else { throw APIError(status: 400, message: "그림을 읽지 못했어요.") }
        let boundary = "jl-\(UUID().uuidString)"
        var body = Data()
        func add(_ s: String) { body.append(Data(s.utf8)) }
        add("--\(boundary)\r\nContent-Disposition: form-data; name=\"folder\"\r\n\r\n\(folder)\r\n")
        add("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"photo.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n")
        body.append(jpeg)
        add("\r\n--\(boundary)--\r\n")
        var req = request("POST", "/api/admin/upload")
        req.timeoutInterval = 60
        req.setValue("jl_admin=\(token)", forHTTPHeaderField: "Cookie")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        guard let url = try await send(req).0["url"].text else { throw APIError(status: 500, message: "올리지 못했어요.") }
        return url
    }
}

extension NSImage {
    func jpeg(maxSide: CGFloat) -> Data? {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let w = CGFloat(cg.width), h = CGFloat(cg.height), k = min(1, maxSide / max(w, h))
        guard let ctx = CGContext(data: nil, width: Int(w * k), height: Int(h * k), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.setFillColor(.white)
        ctx.fill(CGRect(x: 0, y: 0, width: w * k, height: h * k))
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w * k, height: h * k))
        return ctx.makeImage().flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .jpeg, properties: [.compressionFactor: 0.82]) }
    }
}

/// 그림 캐시(프로필 · 식단 사진 · 본문 그림)
@MainActor
enum Pictures {
    private static let cache = NSCache<NSURL, NSImage>()
    static func cached(_ url: URL) -> NSImage? { cache.object(forKey: url as NSURL) }
    static func load(_ url: URL) async -> NSImage? {
        if let hit = cached(url) { return hit }
        guard let (data, _) = try? await URLSession.shared.data(from: url), let image = NSImage(data: data) else { return nil }
        cache.setObject(image, forKey: url as NSURL)
        return image
    }
}
