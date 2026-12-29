import UIKit

// 팀 어드민 캘린더(웹 /admin/schedule 네이티브판) — 모양은 원라인 사내 캘린더(office-calendar MonthPager·DaySheet) 그대로:
// 한 화면 달력(탭바 위까지 꽉) · 좌우로 밀어 달 넘김(속도·거리) · 날짜 누르면 달이 스프링으로 접히며(pc 0→1) 아래 그날 시트 ·
// 머리 왼쪽 달 알약 · 일정 막대 = 색 막대 + 짧은 글. 데이터 = /api/admin/app/schedule/*(웹 서버 액션과 같은 규칙 · 같은 DB).

// MARK: - 모델

struct AdmEvent {
    let id: Int
    var title: String
    /// 시작일
    var date: String
    /// 종료일(여러 날 일정만 — 하루짜리는 nil)
    var endDate: String?
    var time: String?
    var categoryId: Int?
    var categoryName: String?
    /// 휴가 칸에 저장된 값 — nil = 서버가 제목·카테고리를 보고 저절로 · "이름,이름" = 직접 고름 · "none" = 휴가 아님
    var leaveOf: String?
    /// 휴가 쓰는 사람들(서버가 정한 답)
    var leaveWho: [String]
    var color: String
    var bodyHTML: String?
    var updatedBy: String?
    var updatedAt: String?

    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0
        title = j["title"].str
        date = j["event_date"].str
        endDate = j["end_date"].text.flatMap { $0 > j["event_date"].str ? $0 : nil }
        time = j["event_time"].text
        categoryId = j["category_id"].int
        categoryName = j["category_name"].text
        leaveOf = j["leave_of"].text
        leaveWho = j["leave_who"].array.compactMap { $0.text }
        color = j["color"].text ?? "gray"
        bodyHTML = j["body_html"].string
        updatedBy = j["updated_by"].text
        updatedAt = j["updated_at"].text
    }

    /// 마지막 날(하루짜리는 시작일)
    var lastDate: String { endDate ?? date }

    func covers(_ day: String) -> Bool { day >= date && day <= lastDate }

    /// 길이를 지키며 며칠 옮긴다
    func shifted(_ days: Int) -> AdmEvent {
        var e = self
        e.date = AdmTheme.addDays(date, days)
        e.endDate = endDate.map { AdmTheme.addDays($0, days) }
        return e
    }

    /// 본문에 넣은 사진 주소(목록에서 사진 더미로 보여 준다)
    var imageURLs: [String] {
        guard let html = bodyHTML, html.contains("<img") else { return [] }
        let re = try? NSRegularExpression(pattern: "<img[^>]*?src\\s*=\\s*[\"']([^\"']+)[\"']", options: .caseInsensitive)
        let ns = html as NSString
        return re?.matches(in: html, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range(at: 1)) } ?? []
    }
}

struct AdmMeal {
    let id: Int
    var date: String
    var slot: String
    var title: String
    var memo: String?
    var imageURL: String?
    var kcal: Int?
    var createdBy: String?

    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0
        date = j["meal_date"].str
        slot = j["slot"].text ?? "lunch"
        title = j["title"].str
        memo = j["memo"].text
        imageURL = j["image_url"].text
        kcal = j["kcal"].int
        createdBy = j["created_by"].text
    }

    init(date: String, slot: String) {
        id = 0
        self.date = date
        self.slot = slot
        title = ""
    }
}

struct AdmDayTask {
    let id: Int
    let title: String
    let done: Bool
    let projectId: Int
    let projectName: String

    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0
        title = j["title"].str
        done = j["done"].bool
        projectId = j["project_id"].int ?? 0
        projectName = j["project_name"].str
    }
}

struct AdmDay {
    let date: String
    let day: Int
    let inMonth: Bool
    let isToday: Bool
    let holiday: String?
    let isSunday: Bool
    let isSaturday: Bool
    var events: [AdmEvent]
    var meals: [AdmMeal]
    var tasks: [AdmDayTask]

    init(_ j: AdmJSON) {
        date = j["date"].str
        day = j["day"].int ?? 0
        inMonth = j["inMonth"].bool
        isToday = j["isToday"].bool
        holiday = j["holiday"].text
        isSunday = j["isSunday"].bool
        isSaturday = j["isSaturday"].bool
        events = j["events"].array.map(AdmEvent.init)
        meals = j["meals"].array.map(AdmMeal.init).sorted { AdmMealSlot.order.firstIndex(of: $0.slot) ?? 9 < AdmMealSlot.order.firstIndex(of: $1.slot) ?? 9 }
        tasks = j["tasks"].array.map(AdmDayTask.init)
    }
}

struct AdmCategory {
    let id: Int
    let name: String
    let color: String
    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0
        name = j["name"].str
        color = j["color"].text ?? "gray"
    }
}

struct AdmStatus {
    let id: Int
    let key: String
    let label: String
    let color: String
    let isDone: Bool
    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0
        key = j["key"].str
        label = j["label"].str
        color = j["color"].text ?? "gray"
        isDone = j["is_done"].bool
    }
}

struct AdmTimeline {
    let id: Int
    let title: String
    let assignee: String?
    let status: String?
    let color: String
    let doneAt: String?
    let statusLabel: String?
    let statusColor: String?
    let statusIsDone: Bool

    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0
        title = j["title"].str
        assignee = j["assignee"].text
        status = j["status"].text
        color = j["color"].text ?? "gray"
        doneAt = j["done_at"].text
        statusLabel = j["status_label"].text
        statusColor = j["status_color"].text
        statusIsDone = j["status_is_done"].bool
    }
}

enum AdmMealSlot {
    static let order = ["breakfast", "lunch", "dinner", "snack"]
    static func label(_ slot: String) -> String {
        ["breakfast": "아침", "lunch": "점심", "dinner": "저녁", "snack": "간식"][slot] ?? "점심"
    }
    static func tone(_ slot: String) -> AdmTheme.Tone {
        AdmTheme.tone(["breakfast": "amber", "lunch": "green", "dinner": "indigo", "snack": "pink"][slot] ?? "green")
    }
}

/// 캘린더 메타(카테고리·상태·팀원) — 캘린더가 불러올 때마다 갱신, 편집 화면이 같이 쓴다.
enum AdmScheduleMeta {
    static var categories: [AdmCategory] = []
    static var statuses: [AdmStatus] = []
    static var admins: [String] = []
    static var leave: [AdmLeavePerson] = []
    static var me: String?

    @MainActor
    static func load() async throws -> [AdmTimeline] {
        let meta = try await AdmAPI.call("GET", "schedule/meta")
        categories = meta["categories"].array.map(AdmCategory.init)
        statuses = meta["statuses"].array.map(AdmStatus.init)
        admins = meta["admins"].array.compactMap { $0.text }
        leave = AdmLeavePerson.list(meta["leave"])
        me = meta["me"].text
        return meta["timelines"].array.map(AdmTimeline.init)
    }
}

extension AdmDay {
    /// 아직 못 불러온 달 — 날짜 칸만(배치가 덜컥이지 않게)
    init(date: String, day: Int, inMonth: Bool, isToday: Bool, weekday: Int) {
        self.date = date
        self.day = day
        self.inMonth = inMonth
        self.isToday = isToday
        holiday = nil
        isSunday = weekday == 0
        isSaturday = weekday == 6
        events = []
        meals = []
        tasks = []
    }
}

// MARK: - 원라인 캘린더 값(녹화 실측 · 다크/라이트)

enum AdmCal {
    static let rowCompact: CGFloat = 54
    static let barTop: CGFloat = 26
    static let lane: CGFloat = 18
    static let dowH: CGFloat = 24
    static let compactGap: CGFloat = 24

    static var bg: UIColor { AdmThemes.page }   // 테마 page 물(기본 = 흰색)
    /// 테마 그림 위 옅은 막 — 라이트 = 흰 물, 다크 = 검은 물(숫자·막대가 읽히게)
    static let veil = UIColor { $0.userInterfaceStyle == .dark ? UIColor.black.withAlphaComponent(0.55) : UIColor.white.withAlphaComponent(0.45) }
    static let line = AdmTheme.dyn(0x1A2440, 0xF0F1F3)
    static let sheet = AdmTheme.dyn(0x131B30, 0xFFFFFF)
    static let sheetLine = AdmTheme.dyn(0x1F2A45, 0xEEF0F2)
    static let num = AdmTheme.dyn(0xD2D9E6, 0x333D4B)
    static let sun = AdmTheme.dyn(0xEE6B53, 0xF04452)
    static var todayBg: UIColor { AdmThemes.solid }   // 테마 강조
    static let ring = AdmTheme.dyn(0x586172, 0x8B95A1)
    static let handle = AdmTheme.dyn(0x535C6B, 0xD1D6DB)
    static let chipLine = AdmTheme.dyn(0x353F55, 0xD1D6DB)

    /// 막대 색(원라인 캘린더 팔레트 — 흰 글씨가 읽히는 진한 색)
    static func bar(_ name: String?) -> UIColor {
        switch name {
        case "blue": return AdmTheme.dyn(0x2D93F7, 0x3182F6)
        case "green": return AdmTheme.dyn(0x2FB55A, 0x20B26C)
        case "red": return UIColor(admHex: 0xF37368)
        case "amber": return UIColor(admHex: 0xF0A800)
        case "purple": return AdmTheme.dyn(0x9B7BF5, 0x8E6CEF)
        case "teal": return AdmTheme.dyn(0x00BEC4, 0x00B8BE)
        case "pink": return UIColor(admHex: 0xEC6FA8)
        default: return AdmTheme.dyn(0x6F7A90, 0x8B95A1)
        }
    }

    static func mealColor(_ slot: String) -> UIColor {
        bar(["breakfast": "amber", "lunch": "teal", "dinner": "purple", "snack": "pink"][slot])
    }

    /// 손 뗄 때 넘길 방향(1 다음 달 · -1 이전 달 · 0 제자리) — 원라인 flickDir 그대로(v = pt/ms)
    static func flickDir(dx: CGFloat, v: CGFloat, w: CGFloat) -> Int {
        if abs(v) > 0.45 {
            if abs(dx) > 4, (dx < 0) != (v < 0) { return 0 }
            return v < 0 ? 1 : -1
        }
        if abs(dx) > w * 0.22 { return dx < 0 ? 1 : -1 }
        return 0
    }

