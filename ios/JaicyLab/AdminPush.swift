import UIKit
import UserNotifications

/// 팀 어드민 푸시(새 일정·새 식단·새 견적서·팀원 가입 신청) — 로그인하면 알림 권한을 묻고 기기 토큰을 서버(/api/admin/push/register)에 올린다.
/// 알림을 누르면 data.path(어드민 경로)를 어드민 탭에서 연다. 로그아웃하면 토큰을 지운다.
enum AdminPush {
    private static let tokenKey = "JaicyLabAdminPushToken"

    /// 로그인 직후 — 처음이면 권한을 묻고, 허용돼 있으면 토큰을 다시 받는다
    static func didLogin() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            DispatchQueue.main.async { UIApplication.shared.registerForRemoteNotifications() }
        }
    }

    /// 이 기기 푸시 토큰(등록된 뒤에만)
    static var token: String? { UserDefaults.standard.string(forKey: tokenKey) }

    /// 앱 실행 때(어드민 모드면) — 권한이 있으면 토큰을 새로 받아 올린다(토큰은 바뀔 수 있다).
    /// 아직 안 물어본 기기(푸시 기능 전에 로그인해 둔 폰)는 지금 묻는다.
    static func refresh() {
        guard AppMode.isAdmin else { return }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                DispatchQueue.main.async { UIApplication.shared.registerForRemoteNotifications() }
            case .notDetermined:
                didLogin()
            default:
                break
            }
        }
    }

    static func didRegister(_ deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        UserDefaults.standard.set(token, forKey: tokenKey)
        Task { await send(method: "POST", token: token) }
    }

    /// 로그아웃 — 이 기기 토큰을 서버에서 지운다(쿠키를 지우기 전에 부른다)
    static func didLogout() async {
        guard let token = UserDefaults.standard.string(forKey: tokenKey) else { return }
        await send(method: "DELETE", token: token)
    }

    private static func send(method: String, token: String) async {
        var req = URLRequest(url: Site.url("/api/admin/push/register", localized: false))
        req.httpMethod = method
        req.timeoutInterval = 15
        req.httpShouldHandleCookies = false
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let cookie = await AdminSession.cookie() { req.setValue("jl_admin=\(cookie.value)", forHTTPHeaderField: "Cookie") }
        #if DEBUG
        let env = "sandbox"
        #else
        let env = "production"
        #endif
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["token": token, "env": env])
        _ = try? await URLSession.shared.data(for: req)
    }

    /// 알림 누름 → 어드민 경로
    static func path(from userInfo: [AnyHashable: Any]) -> String? {
        guard let path = userInfo["path"] as? String, path.hasPrefix("/admin") else { return nil }
        return path
    }
}

// MARK: - 실시간(남이 올린 것도 앱을 다시 켜지 않고 보이게)

extension Notification.Name {
    /// userInfo["tables"] = 바뀐 DB 표 이름들(Set<String>)
    static let admLiveChanged = Notification.Name("JaicyLabAdmLiveChanged")
}

/// 어드민 모드로 떠 있는 동안 4초마다 서버 '바뀜 번호'(/api/admin/app/pulse — DB 트리거가 표마다 올림)를 보고,
/// 바뀐 표가 있으면 .admLiveChanged 를 알린다 → 보고 있는 화면만 조용히 다시 받는다. 푸시가 와도 바로 한 번 본다.
@MainActor
enum AdmLive {
    private static var timer: Timer?
    private static var last: [String: Int]?
    private static var busy = false

    static func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { _ in
            Task { @MainActor in poll() }
        }
        poll()
    }

    static func stop() {
        timer?.invalidate()
        timer = nil
        last = nil
    }

    /// 지금 바로 한 번(푸시 받음 등)
    static func poke() { poll() }

    private static func poll() {
        guard !busy, timer != nil, AppMode.isAdmin, UIApplication.shared.applicationState == .active else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            guard let json = try? await AdmAPI.call("GET", "pulse"), json["rev"].exists else { return }
            let now = json["rev"].object.compactMapValues { $0.int }
            defer { last = now }
            guard let last else { return }
            let changed = Set(now.keys.filter { now[$0] != last[$0] })
            if !changed.isEmpty {
                NotificationCenter.default.post(name: .admLiveChanged, object: nil, userInfo: ["tables": changed])
            }
        }
    }
}
