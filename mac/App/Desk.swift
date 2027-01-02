import AppKit
import SwiftUI
import UserNotifications

/// 화면 메뉴 — 웹 어드민 왼쪽 메뉴와 같은 차례
enum Page: String, CaseIterable, Identifiable {
    case home, schedule, projects, collab, accounts, quotes, contracts, phrases, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .home: "대시보드"
        case .schedule: "스케줄"
        case .projects: "프로젝트"
        case .collab: "협업"
        case .accounts: "계정"
        case .quotes: "견적함"
        case .contracts: "계약서"
        case .phrases: "자주쓰는말"
        case .settings: "설정"
        }
    }
    /// 메뉴 아이콘(웹 public/images/admin-menu) 바탕색
    var tint: UInt32 {
        switch self {
        case .home: 0xE8F1FF
        case .schedule: 0xE3F2FF
        case .projects: 0xFFF4D9
        case .collab: 0xE6F7EC
        case .accounts: 0xFFF0DC
        case .quotes: 0xE1F6F5
        case .contracts: 0xF0EBFF
        case .phrases: 0xE4F5FF
        case .settings: 0xEFF1F5
        }
    }
}

/// 프로그램 전체 상태: 로그인 · 지금 화면 · 창 안 팝업 · 알림글 · 실시간
@MainActor
@Observable
final class Desk {
    static let shared = Desk()

    enum Phase { case checking, out, ready }
    var phase: Phase = .checking
    var me = ""
    var position: String?
    var avatar: String?
    /// 거래처 계정(메디니티) — 협업은 안 보인다
    var restricted = false
    var pages: [Page] { Page.allCases.filter { $0 != .collab || !restricted } }

    var page: Page = Page(rawValue: UserDefaults.standard.string(forKey: "page") ?? "") ?? .schedule {
        didSet { UserDefaults.standard.set(page.rawValue, forKey: "page") }
    }
    /// 다른 화면에서 열어 달라고 한 것(프로젝트 번호 · 계약서 번호)
    var openProject: Int?
    var openContract: Int?
    /// 대시보드에서 넘어온 날짜 · 휴가 판
    var openDay: String?
    var openLeave = false
    /// ⌘N · ⌘F 를 지금 화면에 알린다
    private(set) var newTick = 0
    private(set) var findTick = 0

    // MARK: 팝업

    struct Sheet: Identifiable {
        let id = UUID()
        let width: CGFloat
        let content: AnyView
        /// 닫기 직전에 할 일(남은 저장 보내기)
        var onClose: () -> Void = {}
    }
    struct Ask: Identifiable {
        let id = UUID()
        var title: String
        var message: String?
        var fields: [(placeholder: String, value: String)] = []
        var confirm: String
        var danger = false
        var action: ([String]) -> Void
    }
    var sheet: Sheet?
    var ask: Ask?
    /// 지금 화면의 오른쪽 상세를 닫는 일(없으면 nil)
    @ObservationIgnored var closer: (() -> Void)?

    func present<V: View>(width: CGFloat, onClose: @escaping () -> Void = {}, @ViewBuilder _ content: () -> V) {
        sheet = Sheet(width: width, content: AnyView(content()), onClose: onClose)
    }

    func closeSheet() {
        guard let s = sheet else { return }
        NSApp.keyWindow?.makeFirstResponder(nil)   // 치던 칸을 먼저 저장
        s.onClose()
        sheet = nil
    }

    func confirm(_ title: String, _ message: String? = nil, yes: String = "삭제", danger: Bool = true, _ action: @escaping () -> Void) {
        ask = Ask(title: title, message: message, confirm: yes, danger: danger) { _ in action() }
    }