    static func shift(_ ym: String, _ delta: Int) -> String {
        let parts = ym.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return ym }
        var y = parts[0]
        var m = parts[1] + delta
        while m < 1 { m += 12; y -= 1 }
        while m > 12 { m -= 12; y += 1 }
        return String(format: "%04d-%02d", y, m)
    }

    /// 일요일 시작 달 칸(웹 calendar.ts gridRange 와 같은 수)
    static func localGrid(_ ym: String, today: String) -> [AdmDay] {
        guard let first = AdmTheme.dayFormatter.date(from: ym + "-01") else { return [] }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let lead = cal.component(.weekday, from: first) - 1
        let daysIn = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        let count = Int(ceil(Double(lead + daysIn) / 7)) * 7
        return (0..<count).compactMap { i in
            guard let d = cal.date(byAdding: .day, value: i - lead, to: first) else { return nil }
            let iso = AdmTheme.dayFormatter.string(from: d)
            return AdmDay(date: iso, day: cal.component(.day, from: d), inMonth: iso.hasPrefix(ym), isToday: iso == today, weekday: i % 7)
        }
    }

    static func title(_ ym: String, today: String) -> String {
        let parts = ym.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return ym }
        return String(parts[0]) == today.prefix(4) ? "\(parts[1])월" : "\(parts[0])년 \(parts[1])월"
    }

    static func dayTitle(_ iso: String) -> String {
        guard let date = AdmTheme.dayFormatter.date(from: iso) else { return iso }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.timeZone = TimeZone(identifier: "Asia/Seoul")
        f.dateFormat = "M월 d일 EEEE"
        return f.string(from: date)
    }

    static func timeLabel(_ hhmm: String?) -> String? {
        guard let hhmm, let d = AdmTheme.timeFormatter.date(from: hhmm) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.timeZone = TimeZone(identifier: "Asia/Seoul")
        f.dateFormat = "a h:mm"
        return f.string(from: d)
    }
}

/// 달 칸·날 시트에 그리는 한 줄(일정 · 식단 · 할 일 · 공휴일)
struct AdmCalItem {
    enum Kind {
        case holiday
        case event(AdmEvent)
        case meal(AdmMeal)
        case task(AdmDayTask)
    }

    let key: String
    let title: String
    let sub: String
    let pill: String?
    let color: UIColor
    let icon: String
    let done: Bool
    let kind: Kind

    /// 여러 날 일정이면 그 일정(띠로 그린다)
    var band: AdmEvent? {
        if case .event(let e) = kind, e.endDate != nil { return e }
        return nil
    }
}

/// 한 주(7칸) 안 띠 한 조각의 자리 — 칸 from...to, 줄 lane
struct AdmCalBand {
    let item: AdmCalItem
    let event: AdmEvent
    let lane: Int
    let from: Int
    let to: Int
}

enum AdmCalLanes {
    /// 띠를 먼저(먼저 시작한 것 · 긴 것부터) 앉히고, 하루짜리는 날마다 남은 줄을 위에서부터 채운다(웹 event-span.ts weekLanes 와 같다).
    /// lanes[칸][몇 번째 줄 글] = 줄 번호
    static func layout(week: [String], items: [[AdmCalItem]]) -> (bands: [AdmCalBand], lanes: [[Int]]) {
        var seen: [Int: (AdmCalItem, AdmEvent)] = [:]
        for day in items { for it in day { if let e = it.band { seen[e.id] = (it, e) } } }
        let list = seen.values.sorted { a, b in
            if a.1.date != b.1.date { return a.1.date < b.1.date }
            if a.1.lastDate != b.1.lastDate { return a.1.lastDate > b.1.lastDate }
            return a.1.id < b.1.id
        }
        var taken: [[Bool]] = []
        func seat(_ from: Int, _ to: Int) -> Int {
            var lane = 0
            while lane < taken.count, (from...to).contains(where: { taken[lane][$0] }) { lane += 1 }
            if lane == taken.count { taken.append(Array(repeating: false, count: week.count)) }
            for i in from...to { taken[lane][i] = true }
            return lane
        }
        var laneOf: [Int: Int] = [:]
        var bands: [AdmCalBand] = []
        for (it, e) in list {
            guard let from = week.firstIndex(where: { e.covers($0) }), let to = week.lastIndex(where: { e.covers($0) }) else { continue }
            let lane = seat(from, to)
            laneOf[e.id] = lane
            bands.append(AdmCalBand(item: it, event: e, lane: lane, from: from, to: to))
        }
        let lanes = items.enumerated().map { i, day in
            day.map { it in it.band.flatMap { laneOf[$0.id] } ?? seat(i, i) }
        }
        return (bands, lanes)
    }
}

extension AdmDay {
    static func eventItem(_ e: AdmEvent) -> AdmCalItem {
        let range = e.endDate.map { "\(AdmTheme.shortDay(e.date)) – \(AdmTheme.shortDay($0))" }
        let sub = [range, AdmCal.timeLabel(e.time) ?? (range == nil ? "하루 종일" : nil), e.updatedBy].compactMap { $0 }.joined(separator: " · ")
        return AdmCalItem(key: "e-\(e.id)", title: e.title, sub: sub, pill: e.categoryName, color: AdmCal.bar(e.color), icon: "AdmCalendarCheck", done: false, kind: .event(e))
    }

    var calItems: [AdmCalItem] {
        var out: [AdmCalItem] = []
        if let holiday {
            out.append(AdmCalItem(key: "h-\(date)", title: holiday, sub: "대한민국 공휴일", pill: nil, color: AdmCal.sun, icon: "AdmFlag", done: false, kind: .holiday))
        }
        // 띠(여러 날) 먼저, 그다음 시간 순
        for e in events.sorted(by: { ($0.endDate == nil ? 1 : 0, $0.time ?? "99", $0.id) < ($1.endDate == nil ? 1 : 0, $1.time ?? "99", $1.id) }) {
            out.append(Self.eventItem(e))
        }
        for m in meals {
            let sub = [AdmMealSlot.label(m.slot), m.kcal.map { "\($0)kcal" }, m.createdBy].compactMap { $0 }.joined(separator: " · ")
            out.append(AdmCalItem(key: "m-\(m.id)", title: m.title, sub: sub, pill: nil, color: AdmCal.mealColor(m.slot), icon: "AdmMeal", done: false, kind: .meal(m)))
        }
        for t in tasks {
            out.append(AdmCalItem(key: "t-\(t.id)", title: t.title, sub: "마감 · \(t.projectName)", pill: nil, color: AdmCal.bar("gray"), icon: "AdmTask", done: t.done, kind: .task(t)))
        }
        return out
    }
}

// MARK: - 홈(캘린더) 탭

final class AdminScheduleViewController: UIViewController, Reselectable, UITableViewDataSource, UITableViewDelegate {
    private var today = AdmTheme.todayISO()
    private var month = String(AdmTheme.todayISO().prefix(7))
    private var selected = AdmTheme.todayISO()
    private var cache: [String: [AdmDay]] = [:]
    private var dayItems: [AdmCalItem] = []

    private let dow = UIStackView()
    private let dowLine = UIView()
    private let pager = AdmCalPager()
    private let backdrop = UIImageView()
    private var staleNeighbors = false
    private let backdropVeil = UIView()
    private let sheet = AdmDaySheetView()
    /// 목록이 전체 화면이 되면 머리 뒤까지 목록 바탕으로 채운다
    private let sheetCap = UIView()
    private let todayButton = UIButton(type: .system)
    private let addButton = UIButton(type: .system)
    private let monthButton = UIButton(type: .system)
    private var toggleItem: UIBarButtonItem!

    /// 0 = 달 전체 · 1 = 접힌 달 + 그날 목록 · 2 = 그날 목록이 화면 전체
    private var p: CGFloat = 0
    private var compact = false
    private var full = false
    private var sheetOn = false
    private var spring: AdmSpring?
    private var dragStart: (y: CGFloat, p: CGFloat, stop: CGFloat)?
    private var listDrag = false
    private var listFromTop = false

    private var timer: Timer?
    private var loading = false
    private var hasLoaded = false

    // 끌어 놓기(웹 ScheduleCalendar 와 같은 이동 · 식단은 같은 때가 있으면 맞바꿈)
    private struct Drag {
        let item: AdmCalItem
        let from: String
        let ghost: UIView
        var target: String?
        var edge: Int = 0
        var edgeSince: CFTimeInterval = 0
    }
    private var drag: Drag?
    private var edgeTimer: Timer?
    /// 듀오 펼친 화면: 오른쪽 상세 칸에 연 그날 목록
    private weak var dayDetail: AdminDayViewController?

