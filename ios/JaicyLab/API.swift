import Foundation

// MARK: - 서버 모델 (jaicylab.com /api/*)

struct GovProgram: Decodable, Hashable {
    let id: Int
    let title: String
    let org: String?
    let category: String?
    let tags: [String]?
    let startAt: String?
    let endAt: String?
    let dday: Int?
    let postedAt: String?
    let url: String
    let views: Int?
    let relevant: Bool?
    let isNew: Bool?
}

struct GovCategory: Decodable, Hashable {
    let name: String
    let count: Int
}

struct GovListResponse: Decodable {
    let items: [GovProgram]
    let total: Int
    let categories: [GovCategory]?
    let syncedAt: String?
}

struct MemberInfo: Codable, Equatable {
    let id: Int
    let provider: String
    let name: String?
    let email: String?
    let joinedAt: String?

    var providerLabel: String { provider == "apple" ? "Apple" : provider == "kakao" ? "카카오" : provider }
}

struct MeResponse: Decodable {
    let member: MemberInfo?
    let savedProgramIds: [Int]?
}

struct AuthResponse: Decodable {
    let token: String
    let member: MemberInfo
}

struct SavedProgram: Decodable, Hashable {
    let id: Int
    let title: String
    let org: String?
    let category: String?
    let url: String
    let startAt: String?
    let endAt: String?
    let dday: Int?
}

struct SavedResponse: Decodable { let items: [SavedProgram] }

struct InquiryItem: Decodable, Hashable {
    let id: Int
    let kind: String
    let memo: String?
    let createdAt: String
}

struct InquiriesResponse: Decodable { let items: [InquiryItem] }

private struct ErrorBody: Decodable { let error: String? }

enum APIError: LocalizedError {
    case http(Int, String?)
    case offline

    var status: Int? { if case .http(let code, _) = self { return code }; return nil }

    var errorDescription: String? {
        switch self {
        case .http(_, let message): return message ?? "잠시 후 다시 시도해 주세요."
        case .offline: return "인터넷에 연결할 수 없어요."
        }
    }
}

enum API {
    /// 로그인했으면 Bearer 토큰을 붙인다(쿠키 대신 — 웹뷰와 따로 놀아도 되도록).
    static func request<T: Decodable>(_ path: String, method: String = "GET", json: [String: Any]? = nil) async throws -> T {
        var req = URLRequest(url: Site.url(path, localized: false))
        req.httpMethod = method
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token = AuthManager.token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let json {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: json)
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch let error as URLError where [.notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost].contains(error.code) {
            throw APIError.offline
        }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw APIError.http(code, (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    struct OK: Decodable { let ok: Bool? }
}

enum DateText {
    /// "2026-12-17" → "12.17" (올해) / "2027.01.05"
    static func short(_ ymd: String?) -> String? {
        guard let ymd, ymd.count >= 10 else { return nil }
        let year = String(ymd.prefix(4))
        let md = ymd.dropFirst(5).prefix(5).replacingOccurrences(of: "-", with: ".")
        let thisYear = String(Calendar(identifier: .gregorian).component(.year, from: Date()))
        return year == thisYear ? md : "\(year).\(md)"
    }

    static func period(_ start: String?, _ end: String?) -> String? {
        switch (short(start), short(end)) {
        case let (s?, e?): return "\(s) ~ \(e)"
        case let (nil, e?): return "~ \(e)"
        case let (s?, nil): return "\(s) ~"
        default: return nil
        }
    }

    static func dday(_ value: Int?) -> String? {
        guard let value else { return nil }
        if value < 0 { return "마감" }
        return value == 0 ? "오늘 마감" : "D-\(value)"
    }
}