    func prompt(_ title: String, fields: [(placeholder: String, value: String)], yes: String = "저장", _ action: @escaping ([String]) -> Void) {
        ask = Ask(title: title, fields: fields, confirm: yes) { action($0.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }) }
    }

    /// Esc — 맨 위에 뜬 것부터 닫는다. 닫을 게 없으면 false
    func escape() -> Bool {
        if ask != nil { ask = nil; return true }
        if sheet != nil { closeSheet(); return true }
        if let closer { closer(); return true }
        return false
    }

    func newItem() { if sheet == nil, ask == nil, phase == .ready { newTick += 1 } }
    func find() { if sheet == nil, ask == nil, phase == .ready { findTick += 1 } }

    // MARK: 알림글

    struct Toast: Equatable {
        let id = UUID()
        let text: String, bad: Bool
        var undo: (() -> Void)?
        static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
    }
    var toast: Toast?

    func say(_ text: String, bad: Bool = false, undo: (() -> Void)? = nil) {
        let t = Toast(text: text, bad: bad, undo: undo)
        toast = t
        Task {
            try? await Task.sleep(for: .seconds(undo != nil ? 9 : bad ? 3.5 : 1.8))
            if toast == t { toast = nil }
        }
    }

    func copy(_ text: String?, _ what: String, secret: Bool = false) {
        guard let text, !text.isEmpty else { return say("\(what) 없음", bad: true) }
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(text, forType: .string)
        // 비밀번호는 클립보드 기록 프로그램에 남지 않게 표시하고 2분 뒤 지운다
        if secret {
            board.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
            let stamp = board.changeCount
            Task {
                try? await Task.sleep(for: .seconds(120))
                if board.changeCount == stamp { board.clearContents() }
            }
        }
        say("\(what) 복사됨")
    }

    /// 서버 일 하나 — 실패하면 알려 주고, 로그인이 풀렸으면 로그인 화면으로
    func run(_ work: @escaping () async throws -> Void, failed: (() -> Void)? = nil) {
        Task {
            do { try await work() } catch {
                handle(error)
                failed?()
            }
        }
    }

    func handle(_ error: Error, quiet: Bool = false) {
        if error is CancellationError { return }
        if let s = (error as? APIError)?.status, [0, 502, 503, 504].contains(s) { lost = true }
        if (error as? APIError)?.status == 401, phase == .ready {
            leave()
            say("로그인이 풀렸어요", bad: true)
        } else if !quiet {
            say(error.localizedDescription, bad: true)
        }
    }

    // MARK: 로그인

    func start() async {
        #if DEBUG
        if let t = ProcessInfo.processInfo.environment["JL_TOKEN"] { Vault.hold(t) }
        #endif
        guard Vault.token != nil else { phase = .out; return }
        await enter()
    }

    func enter() async {
        do {
            let m = try await API.call("GET", "/api/admin/me")
            me = m["name"].str
            position = m["position"].text
            avatar = m["avatarUrl"].text
            restricted = m["restricted"].bool
            if !pages.contains(page) { page = .schedule }
            phase = .ready
            startLive()
        } catch let error as APIError where error.status == 401 {
            leave()
        } catch {
            // 인터넷이 없으면 로그인은 두고 다시 해 본다
            say(error.localizedDescription, bad: true)
            try? await Task.sleep(for: .seconds(4))
            if phase == .checking { await enter() }
        }
    }

    func leave() {
        live?.cancel()
        live = nil
        Vault.save(nil)
        Work.shared.forget()
        Months.shared.forget()
        sheet = nil
        ask = nil
        me = ""
        avatar = nil
        position = nil
        phase = .out
    }

    // MARK: 실시간 — 표마다 '바뀜 번호'를 보고 바뀐 화면만 다시 받는다

    private var live: Task<Void, Never>?
    private var rev: [String: Int] = [:]
    private(set) var stamps: [String: Int] = [:]
    private let news = News()
    /// 끊겼었나 — 다시 이어지면 떠 있는 화면을 전부 다시 받는다(못 받은 화면이 빈 채로 남지 않게)
    @ObservationIgnored private var lost = false
    private var returns = 0

    func stamp(_ tables: [String]) -> Int { tables.reduce(returns) { $0 + (stamps[$1] ?? 0) } }

    /// 내가 바꾼 것 — 떠 있는 화면을 바로 다시 받는다
    func touch(_ tables: String...) { for t in tables { stamps[t, default: 0] += 1 } }

    private func startLive() {
        live?.cancel()
        rev = [:]
        news.reset(me: me)
        live = Task {
            while !Task.isCancelled {
                await pulse()
                try? await Task.sleep(for: .seconds(lost ? 3 : NSApp.isActive ? 4 : 15))
            }
        }
    }

    func pulse() async {
        guard phase == .ready else { return }
        do {
            let now = try await API.call("GET", "pulse")["rev"].object.compactMapValues(\.int)
            let first = rev.isEmpty
            let changed = now.filter { rev[$0.key] != $0.value }.map(\.key)
            rev = now
            if first { if lost { lost = false; returns += 1 }; await news.check(["schedule_events", "meal_entries", "medinity_quotes", "collab_reports"]); return }
            if lost { lost = false; returns += 1 } else { for t in changed { stamps[t, default: 0] += 1 } }
            await news.check(changed)
        } catch { handle(error, quiet: true) }
    }
}