    init() {
        super.init(nibName: nil, bundle: nil)
        title = "홈"
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.backButtonDisplayMode = .minimal
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AdmCal.bg
        view.clipsToBounds = true
        navigationItem.title = ""

        // 배경 = 테마 그림(맞춤 설정 › 테마 카드와 같은 그림) + 글씨가 읽히는 옅은 막
        backdrop.image = UIImage(named: "Theme-\(AdmThemes.current.id)")
        backdrop.contentMode = .scaleAspectFill
        backdrop.clipsToBounds = true
        backdropVeil.backgroundColor = AdmCal.veil
        view.addSubview(backdrop)
        view.addSubview(backdropVeil)

        // 머리 왼쪽 = 달 알약(누르면 달 고르기) · 오른쪽 = 접기/펴기 · 타임라인
        var pill = UIButton.Configuration.plain()
        pill.image = AdmTheme.icon("AdmArrowDown")
        pill.imagePlacement = .trailing
        pill.imagePadding = 3
        pill.preferredSymbolConfigurationForImage = nil
        pill.baseForegroundColor = AdmTheme.ink
        pill.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 6)
        monthButton.configuration = pill
        monthButton.showsMenuAsPrimaryAction = true
        monthButton.menu = UIMenu(children: [UIDeferredMenuElement.uncached { [weak self] done in done(self?.monthMenu() ?? []) }])
        navigationItem.leftBarButtonItem = UIBarButtonItem(customView: monthButton)
        toggleItem = AdmTheme.iconButton("AdmDocument", label: "그날 일정 보기", target: self, action: #selector(toggleFold))
        let timeline = AdmTheme.iconButton("AdmTimeline", label: "타임라인", target: self, action: #selector(openTimelines))
        let leave = UIBarButtonItem(image: AdmGlass.symbol("beach.umbrella", 17), style: .plain, target: self, action: #selector(openLeave))
        leave.accessibilityLabel = "휴가"
        navigationItem.rightBarButtonItems = [timeline, leave, toggleItem]

        // 요일 줄
        dow.axis = .horizontal
        dow.distribution = .fillEqually
        for (i, name) in ["일", "월", "화", "수", "목", "금", "토"].enumerated() {
            let l = UILabel()
            l.text = name
            l.textAlignment = .center
            l.font = AdmType.caption
            l.textColor = i == 0 ? AdmCal.sun : AdmTheme.inkMuted
            dow.addArrangedSubview(l)
        }
        dow.backgroundColor = backdrop.image == nil ? AdmCal.bg : .clear
        dowLine.backgroundColor = AdmCal.line
        view.addSubview(pager)
        view.addSubview(dow)
        view.addSubview(dowLine)

        pager.onPick = { [weak self] d in self?.pick(d) }
        pager.onSwipe = { [weak self] dir in self?.swipeMonth(dir) }
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(holdOnGrid(_:)))
        hold.minimumPressDuration = 0.35
        pager.addGestureRecognizer(hold)

        // 날 시트
        sheet.isHidden = true
        sheet.table.dataSource = self
        sheet.table.delegate = self
        sheet.onAdd = { [weak self] in self?.addTapped() }
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        sheet.handleZone.addGestureRecognizer(pan)
        sheet.handleZone.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapHandle)))
        sheetCap.backgroundColor = AdmCal.sheet
        sheetCap.isUserInteractionEnabled = false
        sheetCap.alpha = 0
        view.addSubview(sheetCap)
        sheet.table.panGestureRecognizer.addTarget(self, action: #selector(listPan(_:)))
        let rowHold = UILongPressGestureRecognizer(target: self, action: #selector(holdOnRow(_:)))
        rowHold.minimumPressDuration = 0.35
        sheet.table.addGestureRecognizer(rowHold)
        view.addSubview(sheet)

        // 떠 있는 단추(오늘 · +)
        todayButton.configuration = AdmGlass.config("오늘")
        todayButton.addAction(UIAction { [weak self] _ in self?.goToday() }, for: .touchUpInside)
        addButton.configuration = AdmGlass.config(icon: AdmTheme.icon("AdmPlus"), side: 0)
        addButton.accessibilityLabel = "일정·식단 추가"
        // 누르면 단추에서 시스템 유리 메뉴가 펼쳐진다
        addButton.menu = UIMenu(children: [UIDeferredMenuElement.uncached { [weak self] done in done(self?.addMenu() ?? []) }])
        addButton.showsMenuAsPrimaryAction = true
        view.addSubview(todayButton)
        view.addSubview(addButton)

        NotificationCenter.default.addObserver(self, selector: #selector(becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(liveChanged(_:)), name: .admLiveChanged, object: nil)
        updateHead()
        applyMonths()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.navigationBar.overrideUserInterfaceStyle = .unspecified
        let now = AdmTheme.todayISO()
        if now != today {  // 자정이 지났으면 오늘 표시를 옮긴다
            today = now
            cache.removeAll()
            applyMonths()
        }
        refresh(silent: hasLoaded)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        timer?.invalidate()
        timer = nil
    }

    deinit {
        timer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    private func tick() {
        guard UIApplication.shared.applicationState == .active, presentedViewController == nil, view.window != nil,
              !pager.isBusy, dragStart == nil, spring == nil else { return }
        refresh(silent: true)
    }

    @objc private func becameActive() {
        guard view.window != nil, hasLoaded else { return }
        refresh(silent: true)
    }

    private static let liveTables: Set<String> = ["schedule_events", "meal_entries", "schedule_timelines", "event_categories", "timeline_statuses", "projects", "project_tasks"]

    /// 실시간 — 남이 일정·식단을 고치면 이번 달과 옆 달을 다시 받는다(보이지 않는 달 캐시는 버림)
    @objc private func liveChanged(_ note: Notification) {
        guard let changed = note.userInfo?["tables"] as? Set<String>, !Self.liveTables.isDisjoint(with: changed) else { return }
        let keep: Set<String> = [AdmCal.shift(month, -1), month, AdmCal.shift(month, 1)]
        cache = cache.filter { keep.contains($0.key) }
        staleNeighbors = true
        guard view.window != nil, hasLoaded else { return }
        tick()
    }

    func reselect() {
        if compact { animTo(0) } else { goToday() }
    }

    // MARK: 배치

    private var safeTop: CGFloat { view.safeAreaInsets.top }
    private var safeBottom: CGFloat { view.safeAreaInsets.bottom }
    private var gridTop: CGFloat { safeTop + AdmCal.dowH }
    private var gridH: CGFloat { max(0, view.bounds.height - gridTop - safeBottom) }
    private var rows: Int { max(1, (cache[month] ?? AdmCal.localGrid(month, today: today)).count / 7) }
    private var compactH: CGFloat { CGFloat(rows) * AdmCal.rowCompact + AdmCal.compactGap }
    private var travel: CGFloat { max(80, gridH - compactH) }
    /// 반쯤 열린 목록 → 전체 화면까지 올라가는 길이
    private var rise: CGFloat { max(80, AdmCal.dowH + compactH) }

    /// 달력 칸·단추를 놓는 가로 범위 = 안전 영역 안(듀오: 오른쪽 세로 막대 띠 · 상세 칸이 열리면 접는 선 왼쪽까지). 바탕 그림은 끝까지.
    private var contentX: CGFloat { view.safeAreaInsets.left }
    private var contentW: CGFloat { max(0, view.bounds.width - view.safeAreaInsets.left - view.safeAreaInsets.right) }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        view.setNeedsLayout()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let x = contentX, w = contentW
        backdrop.frame = view.bounds
        backdropVeil.frame = view.bounds
        dow.frame = CGRect(x: x, y: safeTop, width: w, height: AdmCal.dowH)
        dowLine.frame = CGRect(x: x, y: safeTop + AdmCal.dowH, width: w, height: 1 / max(1, view.traitCollection.displayScale))
        pager.frame = CGRect(x: x, y: gridTop, width: w, height: gridH)
        let tw = max(64, todayButton.intrinsicContentSize.width)
        todayButton.frame = CGRect(x: x + (w - tw) / 2, y: view.bounds.height - safeBottom - 24 - AdmMetric.smallH, width: tw, height: AdmMetric.smallH)
        addButton.frame = CGRect(x: x + w - AdmMetric.side - AdmMetric.buttonH, y: view.bounds.height - safeBottom - 16 - AdmMetric.buttonH, width: AdmMetric.buttonH, height: AdmMetric.buttonH)
        layoutSheet()
        sheet.table.contentInset.bottom = safeBottom + 84
        sheet.table.verticalScrollIndicatorInsets.bottom = safeBottom + 20
    }

    private func layoutSheet() {
        let pc = min(1, max(0, p))
        let up = min(1, max(0, p - 1))
        let lift = p > 2 ? min(24, (p - 2) * rise) : 0
        let y = gridTop + gridH * (1 - pc) + compactH * pc - rise * up - lift
        sheet.frame = CGRect(x: 0, y: y, width: view.bounds.width, height: max(0, view.bounds.height - y))
        let cover = max(0, (up - 0.6) / 0.4)
        sheetCap.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: max(0, y))
        sheetCap.alpha = cover
        sheet.layer.shadowOpacity = Float(0.06 * (1 - cover))
    }

    // MARK: 접기(pc) — 손가락·스프링이 직접 움직인다

    private func setP(_ value: CGFloat) {
        p = value
        pager.pc = min(1, max(0, value))
        layoutSheet()
    }

    private func animTo(_ target: CGFloat, velocity: CGFloat = 0) {
        spring?.stop()
        if target > 0 {
            let opening = !compact
            compact = true
            sheetOn = true
            sheet.isHidden = false
            if opening { reloadSheet(animated: true) }
        } else {
            compact = false
        }
        full = target == 2
        sheet.expanded = full
        updateHead()
        spring = AdmSpring(from: p, to: target, velocity: velocity, stiffness: 330, damping: 33, update: { [weak self] x in self?.setP(x) }) { [weak self] in
            guard let self else { return }
            self.spring = nil
            if target == 0 {
                self.sheetOn = false
                self.sheet.isHidden = true
            }
        }
    }

    @objc private func handlePan(_ g: UIPanGestureRecognizer) {
        let y = g.location(in: view).y
        switch g.state {
        case .began: dragBegin(y)
        case .changed: dragMove(y)
        case .ended, .cancelled, .failed: dragEnd(g.velocity(in: view).y)
        default: break
        }
    }

    /// 목록이 맨 위일 때 아래로 끌면 시트를 끈다(스크롤과 나눔)
    @objc private func listPan(_ g: UIPanGestureRecognizer) {
        let table = sheet.table
        let top = -table.adjustedContentInset.top
        switch g.state {
        case .began:
            listDrag = false
            listFromTop = table.contentOffset.y <= top + 0.5
        case .changed:
            let ty = g.translation(in: view).y
            // 맨 위에서 아래로 = 접기 · 맨 위에서 위로 = 전체 화면으로 한 번 더 올리기(다 올라간 뒤에는 목록이 스크롤된다)
            let down = ty > 0 && table.contentOffset.y <= top + 0.5
            let up = ty < 0 && listFromTop && !full
            if !listDrag, down || up {
                listDrag = true
                dragBegin(g.location(in: view).y - ty)
            }
            if listDrag {
                table.contentOffset.y = top
                dragMove(g.location(in: view).y)
            }
        case .ended, .cancelled, .failed:
            if listDrag { dragEnd(g.velocity(in: view).y) }
            listDrag = false
        default: break
        }
    }

    private func dragBegin(_ y: CGFloat) {
        spring?.stop()
        spring = nil
        dragStart = (y, p, full ? 2 : 1)
    }

    /// 접힘 값 ↔ 올라간 높이(단계마다 길이가 달라 손가락과 똑같이 움직이게 px 로 셈한다)
    private func height(_ p: CGFloat) -> CGFloat { p <= 1 ? p * travel : travel + (p - 1) * rise }
    private func fold(_ h: CGFloat) -> CGFloat { h <= travel ? h / travel : 1 + (h - travel) / rise }

    /// 손잡이를 누르면 반 ↔ 전체 화면
    @objc private func tapHandle() {
        guard compact, dragStart == nil else { return }
        animTo(full ? 1 : 2)
    }

    /// 목록을 끌어 판을 옮긴 때에는 손을 떼도 목록이 미끄러지지 않게
    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        guard listDrag, scrollView === sheet.table else { return }
        targetContentOffset.pointee.y = -scrollView.adjustedContentInset.top
    }

    private func dragMove(_ y: CGFloat) {
        guard let d = dragStart else { return }
        var next = fold(height(d.p) - (y - d.y))
        if next > 2 { next = 2 + (next - 2) * 0.3 }
        setP(max(0, next))
    }

    private func dragEnd(_ vy: CGFloat) {
        guard let d = dragStart else { return }
        dragStart = nil
        let v = -vy / (p > 1 ? rise : travel)  // p/초
        // 휙 밀면 그쪽 다음 단계, 천천히 놓으면 처음 자리에서 30% 넘게 움직였을 때만 넘어간다
        let target: CGFloat
        if v > 1.1 {
            target = p > 1 ? 2 : 1
        } else if v < -1.1 {
            target = p > 1 ? 1 : 0
        } else if p > 1 {
            target = p - 1 > (d.stop == 2 ? 0.7 : 0.3) ? 2 : 1
        } else {
            target = p > 0.7 ? 1 : 0
        }
        animTo(target, velocity: max(-6, min(6, v)))
    }

    // MARK: 달 · 날짜

    /// 이번 달에서 오늘을 보고 있으면 '오늘' 단추는 쓸 데가 없다 — 아래 띠를 가리지 않게 숨긴다
    private func updateTodayButton() {
        let needed = !(selected == today && today.hasPrefix(month))
        guard (todayButton.alpha > 0.5) != needed else { return }
        todayButton.isUserInteractionEnabled = needed
        UIView.animate(withDuration: 0.2) { self.todayButton.alpha = needed ? 1 : 0 }
    }

    private func updateHead() {
        updateTodayButton()
        var c = monthButton.configuration
        c?.attributedTitle = AttributedString(AdmCal.title(month, today: today), attributes: AttributeContainer([.font: AdmType.title, .kern: AdmType.titleKern]))
        monthButton.configuration = c
        // 글 길이가 바뀌면(올해 '12월' ↔ 다른 해 '2027년 1월') 바 단추 폭도 다시 — 안 하면 처음 폭에 잘린다
        monthButton.sizeToFit()
        navigationController?.navigationBar.setNeedsLayout()
        monthButton.accessibilityLabel = "\(AdmCal.title(month, today: today)) — 달 고르기"
        toggleItem?.image = compact ? AdmGlass.symbol("calendar", 17) : AdmTheme.icon("AdmDocument")
        toggleItem?.accessibilityLabel = compact ? "달 전체 보기" : "그날 일정 보기"
    }

    private func days(_ ym: String) -> [AdmDay] { cache[ym] ?? AdmCal.localGrid(ym, today: today) }

    private func applyMonths() {
        pager.configure(months: [AdmCal.shift(month, -1), month, AdmCal.shift(month, 1)].map { ($0, days($0)) }, today: today, selected: selected)
        updateHead()
        view.setNeedsLayout()
        if sheetOn { reloadSheet(animated: false) }
        dayDetail?.reload(animated: false)
    }

    private func firstOrToday(_ ym: String) -> String { today.hasPrefix(ym) ? today : ym + "-01" }

    private func setMonth(_ ym: String, slide: Bool) {
        guard ym != month else { return }
        let dir = ym > month ? 1 : -1
        month = ym
        applyMonths()
        if slide { pager.slideIn(dir) }
        refresh(silent: true)
    }

    private func pick(_ d: String) {
        UISelectionFeedbackGenerator().selectionChanged()
        let ym = String(d.prefix(7))
        let changed = d != selected
        selected = d
        if ym != month { setMonth(ym, slide: true) } else { pager.setSelected(d) }
        updateTodayButton()
        if duoOpen { showDay(); return }   // 듀오 펼친 화면: 달은 그대로, 그날 목록은 오른쪽 칸에(사장 261221)
        if !compact { animTo(1) } else if changed { reloadSheet(animated: true) }
    }

    /// 듀오를 펼친 화면의 주 화면(달력이 접는 선 왼쪽/전체)
    private var duoOpen: Bool {
        guard let duo = duoRoot else { return false }
        return duo.isOpen && duo.isInMain(self)
    }

    /// 고른 날 목록을 오른쪽 상세 칸에(이미 열려 있으면 날짜만 바꿈)
    private func showDay() {
        if let day = dayDetail, duoRoot?.isInDetail(day) == true {
            day.show(date: selected)
            return
        }
        let day = AdminDayViewController(owner: self, date: selected)
        if duoRoot?.showDetail(day) == true { dayDetail = day }
    }

    private func swipeMonth(_ dir: Int) {
        month = AdmCal.shift(month, dir)
        if compact { selected = firstOrToday(month) }
        applyMonths()
        refresh(silent: true)
    }

    private func goToday() {
        today = AdmTheme.todayISO()
        selected = today
        if month != String(today.prefix(7)) { setMonth(String(today.prefix(7)), slide: true) } else { pager.setSelected(today) }
        updateTodayButton()
        if sheetOn { reloadSheet(animated: true) }
        if let day = dayDetail, duoRoot?.isInDetail(day) == true { day.show(date: today) }
    }

    @objc private func toggleFold() {
        if duoOpen, !compact {   // 펼친 듀오: '그날 일정 보기' = 오른쪽 칸
            if !selected.hasPrefix(month) {
                selected = firstOrToday(month)
                pager.setSelected(selected)
            }
            showDay()
            return
        }
        if compact { animTo(0) } else {
            if !selected.hasPrefix(month) {
                selected = firstOrToday(month)
                pager.setSelected(selected)
            }
            animTo(1)
        }
    }

    @objc private func openTimelines() {
        navigationController?.pushViewController(AdminTimelinesViewController(), animated: true)
    }

    /// 달 알약을 누르면 유리 메뉴 — 앞뒤 여섯 달 · 오늘
    private func monthMenu() -> [UIMenuElement] {
        let months = (-6...6).map { offset -> UIAction in
            let ym = AdmCal.shift(month, offset)
            return UIAction(title: AdmCal.title(ym, today: ""), state: offset == 0 ? .on : .off) { [weak self] _ in
                guard let self else { return }
                if self.compact { self.selected = self.firstOrToday(ym) }
                self.setMonth(ym, slide: true)
            }
        }
        return [UIMenu(options: .displayInline, children: months), UIAction(title: "오늘로", image: UIImage(systemName: "calendar")) { [weak self] _ in self?.goToday() }]
    }

    @objc private func openLeave() {
        navigationController?.pushViewController(AdminLeaveViewController(), animated: true)
    }

    // MARK: 불러오기(진입·20초마다·앱 복귀)

    func refresh(silent: Bool) {
        guard !loading else { return }
        loading = true
        let ym = month
        Task { @MainActor in
            defer { loading = false }
            do {
                async let meta = try? AdmScheduleMeta.load()
                let current = try await fetch(ym)
                cache[ym] = current
                _ = await meta
                hasLoaded = true
                applyMonths()
                // 옆 달(밀어 넘길 때 보이는 판)은 없을 때만 — 실시간 바뀜이 있었으면 다시
                let stale = staleNeighbors
                staleNeighbors = false
                for n in [AdmCal.shift(ym, -1), AdmCal.shift(ym, 1)] where cache[n] == nil || stale {
                    if let more = try? await fetch(n) { cache[n] = more }
                }
                applyMonths()
            } catch {
                admHandle(error, silent: silent && hasLoaded)
            }
        }
    }

    private func fetch(_ ym: String) async throws -> [AdmDay] {
        let json = try await AdmAPI.call("GET", "schedule/month?ym=\(ym)")
        if ym == month { AdmScheduleMeta.leave = AdmLeavePerson.list(json["month"]["leave"]) }
        return json["month"]["cells"].array.map(AdmDay.init)
    }

    fileprivate func changed() {
        cache[month] = nil
        staleNeighbors = true   // 띠는 옆 달까지 걸칠 수 있다
        refresh(silent: true)
    }

    // MARK: 날 시트

    /// 그날 일정·식단·할 일(날 시트 · 듀오 오른쪽 칸 공용)
    fileprivate func items(on date: String) -> [AdmCalItem] {
        let source = days(month).first { $0.date == date } ?? days(String(date.prefix(7))).first { $0.date == date }
        return source?.calItems ?? []
    }

    private func reloadSheet(animated: Bool) {
        dayItems = items(on: selected)
        sheet.setDate(title: AdmCal.dayTitle(selected), sub: selected == today ? "오늘" : nil, empty: dayItems.isEmpty, animated: animated)
        sheet.table.reloadData()
        if animated {
            sheet.table.setContentOffset(CGPoint(x: 0, y: -sheet.table.adjustedContentInset.top), animated: false)
            sheet.riseVisibleRows()
        }
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { dayItems.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        dayCell(tableView, indexPath, dayItems[indexPath.row], host: self)
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        openItem(dayItems[indexPath.row], from: self)
    }

    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        swipeActions(dayItems[indexPath.row], host: self)
    }

    // 날 줄 그리기·누름·밀기 — host = 줄이 있는 화면(날 시트면 달력, 듀오 오른쪽 칸이면 그날 목록). 팝업·글쓰기는 host 에서 뜬다.

    fileprivate func dayCell(_ tableView: UITableView, _ indexPath: IndexPath, _ it: AdmCalItem, host: UIViewController) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: AdmEvRowCell.id, for: indexPath) as! AdmEvRowCell
        cell.configure(it)
        if case .task(let t) = it.kind {
            cell.onCheck = { [weak self, weak host] in
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                host?.admRun(t.done ? nil : "할 일을 마쳤어요", { try await AdmAPI.call("POST", "tasks/\(t.id)/toggle") }, then: { self?.changed() })
            }
        }
        return cell
    }

    fileprivate func openItem(_ it: AdmCalItem, from host: UIViewController) {
        switch it.kind {
        case .holiday: break
        case .event(let e):
            AdminEventComposer.present(eventId: e.id, date: e.date, from: host) { [weak self] in self?.changed() }
        case .meal(let m):
            AdminMealComposer.present(meal: m, from: host) { [weak self] in self?.changed() }
        case .task(let t):
            host.navigationController?.pushViewController(AdminProjectDetailViewController(projectId: t.projectId), animated: true)
        }
    }

    fileprivate func swipeActions(_ it: AdmCalItem, host: UIViewController) -> UISwipeActionsConfiguration? {
        switch it.kind {
        case .event(let e):
            let delete = UIContextualAction(style: .destructive, title: "삭제") { [weak self, weak host] _, _, done in
                done(false)
                host?.admConfirmDelete("일정을 지울까요?", message: e.title) {
                    host?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "events/\(e.id)") }, then: { self?.changed() })
                }
            }
            let move = UIContextualAction(style: .normal, title: "옮기기") { [weak self, weak host] _, _, done in
                done(true)
                if let host { self?.moveEvent(e, from: host) }
            }
            move.backgroundColor = AdmCal.bar("blue")
            return UISwipeActionsConfiguration(actions: [delete, move])
        case .meal(let m):
            let delete = UIContextualAction(style: .destructive, title: "삭제") { [weak self, weak host] _, _, done in
                done(false)
                host?.admConfirmDelete("식단을 지울까요?", message: m.title) {
                    host?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "meals/\(m.id)") }, then: { self?.changed() })
                }
            }
            return UISwipeActionsConfiguration(actions: [delete])
        default:
            return nil
        }
    }

    /// 다른 날로 옮기기 — 고른 날이 새 시작일(띠는 길이 그대로)
    private func moveEvent(_ e: AdmEvent, from host: UIViewController) {
        let current = AdmTheme.dayFormatter.date(from: e.date) ?? Date()
        host.present(AdmPickerSheet(mode: .date, date: current, allowClear: false) { [weak self] picked in
            guard let self, let picked else { return }
            let target = AdmTheme.dayFormatter.string(from: picked)
            guard target != e.date else { return }
            self.move(AdmDay.eventItem(e), from: e.date, to: target)
        }, animated: true)
    }

    // MARK: 끌어 놓기

    @objc private func holdOnGrid(_ g: UILongPressGestureRecognizer) {
        let p = g.location(in: view)
        switch g.state {
        case .began:
            guard spring == nil, pager.pc < 0.05 else { return }
            let month = pager.current
            let local = g.location(in: month)
            guard let (item, date, barFrame) = month.item(at: local) else { return }
            beginDrag(item, from: date, frame: month.convert(barFrame, to: view), at: p)
        case .changed: moveDrag(to: p)
        case .ended: endDrag(drop: true)
        default: endDrag(drop: false)
        }
    }

    /// 접힌 달 아래 날 시트의 줄도 길게 눌러 달 칸으로 끌 수 있다
    @objc private func holdOnRow(_ g: UILongPressGestureRecognizer) {
        let p = g.location(in: view)
        switch g.state {
        case .began:
            guard let ip = sheet.table.indexPathForRow(at: g.location(in: sheet.table)), ip.row < dayItems.count else { return }
            let item = dayItems[ip.row]
            switch item.kind {
            case .event, .meal: break
            default: return
            }
            let width = max(64, contentW / 7 - 6)
            beginDrag(item, from: selected, frame: CGRect(x: p.x - width / 2, y: p.y - 8, width: width, height: 16), at: p)
        case .changed: moveDrag(to: p)
        case .ended: endDrag(drop: true)
        default: endDrag(drop: false)
        }
    }

    private func beginDrag(_ item: AdmCalItem, from date: String, frame: CGRect, at point: CGPoint) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let ghost = AdmCalBar(frame: frame)
        ghost.configure(item)
        ghost.layer.shadowColor = UIColor.black.cgColor
        ghost.layer.shadowOpacity = 0.25
        ghost.layer.shadowRadius = 8
        ghost.layer.shadowOffset = CGSize(width: 0, height: 4)
        ghost.clipsToBounds = false
        view.addSubview(ghost)
        UIView.animate(withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0) {
            ghost.transform = CGAffineTransform(scaleX: 1.15, y: 1.15)
            ghost.center = CGPoint(x: point.x, y: point.y - 18)
        }
        drag = Drag(item: item, from: date, ghost: ghost)
        edgeTimer?.invalidate()
        edgeTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.edgeTick() }
        }
    }

    private func moveDrag(to point: CGPoint) {
        guard var d = drag else { return }
        d.ghost.center = CGPoint(x: point.x, y: point.y - 18)
        let month = pager.current
        let target = month.dayView(at: view.convert(point, to: month))?.date
        if target != d.target {
            d.target = target
            highlight(d, on: month)
            if target != nil { UISelectionFeedbackGenerator().selectionChanged() }
        }
        // 좌우 끝에 0.6초 머무르면 이전/다음 달
        let edge = point.x < contentX + 28 ? -1 : point.x > contentX + contentW - 28 ? 1 : 0
        if edge != d.edge {
            d.edge = edge
            d.edgeSince = CACurrentMediaTime()
        }
        drag = d
    }

    /// 놓을 칸 강조 — 띠는 옮겨 앉을 날 전부
    private func highlight(_ d: Drag, on month: AdmCalMonthView) {
        guard let target = d.target else { return month.highlight(nil) }
        if case .event(let e) = d.item.kind {
            let moved = e.shifted(AdmTheme.diffDays(d.from, target))
            month.highlight(moved.date...moved.lastDate)
        } else {
            month.highlight(target...target)
        }
    }

    private func edgeTick() {
        guard var d = drag, d.edge != 0, CACurrentMediaTime() - d.edgeSince >= 0.6 else { return }
        let dir = d.edge
        d.edgeSince = CACurrentMediaTime()
        d.target = nil
        drag = d
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        pager.current.highlight(nil)
        month = AdmCal.shift(month, dir)
        if compact { selected = firstOrToday(month) }
        applyMonths()
        pager.slideIn(dir)
        refresh(silent: true)
    }

    private func endDrag(drop: Bool) {
        edgeTimer?.invalidate()
        edgeTimer = nil
        guard let d = drag else { return }
        drag = nil
        pager.current.highlight(nil)
        let target = drop ? d.target : nil
        UIView.animate(withDuration: 0.2, animations: {
            d.ghost.alpha = 0
            d.ghost.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        }, completion: { _ in d.ghost.removeFromSuperview() })
        guard let target, target != d.from else { return }
        move(d.item, from: d.from, to: target)
    }

    /// 낙관적으로 칸에 바로 옮겨 그리고, 실패하면 되돌린다. from = 손으로 잡은 날, to = 놓은 날(띠는 그 차이만큼 통째로)
    private func move(_ item: AdmCalItem, from: String, to: String) {
        let before = cache
        var path = ""
        var newDate = to
        switch item.kind {
        case .event(let e):
            path = "events/\(e.id)/move"
            let moved = e.shifted(AdmTheme.diffDays(from, to))
            newDate = moved.date
            relocate { day in
                day.events.removeAll { $0.id == e.id }
                if moved.covers(day.date) { day.events.append(moved) }
            }
        case .meal(let m):
            path = "meals/\(m.id)/move"
            relocate { day in
                if day.date == from { day.meals.removeAll { $0.id == m.id } }
                if day.date == to {
                    var moved = m
                    moved.date = to
                    day.meals.append(moved)
                }
            }
        default:
            return
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        applyMonths()
        Task { @MainActor in
            do {
                let json = try await AdmAPI.call("POST", path, body: ["date": newDate])
                if json["swapped"].bool { OLToast.show("식단을 맞바꿨어요", kind: .success) }
                staleNeighbors = true
                refresh(silent: true)
            } catch {
                cache = before
                applyMonths()
                admHandle(error)
            }
        }
    }

    private func relocate(_ change: (inout AdmDay) -> Void) {
        for key in cache.keys {
            guard var days = cache[key] else { continue }
            for i in days.indices { change(&days[i]) }
            cache[key] = days
        }
    }

    // MARK: 추가

    private var newDate: String { compact || dayDetail != nil ? selected : firstOrToday(month) }

    /// + — host 는 메뉴·글쓰기를 띄울 화면(달력 또는 듀오 오른쪽 칸 그날 목록). 펼친 듀오에서 달력이 열면 글쓰기는 오른쪽 칸에.
    fileprivate func addTapped(date given: String? = nil, from given2: UIViewController? = nil) {
        let host = given2 ?? self
        let date = given ?? newDate
        OLPopup.menu(AdmTheme.dayLabel(date), message: nil, items: addActions(date, host).map { a in OLPopup.MenuItem(a.0, symbol: a.1, action: a.2) }, cancel: "취소", from: host)
    }

    private func addMenu() -> [UIMenuElement] {
        let date = newDate
        return [UIMenu(title: AdmTheme.dayLabel(date), options: .displayInline, children: addActions(date, self).map { a in
            UIAction(title: a.0, image: UIImage(systemName: a.1)) { _ in a.2() }
        })]
    }

    private func addActions(_ date: String, _ host: UIViewController) -> [(String, String, () -> Void)] {
        [
            ("일정 추가", "calendar.badge.plus", { [weak self, weak host] in
                guard let host else { return }
                AdminEventComposer.present(eventId: nil, date: date, from: host) { [weak self] in self?.changed() }
            }),
            ("식단 추가", "fork.knife", { [weak self, weak host] in
                guard let host else { return }
                AdminMealComposer.present(meal: AdmMeal(date: date, slot: "lunch"), from: host) { [weak self] in self?.changed() }
            }),
            ("타임라인", "list.bullet", { [weak self] in self?.openTimelines() }),
        ]
    }
}

