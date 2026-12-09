import UIKit
import UserNotifications

/// 팀 어드민 푸시(새 식단·새 견적서·팀원 가입 신청) — 로그인하면 알림 권한을 묻고 기기 토큰을 서버(/api/admin/push/register)에 올린다.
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

    /// 앱 실행 때(어드민 모드면) — 권한이 이미 있으면 토큰을 새로 받아 올린다(토큰은 바뀔 수 있다)
    static func refresh() {
        guard AppMode.isAdmin else { return }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
            DispatchQueue.main.async { UIApplication.shared.registerForRemoteNotifications() }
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