/// 다른 팀원이 올린 새 일정 · 식단 · 견적 요청을 맥 알림으로
@MainActor
final class News {
    private var me = ""
    private var top: [String: Int] = [:]
    /// 이미 본 진행 보고(처음 받기 전이면 nil)
    private var reports: Set<Int>?

    func reset(me: String) {
        self.me = me
        top = [:]
        reports = nil
        #if !DEBUG   // 시험판은 맥에 알림 허락을 묻지 않는다
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        #endif
    }

    func check(_ tables: [String]) async {
        if tables.contains("schedule_events") || tables.contains("meal_entries") {
            let start = String(Day.today.prefix(7))
            var events: [Int: AdmJSON] = [:], meals: [Int: AdmJSON] = [:]
            for ym in [start, Day.shift(ym: start, 1)] {
                guard let cells = try? await API.call("GET", "schedule/month?ym=\(ym)")["month"]["cells"].array else { return }
                for c in cells {
                    for e in c["events"].array { events[e["id"].int ?? 0] = e }
                    for m in c["meals"].array { meals[m["id"].int ?? 0] = m }
                }
            }
            tell("event", events, by: "updated_by") { ("새 일정", "\(Day.short($0["event_date"].str)) \($0["title"].str)") }
            tell("meal", meals, by: "created_by") { ("새 식단", "\(Day.short($0["meal_date"].str)) \($0["title"].str)") }
        }
        if tables.contains("collab_reports") { await checkReports() }
        if tables.contains("medinity_quotes"), let list = try? await API.call("GET", "quotes")["quotes"].array {
            tell("quote", Dictionary(list.map { ($0["id"].int ?? 0, $0) }) { a, _ in a }, by: nil) {
                ("새 견적 요청", [$0["title"].text ?? $0["clinic_name"].text ?? $0["contact_name"].text, AdmTheme.won($0["total"].int)].compactMap { $0 }.joined(separator: " · "))
            }
        }
    }