// MARK: - 듀오 펼친 화면: 그날 목록(오른쪽 상세 칸)

/// 듀오를 펼친 화면에서 달력 날짜를 누르면 오른쪽 상세 칸에 뜨는 그날 목록(사장 261221) — 접힌 화면의 날 시트와 같은 줄·같은 동작
/// (누르면 글쓰기, 밀면 삭제·옮기기, 할 일 체크). 데이터는 달력이 갖고 있어 달력이 새로 받으면 이 목록도 다시 그린다.
final class AdminDayViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private weak var owner: AdminScheduleViewController?
    private(set) var date: String
    private var items: [AdmCalItem] = []
    private let sheet = AdmDaySheetView()

    init(owner: AdminScheduleViewController, date: String) {
        self.owner = owner
        self.date = date
        super.init(nibName: nil, bundle: nil)
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AdmCal.sheet
        sheet.showsHandle = false
        sheet.layer.shadowOpacity = 0
        sheet.table.dataSource = self
        sheet.table.delegate = self
        sheet.onAdd = { [weak self] in self?.add() }
        view.addSubview(sheet)
        navigationItem.rightBarButtonItem = AdmTheme.iconButton("AdmPlus", label: "일정·식단 추가", target: self, action: #selector(add))
        reload(animated: false)
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        view.setNeedsLayout()   // 머리(유리 막대) 높이가 늦게 잡혀도 제목이 그 밑으로
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let top = view.safeAreaInsets.top
        sheet.frame = CGRect(x: 0, y: top, width: view.bounds.width, height: max(0, view.bounds.height - top))
        sheet.table.contentInset.bottom = view.safeAreaInsets.bottom + 24
    }

    func show(date: String) {
        guard date != self.date else { return }
        self.date = date
        reload(animated: true)
    }

    func reload(animated: Bool) {
        guard isViewLoaded, let owner else { return }
        items = owner.items(on: date)
        sheet.setDate(title: AdmCal.dayTitle(date), sub: date == AdmTheme.todayISO() ? "오늘" : nil, empty: items.isEmpty, animated: animated)
        sheet.table.reloadData()
        if animated {
            sheet.table.setContentOffset(CGPoint(x: 0, y: -sheet.table.adjustedContentInset.top), animated: false)
            sheet.riseVisibleRows()
        }
    }

    @objc private func add() { owner?.addTapped(date: date, from: self) }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { items.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let owner else { return UITableViewCell() }
        return owner.dayCell(tableView, indexPath, items[indexPath.row], host: self)
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        owner?.openItem(items[indexPath.row], from: self)
    }

    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        owner?.swipeActions(items[indexPath.row], host: self)
    }
}

// MARK: - 스프링(손 놓은 속도 이어받기 — 원라인 motion.spring)

final class AdmSpring {
    private var link: CADisplayLink?
    private var x: CGFloat
    private var v: CGFloat
    private let to: CGFloat
    private let k: CGFloat
    private let c: CGFloat
    private var last: CFTimeInterval = 0
    private let update: (CGFloat) -> Void
    private let done: () -> Void

    init(from: CGFloat, to: CGFloat, velocity: CGFloat, stiffness: CGFloat = 380, damping: CGFloat = 36, update: @escaping (CGFloat) -> Void, done: @escaping () -> Void) {
        x = from
        v = velocity
        self.to = to
        k = stiffness
        c = damping
        self.update = update
        self.done = done
        if UIAccessibility.isReduceMotionEnabled {
            update(to)
            DispatchQueue.main.async { done() }
            return
        }
        let l = CADisplayLink(target: self, selector: #selector(step(_:)))
        l.add(to: .main, forMode: .common)
        link = l
    }

    @objc private func step(_ l: CADisplayLink) {
        let dt = last == 0 ? 1.0 / 60 : min(0.034, l.timestamp - last)
        last = l.timestamp
        for _ in 0..<4 {
            let h = CGFloat(dt) / 4
            let a = -k * (x - to) - c * v
            v += a * h
            x += v * h
        }
        if abs(x - to) < 0.0006, abs(v) < 0.012 {
            update(to)
            stop()
            done()
            return
        }
        update(x)
    }

    func stop() {
        link?.invalidate()
        link = nil
    }
}

// MARK: - 달 넘기기(앞·지금·뒤 세 장)

final class AdmCalPager: UIView, UIGestureRecognizerDelegate {
    var onPick: ((String) -> Void)?
    var onSwipe: ((Int) -> Void)?
    private let track = UIView()
    private let panels = [AdmCalMonthView(), AdmCalMonthView(), AdmCalMonthView()]
    private(set) var isBusy = false
    private var dx: CGFloat = 0