    /// 전달받은 사람이 보낸 진행 보고
    private func checkReports() async {
        guard !Desk.shared.restricted, let home = try? await API.call("GET", "/api/admin/collab/home") else { return }
        var sent: [Int: AdmJSON] = [:]
        for id in Set(home["partners"].array.flatMap(CollabInfo.folders)) {
            guard let list = try? await API.call("GET", "/api/admin/collab/reports?client=\(id)")["reports"].array else { return }
            for r in list where r["status"].str == "submitted" { sent[r.id] = r }
        }
        if let old = reports {
            for (id, r) in sent where !old.contains(id) {
                let c = UNMutableNotificationContent()
                c.title = "진행 보고가 왔어요"
                c.body = [r["partnerName"].text, r["title"].text, r["progress"].int.map { "\($0)%" }].compactMap { $0 }.joined(separator: " · ")
                c.sound = .default
                c.userInfo = ["page": Page.collab.rawValue]
                try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "report-\(id)", content: c, trigger: nil))
            }
        }
        reports = (reports ?? []).union(sent.keys)
    }

    private func tell(_ kind: String, _ rows: [Int: AdmJSON], by: String?, _ text: (AdmJSON) -> (String, String)) {
        let best = rows.keys.max() ?? 0
        defer { top[kind] = max(top[kind] ?? 0, best) }
        guard let last = top[kind] else { return }
        for (id, row) in rows.sorted(by: { $0.key < $1.key }) where id > last {
            if let by, row[by].str == me { continue }
            let c = UNMutableNotificationContent()
            (c.title, c.body) = text(row)
            c.sound = .default
            c.userInfo = ["page": kind == "quote" ? Page.quotes.rawValue : Page.schedule.rawValue]
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "\(kind)-\(id)", content: c, trigger: nil))
        }
    }
}

/// 날짜는 전부 'YYYY-MM-DD' 글자
enum Day {
    private static let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = .current; c.locale = Locale(identifier: "ko_KR"); return c }()
    private static let fmt: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = cal; f.dateFormat = "yyyy-MM-dd"; return f }()
    static var today: String { fmt.string(from: Date()) }
    static func date(_ s: String) -> Date? { fmt.date(from: s) }
    static func iso(_ d: Date) -> String { fmt.string(from: d) }
    static func add(_ s: String, _ n: Int) -> String { date(s).flatMap { cal.date(byAdding: .day, value: n, to: $0) }.map(iso) ?? s }
    static func diff(_ a: String, _ b: String) -> Int {
        guard let x = date(a), let y = date(b) else { return 0 }
        return cal.dateComponents([.day], from: x, to: y).day ?? 0
    }
    static func weekday(_ s: String) -> Int { date(s).map { cal.component(.weekday, from: $0) - 1 } ?? 0 }
    /// 그 해 첫 평일(1월 1일은 공휴일이라 휴가로 세지 않는다)
    static func firstWorkday(_ year: Int) -> String {
        var day = "\(year)-01-02"
        while [0, 6].contains(weekday(day)) { day = add(day, 1) }
        return day
    }
    static let names = ["일", "월", "화", "수", "목", "금", "토"]
    /// 12.29
    static func short(_ s: String) -> String {
        let p = s.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? "\(p[1]).\(p[2])" : s
    }
    /// 2026년 12월 29일 (화)
    static func long(_ s: String) -> String {
        let p = s.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? "\(p[0])년 \(p[1])월 \(p[2])일 (\(names[weekday(s)]))" : s
    }
    /// 12월 29일(다른 해면 연도까지)
    static func word(_ s: String) -> String {
        let p = s.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? (s.prefix(4) == today.prefix(4) ? "" : "\(p[0])년 ") + "\(p[1])월 \(p[2])일" : s
    }
    /// 12월 29일
    static func month(_ s: String) -> String {
        let p = s.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? "\(p[1])월 \(p[2])일" : s
    }
    static func shift(ym: String, _ n: Int) -> String {
        let p = ym.split(separator: "-").compactMap { Int($0) }
        guard p.count == 2 else { return ym }
        let m = p[0] * 12 + p[1] - 1 + n
        return String(format: "%04d-%02d", m / 12, m % 12 + 1)
    }
    /// 그 달 달력 첫 칸(일요일)과 주 수
    static func grid(_ ym: String) -> (start: String, weeks: Int) {
        let first = ym + "-01", lead = weekday(first)
        let days = diff(first, shift(ym: ym, 1) + "-01")
        return (add(first, -lead), Int(ceil(Double(lead + days) / 7)))
    }
}