    var pc: CGFloat = 0 {
        didSet {
            guard pc != oldValue else { return }
            panels.forEach { $0.pc = pc }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        addSubview(track)
        panels.forEach {
            track.addSubview($0)
            $0.onPick = { [weak self] d in self?.onPick?(d) }
        }
        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        pan.delegate = self
        addGestureRecognizer(pan)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        track.bounds = CGRect(x: 0, y: 0, width: w * 3, height: bounds.height)
        track.center = CGPoint(x: w / 2 + dx, y: bounds.height / 2)
        for (i, panel) in panels.enumerated() {
            panel.frame = CGRect(x: CGFloat(i) * w, y: 0, width: w, height: bounds.height)
        }
    }

    func configure(months: [(String, [AdmDay])], today: String, selected: String) {
        for (panel, m) in zip(panels, months) { panel.configure(month: m.0, days: m.1, today: today, selected: selected) }
        panels.enumerated().forEach { i, p in p.isUserInteractionEnabled = i == 1; p.accessibilityElementsHidden = i != 1 }
    }

    func setSelected(_ d: String) { panels.forEach { $0.setSelected(d) } }

    /// 지금 보이는 달 판(끌어 놓기 대상)
    var current: AdmCalMonthView { panels[1] }

    /// 다른 길(오늘·달 고르기)로 달이 바뀌면 옆에서 미끄러져 들어온다
    func slideIn(_ dir: Int) {
        let mid = panels[1]
        mid.transform = CGAffineTransform(translationX: CGFloat(dir) * bounds.width * 0.26, y: 0)
        mid.alpha = 0.15
        UIView.animate(withDuration: 0.36, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: [.allowUserInteraction]) {
            mid.transform = .identity
            mid.alpha = 1
        }
    }

    override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard let pan = g as? UIPanGestureRecognizer, !isBusy else { return false }
        let v = pan.velocity(in: self)
        return abs(v.x) > abs(v.y) * 1.1
    }

    @objc private func panned(_ g: UIPanGestureRecognizer) {
        let w = bounds.width
        switch g.state {
        case .changed:
            dx = g.translation(in: self).x
            track.center.x = w / 2 + dx
        case .ended, .cancelled, .failed:
            let v = g.velocity(in: self).x / 1000  // pt/ms
            let dir = g.state == .ended ? AdmCal.flickDir(dx: dx, v: v, w: w) : 0
            let target: CGFloat = dir == 0 ? 0 : -CGFloat(dir) * w
            let remaining = target - dx
            let springV = abs(remaining) > 1 ? (g.velocity(in: self).x / remaining) : 0
            isBusy = true
            UIView.animate(withDuration: 0.34, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: max(0, min(8, springV)), options: [.allowUserInteraction]) {
                self.track.center.x = w / 2 + target
            } completion: { _ in
                self.dx = 0
                if dir != 0 { self.onSwipe?(dir) }
                self.track.center.x = w / 2
                self.isBusy = false
            }
        default:
            break
        }
    }
}

// MARK: - 한 달 판(주 줄 높이 = 남은 높이 ÷ 주 수 · 접히면 54)

final class AdmCalMonthView: UIView {
    var onPick: ((String) -> Void)?
    var pc: CGFloat = 0 { didSet { setNeedsLayout(); layoutIfNeeded() } }
    private var month = ""
    private var dayViews: [AdmCalDayView] = []
    private var lines: [UIView] = []
    private var weeks: [Week] = []

    /// 한 주의 띠 — 주 높이로 잘리는 판 위에 얹는다(접힐 때 아래 주로 삐져나오지 않게)
    private struct Week {
        let holder: UIView
        var bands: [AdmCalBand] = []
        var bars: [AdmCalBar] = []
        /// 지금 그려진 조각(막대 · 띠 · 칸 범위)
        var runs: [(bar: AdmCalBar, band: AdmCalBand, from: Int, to: Int)] = []
    }

    func configure(month: String, days: [AdmDay], today: String, selected: String) {
        self.month = month
        while dayViews.count < days.count {
            let v = AdmCalDayView()
            v.addAction(UIAction { [weak self, weak v] _ in
                guard let d = v?.date, !d.isEmpty else { return }
                self?.onPick?(d)
            }, for: .touchUpInside)
            addSubview(v)
            dayViews.append(v)
        }
        while dayViews.count > days.count { dayViews.removeLast().removeFromSuperview() }
        let weeks = days.count / 7
        while lines.count < weeks {
            let l = UIView()
            l.backgroundColor = AdmCal.line
            l.isUserInteractionEnabled = false
            addSubview(l)
            lines.append(l)
        }
        while lines.count > weeks { lines.removeLast().removeFromSuperview() }
        while self.weeks.count < weeks {
            let holder = UIView()
            holder.clipsToBounds = true
            holder.isUserInteractionEnabled = false
            self.weeks.append(Week(holder: holder))
        }
        while self.weeks.count > weeks { self.weeks.removeLast().holder.removeFromSuperview() }
        for wi in 0..<weeks {
            let cells = Array(days[(wi * 7)..<(wi * 7 + 7)])
            let items = cells.map(\.calItems)
            let seats = AdmCalLanes.layout(week: cells.map(\.date), items: items)
            for (c, d) in cells.enumerated() {
                dayViews[wi * 7 + c].configure(day: d, items: items[c], lanes: seats.lanes[c], out: !d.date.hasPrefix(month), today: d.date == today, selected: d.date == selected)
            }
            self.weeks[wi].bands = seats.bands
            addSubview(self.weeks[wi].holder)   // 늘 날짜 칸 위
        }
        setNeedsLayout()
    }

    func setSelected(_ d: String) { dayViews.forEach { $0.setSelected($0.date == d) } }

    func dayView(at point: CGPoint) -> AdmCalDayView? {
        dayViews.first { $0.frame.contains(point) }
    }

    /// 끌어 놓을 칸 강조(brandSoft 바탕 + 테두리)
    func highlight(_ dates: ClosedRange<String>?) {
        dayViews.forEach { $0.setDropTarget(dates?.contains($0.date) ?? false) }
    }

    /// 손가락 아래 막대·띠(일정 · 식단만) — 잡은 날짜와 자리(띠는 잡은 칸 폭만큼)
    func item(at point: CGPoint) -> (AdmCalItem, String, CGRect)? {
        guard let day = dayView(at: point), let index = dayViews.firstIndex(of: day) else { return nil }
        let week = weeks[index / 7]
        for run in week.runs where !run.bar.isHidden && run.bar.alpha > 0.5 && (run.from...run.to).contains(index % 7) {
            let frame = week.holder.convert(run.bar.frame, to: self)
            guard point.y >= frame.minY - 1, point.y <= frame.maxY + 1 else { continue }
            return (run.band.item, day.date, CGRect(x: day.frame.minX + 3, y: frame.minY, width: day.frame.width - 6, height: frame.height))
        }
        guard let (it, frame) = day.item(at: convert(point, to: day)) else { return nil }
        return (it, day.date, day.convert(frame, to: self))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let weeks = max(1, dayViews.count / 7)
        let w = bounds.width
        let rowF = bounds.height / CGFloat(weeks)
        let rowH = rowF * (1 - pc) + AdmCal.rowCompact * pc
        let maxLanes = max(1, Int((rowF - AdmCal.barTop - 2) / AdmCal.lane))
        let hair = 1 / max(1, traitCollection.displayScale)
        for wi in 0..<weeks {
            let y = CGFloat(wi) * rowH
            if wi < lines.count {
                lines[wi].frame = CGRect(x: 0, y: y, width: w, height: hair)
                lines[wi].alpha = wi == 0 ? 0 : max(0, 1 - pc * 2.5)
            }
            for c in 0..<7 {
                let i = wi * 7 + c
                guard i < dayViews.count else { continue }
                let x0 = (w * CGFloat(c) / 7).rounded(.down)
                let x1 = (w * CGFloat(c + 1) / 7).rounded(.down)
                let v = dayViews[i]
                v.maxLanes = maxLanes
                v.pc = pc
                v.frame = CGRect(x: x0, y: y, width: x1 - x0, height: rowH)
                v.setNeedsLayout()
            }
            layoutBands(wi, frame: CGRect(x: 0, y: y, width: w, height: rowH))
        }
    }

    /// 띠 조각: 그 줄이 보이는 날끼리 이어 그린다(+N 으로 접힌 날에서는 끊긴다)
    private func layoutBands(_ wi: Int, frame: CGRect) {
        guard wi < weeks.count, wi * 7 + 6 < dayViews.count else { return }
        let days = Array(dayViews[(wi * 7)..<(wi * 7 + 7)])
        weeks[wi].holder.frame = frame
        var runs: [(AdmCalBand, Int, Int)] = []
        for band in weeks[wi].bands {
            var start: Int?
            for c in band.from...band.to {
                if band.lane < days[c].visibleLanes { start = start ?? c } else if let s = start { runs.append((band, s, c - 1)); start = nil }
            }
            if let s = start { runs.append((band, s, band.to)) }
        }
        while weeks[wi].bars.count < runs.count {
            let b = AdmCalBar()
            weeks[wi].holder.addSubview(b)
            weeks[wi].bars.append(b)
        }
        let alpha = max(0, min(1, 1 - pc * 3))
        weeks[wi].runs = []
        for (i, bar) in weeks[wi].bars.enumerated() {
            guard i < runs.count, alpha > 0 else { bar.isHidden = true; continue }
            let (band, from, to) = runs[i]
            let head = days[from].date == band.event.date, tail = days[to].date == band.event.lastDate
            let x0 = days[from].frame.minX + (head ? 3 : 0), x1 = days[to].frame.maxX - (tail ? 3 : 0)
            bar.isHidden = false
            bar.configure(band.item)
            bar.setEnds(head: head, tail: tail)
            bar.frame = CGRect(x: x0, y: AdmCal.barTop + CGFloat(band.lane) * AdmCal.lane, width: x1 - x0, height: 16)
            bar.alpha = alpha * (days[from...to].allSatisfy(\.isOut) ? 0.5 : 1)
            weeks[wi].runs.append((bar, band, from, to))
        }
    }
}

// MARK: - 날짜 칸(숫자 · 막대 · 접히면 점)

final class AdmCalDayView: UIControl {
    private(set) var date = ""
    var pc: CGFloat = 0
    var maxLanes = 1
    private let num = UILabel()
    private let dot = UIView()
    private var bars: [AdmCalBar] = []
    private let more = UILabel()
    private var items: [AdmCalItem] = []
    private var lanes: [Int] = []
    private var out = false
    var isOut: Bool { out }
    /// 이 칸에서 보이는 줄 수 — 다 못 담으면 마지막 줄은 '+N'
    var visibleLanes: Int { (lanes.max() ?? -1) + 1 > maxLanes ? maxLanes - 1 : maxLanes }
    private var isToday = false
    private var isSelected2 = false
    private var red = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        num.textAlignment = .center
        num.layer.cornerRadius = 16
        num.layer.masksToBounds = true
        num.isUserInteractionEnabled = false
        dot.layer.cornerRadius = 2
        dot.isUserInteractionEnabled = false
        more.font = AdmType.micro
        more.textColor = AdmTheme.inkMuted
        more.textAlignment = .center
        more.isUserInteractionEnabled = false
        addSubview(num)
        addSubview(dot)
        addSubview(more)
        isAccessibilityElement = true
        accessibilityTraits = .button
        admObserveTraits { $0.setNeedsLayout() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(day: AdmDay, items: [AdmCalItem], lanes: [Int], out: Bool, today: Bool, selected: Bool) {
        date = day.date
        self.items = items
        self.lanes = lanes
        self.out = out
        isToday = today
        isSelected2 = selected
        red = day.isSunday || day.holiday != nil
        num.text = "\(day.day)"
        while bars.count < items.count {
            let b = AdmCalBar()
            insertSubview(b, belowSubview: more)
            bars.append(b)
        }
        for (i, b) in bars.enumerated() {
            if i < items.count { b.configure(items[i]) }
            b.isHidden = i >= items.count
        }
        dot.backgroundColor = items.first { if case .holiday = $0.kind { return false }; return true }.map { $0.done ? AdmTheme.inkMuted : $0.color }
        let count = items.filter { if case .holiday = $0.kind { return false }; return true }.count
        accessibilityLabel = "\(AdmTheme.dayLabel(day.date))\(day.holiday.map { " \($0)" } ?? "")\(count > 0 ? " 일정 \(count)개" : "")"
        styleNumber()
        setNeedsLayout()
    }

    /// 손가락 아래 막대(공휴일·할 일 빼고 끌 수 있는 것만)
    func item(at point: CGPoint) -> (AdmCalItem, CGRect)? {
        for (i, b) in bars.enumerated() where i < items.count && !b.isHidden && b.alpha > 0.5 {
            let hit = b.frame.insetBy(dx: 0, dy: -1)
            guard hit.contains(point) else { continue }
            switch items[i].kind {
            case .event, .meal: return (items[i], b.frame)
            default: return nil
            }
        }
        return nil
    }

    func setDropTarget(_ on: Bool) {
        layer.cornerRadius = on ? 8 : 0
        layer.borderWidth = on ? 1.5 : 0
        layer.borderColor = AdmTheme.brand.resolvedColor(with: traitCollection).cgColor
        backgroundColor = on ? AdmTheme.brandSoft : .clear
    }

    func setSelected(_ on: Bool) {
        guard on != isSelected2 else { return }
        isSelected2 = on
        styleNumber()
        setNeedsLayout()
    }

    private func styleNumber() {
        num.font = .monospacedDigitSystemFont(ofSize: AdmType.headline.pointSize, weight: isToday ? .bold : .medium)
        num.textColor = isToday ? .white : (red ? AdmCal.sun : AdmCal.num)
        num.backgroundColor = isToday ? AdmCal.todayBg : .clear
        num.alpha = out && !isToday ? 0.3 : 1
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        let scale = 0.72 + 0.28 * pc
        num.bounds = CGRect(x: 0, y: 0, width: 32, height: 32)
        num.center = CGPoint(x: w / 2, y: 14 + 13 * pc)
        num.transform = CGAffineTransform(scaleX: scale, y: scale)
        num.layer.borderWidth = isSelected2 && !isToday ? 1.3 : 0
        num.layer.borderColor = AdmCal.ring.resolvedColor(with: traitCollection).cgColor
        dot.frame = CGRect(x: w / 2 - 2, y: 45, width: 4, height: 4)
        dot.alpha = max(0, min(1, pc * 3 - 2)) * (out ? 0.35 : 1)
        dot.isHidden = dot.backgroundColor == nil
        let barsAlpha = max(0, min(1, 1 - pc * 3))
        let visible = visibleLanes
        for (i, b) in bars.enumerated() where i < items.count {
            // 띠(여러 날)는 달 판이 이어서 그린다
            b.isHidden = lanes[i] >= visible || barsAlpha <= 0 || items[i].band != nil
            b.frame = CGRect(x: 3, y: AdmCal.barTop + CGFloat(lanes[i]) * AdmCal.lane, width: w - 6, height: 16)
            b.alpha = barsAlpha * (out ? 0.5 : 1)
        }
        let hidden = lanes.filter { $0 >= visible }.count
        if hidden > 0 {
            more.isHidden = barsAlpha <= 0
            more.text = "+\(hidden)"
            more.frame = CGRect(x: 0, y: AdmCal.barTop + CGFloat(maxLanes - 1) * AdmCal.lane, width: w, height: 16)
            more.alpha = barsAlpha
        } else {
            more.isHidden = true
        }
    }

    override var isHighlighted: Bool {
        didSet { backgroundColor = isHighlighted ? AdmTheme.hover.withAlphaComponent(0.5) : .clear }
    }
}

/// 일정 막대 = 색 막대 + 짧은 글(11pt · 흰 글씨) — 공휴일은 바탕 없이 빨간 글
final class AdmCalBar: UIView {
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 3
        clipsToBounds = true
        isUserInteractionEnabled = false
        label.font = AdmType.micro
        label.numberOfLines = 1
        label.lineBreakMode = .byCharWrapping
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// 띠 끝 모양 — 진짜 시작·끝만 둥글게(주가 넘어가면 잘린 듯 이어진다)
    func setEnds(head: Bool, tail: Bool) {
        var corners: CACornerMask = []
        if head { corners.formUnion([.layerMinXMinYCorner, .layerMinXMaxYCorner]) }
        if tail { corners.formUnion([.layerMaxXMinYCorner, .layerMaxXMaxYCorner]) }
        layer.maskedCorners = corners
    }

    func configure(_ it: AdmCalItem) {
        if case .holiday = it.kind {
            backgroundColor = .clear
            label.textColor = AdmCal.sun
        } else {
            backgroundColor = it.color
            label.textColor = .white
        }
        if it.done {
            label.attributedText = NSAttributedString(string: it.title, attributes: [.strikethroughStyle: NSUnderlineStyle.single.rawValue])
            backgroundColor = backgroundColor?.withAlphaComponent(0.45)
        } else {
            label.attributedText = nil
            label.text = it.title
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds.insetBy(dx: 3, dy: 0)
    }
}

// MARK: - 날 시트(접힌 달 아래 그날 일정)

final class AdmDaySheetView: UIView {
    let handleZone = UIView()
    let table = UITableView(frame: .zero, style: .plain)
    var onAdd: (() -> Void)?
    /// 듀오 오른쪽 칸(그날 목록)에서는 끌 손잡이를 감춘다
    var showsHandle = true { didSet { handle.isHidden = !showsHandle } }
    var expanded = false { didSet { handle.accessibilityLabel = expanded ? "목록 줄이기" : "목록 전체 화면" } }
    private let handle = UIView()
    private let titleLabel = UILabel()
    private let subLabel = UILabel()
    private let line = UIView()
    private let empty = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = AdmCal.sheet
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.06
        layer.shadowRadius = 15
        layer.shadowOffset = CGSize(width: 0, height: -6)

        handle.backgroundColor = AdmCal.handle
        handle.layer.cornerRadius = 2
        handle.isAccessibilityElement = true
        handle.accessibilityTraits = .button
        handle.accessibilityLabel = "목록 전체 화면"
        titleLabel.font = AdmType.title
        titleLabel.textColor = AdmTheme.ink
        subLabel.font = AdmType.caption
        subLabel.textColor = AdmTheme.inkMuted
        line.backgroundColor = AdmCal.sheetLine
        [handle, titleLabel, subLabel, line].forEach { handleZone.addSubview($0) }
        addSubview(handleZone)

        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 68
        table.register(AdmEvRowCell.self, forCellReuseIdentifier: AdmEvRowCell.id)
        table.contentInset.top = 6
        addSubview(table)

        let emptyLabel = UILabel()
        emptyLabel.text = "등록된 일정이 없어요"
        emptyLabel.font = AdmType.headline
        emptyLabel.textColor = AdmTheme.inkMuted
        var add = AdmGlass.config("일정 추가", icon: AdmTheme.icon("AdmPlus"))
        add.contentInsets.top = 10
        add.contentInsets.bottom = 10
        let addButton = UIButton(configuration: add)
        addButton.addAction(UIAction { [weak self] _ in self?.onAdd?() }, for: .touchUpInside)
        empty.axis = .vertical
        empty.alignment = .center
        empty.spacing = 14
        empty.addArrangedSubview(emptyLabel)
        empty.addArrangedSubview(addButton)
        empty.isHidden = true
        addSubview(empty)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        // 바탕은 끝까지, 손잡이·제목·빈 안내는 안전 영역 안(듀오 세로 막대 띠를 피함 — 목록 줄은 표가 알아서 들임)
        let cx = safeAreaInsets.left, cw = max(0, w - safeAreaInsets.left - safeAreaInsets.right)
        handleZone.frame = CGRect(x: 0, y: 0, width: w, height: 66)
        handle.frame = CGRect(x: cx + (cw - 36) / 2, y: 8, width: 36, height: 4)
        titleLabel.sizeToFit()
        titleLabel.frame.origin = CGPoint(x: cx + AdmMetric.side, y: 24)
        subLabel.sizeToFit()
        subLabel.frame.origin = CGPoint(x: titleLabel.frame.maxX + 8, y: titleLabel.frame.maxY - subLabel.bounds.height - 1)
        line.frame = CGRect(x: 0, y: 65, width: cx + cw, height: 1)
        table.frame = CGRect(x: 0, y: 66, width: w, height: max(0, bounds.height - 66))
        let size = empty.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        empty.frame = CGRect(x: cx + (cw - size.width) / 2, y: 66 + 34, width: size.width, height: size.height)
    }

    func setDate(title: String, sub: String?, empty isEmpty: Bool, animated: Bool) {
        titleLabel.text = title
        subLabel.text = sub
        empty.isHidden = !isEmpty
        setNeedsLayout()
        if animated {
            [titleLabel, subLabel].forEach { $0.alpha = 0 }
            UIView.animate(withDuration: 0.25) { [titleLabel, subLabel] in
                titleLabel.alpha = 1
                subLabel.alpha = 1
            }
        }
    }

    /// 줄이 차례로 살짝 올라오며 나타난다(원라인 cal-rise)
    func riseVisibleRows() {
        table.layoutIfNeeded()
        for (i, cell) in table.visibleCells.enumerated() {
            cell.alpha = 0
            cell.transform = CGAffineTransform(translationX: 0, y: 8)
            UIView.animate(withDuration: 0.36, delay: Double(min(i, 8)) * 0.035, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: [.allowUserInteraction]) {
                cell.alpha = 1
                cell.transform = .identity
            }
        }
    }
}

/// 날 시트 한 줄: 왼쪽 색 막대 · 동그란 아이콘(할 일은 체크) · 제목 16 · 보조 12.5 · 오른쪽 테두리 알약
final class AdmEvRowCell: UITableViewCell {
    static let id = "AdmEvRowCell"
    var onCheck: (() -> Void)?
    private let bar = UIView()
    private let icon = UIImageView()
    private let iconBg = UIView()
    private let check = UIButton(type: .system)
    private let title = UILabel()
    private let sub = UILabel()
    private let pill = AdmChipLabel()
    /// 사진 있는 일정 = 줄 아래 기울어진 사진 카드 더미(사장 261209 인스타 DM 견본)
    private let photos = AdmPhotoStack()
    private var noPhotoBottom: NSLayoutConstraint!
    private var photoBottom: NSLayoutConstraint!

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        AdmTheme.paint(self, color: AdmCal.sheet)
        bar.layer.cornerRadius = 2.25
        iconBg.layer.cornerRadius = 13
        icon.contentMode = .scaleAspectFit
        check.layer.cornerRadius = 12
        check.layer.borderWidth = 1.5
        check.addAction(UIAction { [weak self] _ in self?.onCheck?() }, for: .touchUpInside)
        title.font = AdmType.headline
        title.textColor = AdmTheme.ink
        sub.font = AdmType.caption
        sub.textColor = AdmTheme.inkMuted
        [bar, iconBg, icon, check, title, sub, pill, photos].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview($0)
        }
        let texts = UILayoutGuide()
        contentView.addLayoutGuide(texts)
        let row = UILayoutGuide()
        contentView.addLayoutGuide(row)
        noPhotoBottom = row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        noPhotoBottom.priority = .required - 1
        photoBottom = photos.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -14)
        photoBottom.priority = .required - 1
        photos.isHidden = true
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: contentView.topAnchor),
            row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 68),
            noPhotoBottom,
            photos.topAnchor.constraint(equalTo: row.bottomAnchor, constant: 2),
            photos.leadingAnchor.constraint(equalTo: texts.leadingAnchor, constant: -2),
            photos.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -AdmMetric.side),
            photos.heightAnchor.constraint(equalToConstant: AdmPhotoStack.height),
            bar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: AdmMetric.side),
            bar.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            bar.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4),
            bar.widthAnchor.constraint(equalToConstant: 4.5),
            iconBg.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: AdmMetric.side + 16),
            iconBg.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            iconBg.widthAnchor.constraint(equalToConstant: 26),
            iconBg.heightAnchor.constraint(equalToConstant: 26),
            icon.centerXAnchor.constraint(equalTo: iconBg.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: iconBg.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 15),
            icon.heightAnchor.constraint(equalToConstant: 15),
            check.centerXAnchor.constraint(equalTo: iconBg.centerXAnchor),
            check.centerYAnchor.constraint(equalTo: iconBg.centerYAnchor),
            check.widthAnchor.constraint(equalToConstant: 24),
            check.heightAnchor.constraint(equalToConstant: 24),
            texts.leadingAnchor.constraint(equalTo: iconBg.trailingAnchor, constant: 10),
            texts.trailingAnchor.constraint(equalTo: pill.leadingAnchor, constant: -10),
            texts.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            title.topAnchor.constraint(equalTo: texts.topAnchor),
            title.leadingAnchor.constraint(equalTo: texts.leadingAnchor),
            title.trailingAnchor.constraint(equalTo: texts.trailingAnchor),
            sub.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 2),
            sub.leadingAnchor.constraint(equalTo: texts.leadingAnchor),
            sub.trailingAnchor.constraint(equalTo: texts.trailingAnchor),
            sub.bottomAnchor.constraint(equalTo: texts.bottomAnchor),
            texts.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: 8),
            pill.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -AdmMetric.side),
            pill.centerYAnchor.constraint(equalTo: row.centerYAnchor),
        ])
        admObserveTraits { view in (view as? AdmEvRowCell)?.recolor() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private var tint: UIColor = .gray
    private var isDone = false

    func configure(_ it: AdmCalItem) {
        onCheck = nil
        tint = it.color
        isDone = it.done
        bar.backgroundColor = it.color
        bar.alpha = it.done ? 0.4 : 1
        var isTask = false
        if case .task = it.kind { isTask = true }
        var isHoliday = false
        if case .holiday = it.kind { isHoliday = true }
        iconBg.isHidden = isTask
        icon.isHidden = isTask
        check.isHidden = !isTask
        icon.image = AdmTheme.icon(it.icon)
        icon.tintColor = it.color
        iconBg.backgroundColor = it.color.withAlphaComponent(0.22)
        check.setImage(it.done ? AdmTheme.icon("AdmCheck") : nil, for: .normal)
        check.tintColor = .white
        check.accessibilityLabel = it.done ? "안 한 일로" : "한 일로"
        if it.done {
            title.attributedText = NSAttributedString(string: it.title, attributes: [.strikethroughStyle: NSUnderlineStyle.single.rawValue, .foregroundColor: AdmTheme.inkMuted])
        } else {
            title.attributedText = nil
            title.text = it.title
            title.textColor = isHoliday ? AdmCal.sun : AdmTheme.ink
        }
        sub.text = it.sub
        if let p = it.pill {
            pill.isHidden = false
            pill.apply(p, tone: AdmTheme.tone("gray"))
        } else {
            pill.isHidden = true
            pill.text = nil
        }
        selectionStyle = isHoliday ? .none : .default
        var urls: [String] = []
        if case .event(let e) = it.kind { urls = e.imageURLs }
        photos.isHidden = urls.isEmpty
        photos.set(urls)
        noPhotoBottom.isActive = urls.isEmpty
        photoBottom.isActive = !urls.isEmpty
        recolor()
    }

    private func recolor() {
        check.backgroundColor = isDone ? AdmCal.bar("teal") : .clear
        check.layer.borderColor = isDone ? UIColor.clear.cgColor : AdmTheme.inkMuted.resolvedColor(with: traitCollection).cgColor
    }
}


// MARK: - 사진 카드 더미(인스타 DM '사진 N장' 처럼 기울어진 카드가 겹쳐 쌓인다)

final class AdmPhotoStack: UIView {
    static let height: CGFloat = 178
    private static let card = CGSize(width: 116, height: 152)
    /// 깊이(0 = 맨 앞)별 오른쪽 밀림·기울기
    private static let dx: [CGFloat] = [0, 40, 74]
    private static let angle: [CGFloat] = [-4, 6, 11]

    private var wrappers: [UIView] = []
    private var images: [UIImageView] = []
    private let countLabel = UILabel()
    private var shown = 0
    private var token = 0

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        for _ in 0..<3 {
            let w = UIView()
            w.layer.shadowColor = UIColor.black.cgColor
            w.layer.shadowOpacity = 0.2
            w.layer.shadowRadius = 9
            w.layer.shadowOffset = CGSize(width: 0, height: 4)
            let iv = UIImageView()
            iv.contentMode = .scaleAspectFill
            iv.clipsToBounds = true
            iv.layer.cornerRadius = 16
            iv.layer.cornerCurve = .continuous
            iv.backgroundColor = AdmTheme.fill
            w.addSubview(iv)
            wrappers.append(w)
            images.append(iv)
        }
        // 뒤 카드부터 깔고 맨 앞(0)을 마지막에
        wrappers.reversed().forEach { addSubview($0) }
        countLabel.font = AdmType.caption
        countLabel.textColor = AdmTheme.inkMuted
        addSubview(countLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: CGSize {
        CGSize(width: Self.card.width + (shown > 0 ? Self.dx[shown - 1] : 0) + 96, height: Self.height)
    }

    func set(_ urls: [String]) {
        token += 1
        let mine = token
        shown = min(3, urls.count)
        for i in 0..<3 {
            wrappers[i].isHidden = i >= shown
            images[i].image = nil
        }
        countLabel.text = urls.count > 1 ? "사진 \(urls.count)장" : nil
        accessibilityLabel = urls.isEmpty ? nil : "사진 \(urls.count)장"
        invalidateIntrinsicContentSize()
        setNeedsLayout()
        for i in 0..<shown {
            guard let url = URL(string: urls[i]) else { continue }
            if let hit = AdmImageCache.cached(url) {
                images[i].image = hit
                continue
            }
            Task { @MainActor [weak self] in
                let image = await AdmImageCache.load(url)
                guard let self, self.token == mine else { return }
                UIView.transition(with: self.images[i], duration: 0.2, options: .transitionCrossDissolve) { self.images[i].image = image }
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = Self.card
        let baseX = size.width / 2 + 8
        let baseY = bounds.height / 2
        for i in 0..<3 {
            let w = wrappers[i]
            w.transform = .identity
            w.bounds = CGRect(origin: .zero, size: size)
            // 카드가 많을수록 뒤 카드가 더 기울고 오른쪽으로
            let depth = i
            w.center = CGPoint(x: baseX + Self.dx[depth], y: baseY - CGFloat(depth) * 3)
            let deg = shown == 1 ? -3 : Self.angle[depth]
            w.transform = CGAffineTransform(rotationAngle: deg * .pi / 180)
            images[i].frame = w.bounds
            w.layer.shadowPath = UIBezierPath(roundedRect: w.bounds, cornerRadius: 16).cgPath
        }
        countLabel.sizeToFit()
        let right = baseX + (shown > 0 ? Self.dx[shown - 1] : 0) + size.width / 2 + 14
        countLabel.frame.origin = CGPoint(x: right, y: bounds.height - countLabel.bounds.height - 10)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        wrappers.forEach { $0.layer.shadowOpacity = traitCollection.userInterfaceStyle == .dark ? 0.45 : 0.2 }
    }
}
