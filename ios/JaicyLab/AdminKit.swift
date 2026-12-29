import PhotosUI
import UIKit
import WebKit

// 팀 어드민 네이티브 화면 공용 도구: 테마(웹 어드민 '설원 밤' 색·글꼴) · JSON API(jl_admin 쿠키) · 목록 화면 바탕 · 칩·빈 화면.
// 팝업·토스트는 전부 OLPopup / OLToast(OnelinePopup.swift)로만 띄운다.

// MARK: - 글자·여백 기준표(사장 261209 — 이 값만 쓴다, 소수점·임의 값 금지)

/// 글자 계층: 한 화면에 4단계 넘게 섞지 않는다. 숫자는 digits(...) 로 고정폭.
enum AdmType {
    // 계산 속성 — 고른 글꼴(AdmFonts)이 바뀌면 다음에 그릴 때부터 따라간다
    static var largeTitle: UIFont { .systemFont(ofSize: 28, weight: .bold) }   // 화면 첫 제목(네이티브 큰 제목)
    static var title: UIFont { .systemFont(ofSize: 22, weight: .bold) }        // 시트·섹션 큰 제목
    static var headline: UIFont { .systemFont(ofSize: 17, weight: .semibold) } // 카드 제목·줄 주 글
    static var body: UIFont { .systemFont(ofSize: 16, weight: .regular) }      // 본문·입력
    static var sub: UIFont { .systemFont(ofSize: 15, weight: .regular) }       // 줄 보조 글(inkSoft)
    static var caption: UIFont { .systemFont(ofSize: 13, weight: .medium) }    // 메타·섹션 라벨(inkMuted)
    static var chip: UIFont { .systemFont(ofSize: 13, weight: .semibold) }     // 칩·작은 단추
    static var micro: UIFont { .systemFont(ofSize: 11, weight: .semibold) }    // 배지·달력 칸 막대 글만
    /// 제목류 자간
    static let titleKern: CGFloat = -0.4

    static func digits(_ font: UIFont) -> UIFont {
        let weight = (font.fontDescriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any])?[.weight] as? CGFloat ?? 0
        return .monospacedDigitSystemFont(ofSize: font.pointSize, weight: UIFont.Weight(weight))
    }
}

/// 배치 값(사장 261209 수정본: 여백 좁게)
enum AdmMetric {
    static let side: CGFloat = 16          // 화면 좌우
    static let sectionGap: CGFloat = 20    // 섹션 간격
    static let labelGap: CGFloat = 6       // 섹션 라벨 아래
    static let cardGap: CGFloat = 12       // 라벨 없는 카드끼리
    static let cardRadius: CGFloat = 20
    static let cardPad: CGFloat = 16       // 카드 안쪽 좌우
    static let rowMin: CGFloat = 52        // 한 줄(보조 글 있는 두 줄은 60)
    static let rowMin2: CGFloat = 60
    static let icon: CGFloat = 24
    static let iconCircle: CGFloat = 40
    static let chevron: CGFloat = 14
    static let buttonH: CGFloat = 52, buttonR: CGFloat = 16
    static let smallH: CGFloat = 36, smallR: CGFloat = 12
    static let chipH: CGFloat = 30, chipR: CGFloat = 14, chipPad: CGFloat = 12
    static let inputH: CGFloat = 50, inputR: CGFloat = 14
    static let emptyIcon: CGFloat = 48
    /// 카드 안 글 시작 = 화면 좌우 + 카드 안쪽
    static var inset: CGFloat { side + cardPad }
}

// MARK: - 테마

enum AdmTheme {
    /// 다크 = 웹 어드민 '설원 밤' 남색 · 라이트 = 원라인 라이트 쿨그레이(시스템 설정을 따라간다)
    static func dyn(_ dark: UInt32, _ light: UInt32, darkAlpha: CGFloat = 1, lightAlpha: CGFloat = 1) -> UIColor {
        UIColor { trait in
            trait.userInterfaceStyle == .dark ? UIColor(admHex: dark, alpha: darkAlpha) : UIColor(admHex: light, alpha: lightAlpha)
        }
    }

    static var canvas: UIColor { AdmThemes.canvas }    // 바탕(테마 물 — AdminThemes.swift)
    static let surface = dyn(0x172038, 0xFFFFFF)   // 카드
    static let hover = dyn(0x1F2A48, 0xE8EBF0)     // 눌림
    static let line = dyn(0x28334F, 0xE5E8EB)      // 테두리·구분선
    static let ink = dyn(0xEEF3FB, 0x191F28)
    static let inkSoft = dyn(0xB4C2DB, 0x4E5968)
    static let inkMuted = dyn(0x8291B2, 0x8B95A1)
    static var brand: UIColor { AdmThemes.brand }          // 강조(테마)
    static var brandSoft: UIColor { AdmThemes.brandSoft }  // 옅은 강조 면(테마)
    static let danger = dyn(0xF87171, 0xF04452)
    /// 칸 위에 얹는 옅은 채움(검색칸 등)
    static let fill = dyn(0x1F2A48, 0xF2F4F6)

    /// 웹 칩 색 — 점(500) · 글자(다크 200 / 라이트 600~700) · 바탕(500 반투명)
    struct Tone {
        let dot: UIColor
        let text: UIColor
        let fill: UIColor
    }

    private static func tone(dot: UInt32, darkText: UInt32, lightText: UInt32, darkFill: CGFloat = 0.18, lightFill: CGFloat = 0.12) -> Tone {
        Tone(dot: UIColor(admHex: dot), text: dyn(darkText, lightText), fill: dyn(dot, dot, darkAlpha: darkFill, lightAlpha: lightFill))
    }

    static func tone(_ name: String?) -> Tone {
        switch name {
        case "blue": return tone(dot: 0x3B82F6, darkText: 0xBFDBFE, lightText: 0x2563EB)
        case "green": return tone(dot: 0x10B981, darkText: 0xA7F3D0, lightText: 0x047857, darkFill: 0.16)
        case "red": return tone(dot: 0xEF4444, darkText: 0xFECACA, lightText: 0xDC2626, darkFill: 0.16, lightFill: 0.1)
        case "amber": return tone(dot: 0xF59E0B, darkText: 0xFDE68A, lightText: 0xB45309, darkFill: 0.16, lightFill: 0.14)
        case "purple": return tone(dot: 0x8B5CF6, darkText: 0xDDD6FE, lightText: 0x6D28D9)
        case "sky": return tone(dot: 0x0EA5E9, darkText: 0xBAE6FD, lightText: 0x0369A1, darkFill: 0.16)
        case "indigo": return tone(dot: 0x6366F1, darkText: 0xC7D2FE, lightText: 0x4338CA, darkFill: 0.2)
        case "pink": return tone(dot: 0xF472B6, darkText: 0xFBCFE8, lightText: 0xBE185D, darkFill: 0.16)
        case "slate": return tone(dot: 0x64748B, darkText: 0xCBD5E1, lightText: 0x475569, darkFill: 0.2)
        default:  // 쿨그레이
            return Tone(dot: dyn(0x8291B2, 0x8B95A1), text: dyn(0xC9D3E6, 0x4E5968), fill: dyn(0x8291B2, 0x8B95A1, darkAlpha: 0.18, lightAlpha: 0.14))
        }
    }

    /// 칸 바탕 = 카드 색(눌림 = hover). selectedBackgroundView 를 쓰면 배경 설정이 지워져 시스템 중립 회색이 나오므로 쓰지 않는다.
    static func paint(_ cell: UITableViewCell, color: UIColor = surface) {
        cell.selectedBackgroundView = nil
        cell.backgroundColor = color
        cell.configurationUpdateHandler = { cell, state in
            var bg = UIBackgroundConfiguration.listGroupedCell().updated(for: state)
            bg.backgroundColor = (state.isHighlighted || state.isSelected) && cell.selectionStyle != .none ? hover : color
            cell.backgroundConfiguration = bg
        }
        cell.setNeedsUpdateConfiguration()
    }

    /// 줄 끝 꺾쇠(14 · inkMuted)
    static func chevron() -> UIImageView {
        let v = UIImageView(image: icon("AdmChevron"))
        v.tintColor = inkMuted
        v.contentMode = .scaleAspectFit
        v.frame = CGRect(x: 0, y: 0, width: AdmMetric.chevron, height: AdmMetric.chevron)
        return v
    }

    static let colorChoices: [(key: String, label: String)] = [
        ("blue", "파랑"), ("green", "초록"), ("red", "빨강"), ("amber", "노랑"), ("purple", "보라"), ("gray", "회색"),
    ]

    /// 흑백아이콘(토스 mono) 템플릿 이미지
    static func icon(_ name: String) -> UIImage? { UIImage(named: name)?.withRenderingMode(.alwaysTemplate) }

    static func iconButton(_ name: String, label: String, target: Any?, action: Selector) -> UIBarButtonItem {
        let item = UIBarButtonItem(image: icon(name), style: .plain, target: target, action: action)
        item.accessibilityLabel = label
        return item
    }

    static func won(_ value: Int?) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return (f.string(from: NSNumber(value: value ?? 0)) ?? "0") + "원"
    }

    /// 'YYYY-MM-DD' ↔ Date (서울 날짜)
    static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "ko_KR")
        f.timeZone = TimeZone(identifier: "Asia/Seoul")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Seoul")
        f.dateFormat = "HH:mm"
        return f
    }()

    /// '2026-12-09' → '12월 9일 (수)'
    static func dayLabel(_ iso: String) -> String {
        guard let date = dayFormatter.date(from: iso) else { return iso }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.timeZone = TimeZone(identifier: "Asia/Seoul")
        f.dateFormat = "M월 d일 (E)"
        return f.string(from: date)
    }

    static func todayISO() -> String { dayFormatter.string(from: Date()) }

    private static let seoul: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return c
    }()

    /// 'YYYY-MM-DD' 에서 n일 뒤
    static func addDays(_ iso: String, _ n: Int) -> String {
        guard let d = dayFormatter.date(from: iso), let r = seoul.date(byAdding: .day, value: n, to: d) else { return iso }
        return dayFormatter.string(from: r)
    }

    /// from → to 며칠
    static func diffDays(_ from: String, _ to: String) -> Int {
        guard let a = dayFormatter.date(from: from), let b = dayFormatter.date(from: to) else { return 0 }
        return seoul.dateComponents([.day], from: a, to: b).day ?? 0
    }

    /// '2026-12-09' → '12.9'
    static func shortDay(_ iso: String) -> String {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? "\(p[1]).\(p[2])" : iso
    }
}

extension UIColor {
    convenience init(admHex hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

// MARK: - 느슨한 JSON (서버 숫자가 문자열로 와도 깨지지 않게)

struct AdmJSON {
    let raw: Any?

    init(_ raw: Any?) { self.raw = raw is NSNull ? nil : raw }

    subscript(_ key: String) -> AdmJSON { AdmJSON((raw as? [String: Any])?[key]) }
    var array: [AdmJSON] { (raw as? [Any])?.map { AdmJSON($0) } ?? [] }
    var object: [String: AdmJSON] { ((raw as? [String: Any]) ?? [:]).mapValues { AdmJSON($0) } }
    var isNull: Bool { raw == nil }
    var exists: Bool { raw != nil }

    var string: String? {
        if let s = raw as? String { return s }
        if let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return n.stringValue }
        return nil
    }

    /// 비었으면 nil
    var text: String? {
        guard let s = string?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return s
    }

    var str: String { string ?? "" }

    var int: Int? {
        if let n = raw as? NSNumber { return n.intValue }
        if let s = raw as? String { return Int(s) ?? Double(s).map { Int($0) } }
        return nil
    }

    var bool: Bool {
        if let n = raw as? NSNumber { return n.boolValue }
        if let s = raw as? String { return s == "true" || s == "t" || s == "1" }
        return false
    }
}

// MARK: - API

enum AdmAPI {
    @MainActor
    static func cookieValue() async -> String? {
        let host = Site.origin.host?.lowercased() ?? ""
        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        return cookies.first { c in
            let domain = c.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
            return c.name == "jl_admin" && (host == domain || host.hasSuffix("." + domain))
        }?.value
    }

    /// path 가 '/' 로 시작하면 그대로, 아니면 /api/admin/app/ 아래.
    @MainActor
    @discardableResult
    static func call(_ method: String, _ path: String, body: [String: Any]? = nil) async throws -> AdmJSON {
        guard let cookie = await cookieValue() else { throw APIError.http(401, "로그인이 필요해요.") }
        let full = path.hasPrefix("/") ? path : "/api/admin/app/" + path
        var req = URLRequest(url: Site.url(full, localized: false))
        req.httpMethod = method
        req.timeoutInterval = 20
        req.httpShouldHandleCookies = false
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("jl_admin=\(cookie)", forHTTPHeaderField: "Cookie")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        // 이 기기 푸시 토큰 — 내가 올린 건 이 기기만 알림에서 빠진다(같은 계정 다른 폰은 받는다)
        if let token = AdminPush.token { req.setValue(token, forHTTPHeaderField: "X-Push-Token") }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return try await perform(req)
    }

    @MainActor
    private static func perform(_ req: URLRequest) async throws -> AdmJSON {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw APIError.offline
        }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = AdmJSON(try? JSONSerialization.jsonObject(with: data))
        guard (200..<300).contains(code) else { throw APIError.http(code, json["error"].text) }
        return json
    }

    /// 그림 올리기(웹과 같은 /api/admin/upload — Vercel Blob). folder = event | avatar. 돌려주는 값 = 공개 URL
    @MainActor
    static func upload(_ image: UIImage, folder: String) async throws -> String {
        guard let cookie = await cookieValue() else { throw APIError.http(401, "로그인이 필요해요.") }
        let resized = image.admResized(maxSide: 1600)
        guard let data = resized.jpegData(compressionQuality: 0.82) else { throw APIError.http(400, "그림을 읽지 못했어요.") }
        let boundary = "jl-\(UUID().uuidString)"
        var body = Data()
        func add(_ s: String) { body.append(Data(s.utf8)) }
        add("--\(boundary)\r\nContent-Disposition: form-data; name=\"folder\"\r\n\r\n\(folder)\r\n")
        add("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"photo.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n")
        body.append(data)
        add("\r\n--\(boundary)--\r\n")
        var req = URLRequest(url: Site.url("/api/admin/upload", localized: false))
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.httpShouldHandleCookies = false
        req.setValue("jl_admin=\(cookie)", forHTTPHeaderField: "Cookie")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        let json = try await perform(req)
        guard let url = json["url"].text else { throw APIError.http(500, "올리지 못했어요.") }
        return url
    }

    static func imageURL(_ string: String?) -> URL? {
        guard let string, !string.isEmpty else { return nil }
        return URL(string: string, relativeTo: Site.origin)?.absoluteURL
    }
}

/// 작은 그림 캐시(아바타·식단 사진)
enum AdmImageCache {
    private static let cache = NSCache<NSURL, UIImage>()

    static func cached(_ url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }

    static func load(_ url: URL) async -> UIImage? {
        if let hit = cache.object(forKey: url as NSURL) { return hit }
        guard let (data, _) = try? await URLSession.shared.data(from: url), let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: url as NSURL)
        return image
    }
}

extension UIImage {
    func admResized(maxSide: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxSide else { return self }
        let scale = maxSide / longest
        let target = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
    }
}

// MARK: - 공용 오류 처리

extension UIViewController {
    /// 401 → 어드민 로그인으로 돌아간다 · 그 밖에는 유리 토스트
    func admHandle(_ error: Error, silent: Bool = false) {
        if let api = error as? APIError, api.status == 401 {
            sceneDelegate?.exitAdmin(openLogin: true)
            return
        }
        guard !silent else { return }
        OLToast.show(error.localizedDescription, kind: .error)
    }

    /// 서버에 바꾸기 → 성공 토스트 → then
    func admRun(_ success: String? = nil, _ work: @escaping () async throws -> Void, then: (() -> Void)? = nil) {
        Task { @MainActor in
            do {
                try await work()
                if let success { OLToast.show(success, kind: .success) }
                then?()
            } catch {
                admHandle(error)
            }
        }
    }

    /// 지우기 전 확인(원라인 팝업)
    func admConfirmDelete(_ title: String, message: String? = nil, confirm: String = "삭제", onConfirm: @escaping () -> Void) {
        OLPopup.confirm(title, message: message, confirm: confirm, cancel: "취소", destructive: true, from: self, onCancel: nil, onConfirm: onConfirm)
    }

    func admOpenWeb(_ path: String, title: String?) {
        navigationController?.pushViewController(WebTabViewController(path: path, title: title, kind: .adminTab), animated: true)
    }
}

// MARK: - 목록 화면 바탕(진입·당겨서 새로고침·실시간 바뀜(AdmLive)·화면에 있는 동안 20초마다 갱신)

class AdmTableController: UITableViewController, Reselectable {
    /// 화면에 보이는 동안 주기 갱신 간격(0 = 끔)
    var refreshInterval: TimeInterval = 20
    private(set) var hasLoaded = false
    private var loading = false
    private var timer: Timer?
    private var emptyLabel: UILabel?

    init(title: String?, style: UITableView.Style = .grouped) {
        super.init(style: style)
        self.title = title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AdmTheme.canvas
        tableView.backgroundColor = AdmTheme.canvas
        // 기본 insetGrouped 모양(회색 칸·기본 머리글) 대신 카드 조각(AdmCardSegment)·섹션 라벨(AdmSectionLabelView)을 직접 그린다
        tableView.separatorStyle = .none
        tableView.cellLayoutMarginsFollowReadableWidth = false
        tableView.sectionHeaderTopPadding = 0
        tableView.sectionHeaderHeight = UITableView.automaticDimension
        tableView.estimatedSectionHeaderHeight = 40
        tableView.sectionFooterHeight = UITableView.automaticDimension
        tableView.estimatedSectionFooterHeight = 0
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = AdmMetric.rowMin
        tableView.contentInset.bottom = 24
        tableView.keyboardDismissMode = .interactive
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "value")
        tableView.register(AdmSectionLabelView.self, forHeaderFooterViewReuseIdentifier: AdmSectionLabelView.id)
        refreshControl = UIRefreshControl()
        refreshControl?.tintColor = AdmTheme.inkMuted
        refreshControl?.addTarget(self, action: #selector(admPulled), for: .valueChanged)
        NotificationCenter.default.addObserver(self, selector: #selector(admBecameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(admLiveChanged(_:)), name: .admLiveChanged, object: nil)
    }

    /// 실시간 — 이 화면이 보는 표(nil = 아무 표나)가 바뀌면 다시 받는다
    var liveTables: Set<String>? { nil }

    @objc private func admLiveChanged(_ note: Notification) {
        guard hasLoaded, UIApplication.shared.applicationState == .active, !pausesAutoRefresh else { return }
        if let want = liveTables, let changed = note.userInfo?["tables"] as? Set<String>, want.isDisjoint(with: changed) { return }
        refresh(silent: true)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.navigationBar.overrideUserInterfaceStyle = .unspecified
        admApplyTitleFonts()
        refresh(silent: hasLoaded)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        timer?.invalidate()
        guard refreshInterval > 0 else { return }
        timer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in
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

    func reselect() {
        tableView.setContentOffset(CGPoint(x: 0, y: -tableView.adjustedContentInset.top), animated: true)
    }

    /// 하위 화면이 채운다: 서버에서 읽어 상태를 바꾸고 tableView.reloadData()
    func reload() async throws {}

    /// 입력 중·팝업이 떠 있을 때는 주기 갱신을 건너뛴다(쓰던 글이 덮이지 않게)
    var pausesAutoRefresh: Bool {
        presentedViewController != nil || tableView.isDragging || tableView.isDecelerating || view.window == nil || view.findFirstResponder() != nil
    }

    private func tick() {
        guard UIApplication.shared.applicationState == .active, !pausesAutoRefresh else { return }
        refresh(silent: true)
    }

    @objc private func admPulled() { refresh(silent: false) }

    @objc private func admBecameActive() {
        guard view.window != nil, hasLoaded else { return }
        refresh(silent: true)
    }

    func refresh(silent: Bool = true) {
        guard !loading else {
            refreshControl?.endRefreshing()
            return
        }
        loading = true
        Task { @MainActor in
            defer {
                loading = false
                refreshControl?.endRefreshing()
            }
            do {
                try await reload()
                hasLoaded = true
            } catch {
                admHandle(error, silent: silent && hasLoaded)
                if !hasLoaded { showEmpty("불러오지 못했어요.\n아래로 당겨 다시 시도해 주세요.") }
            }
        }
    }

    /// 표가 비었을 때 가운데 안내: 아이콘 48(inkMuted) + 제목(headline) + 설명(sub). 첫 줄 = 제목, 나머지 = 설명. nil 이면 숨김.
    func showEmpty(_ text: String?, icon: String = "AdmDocument") {
        guard let text else {
            tableView.backgroundView = nil
            emptyLabel = nil
            return
        }
        let lines = text.split(separator: "\n", maxSplits: 1).map(String.init)
        let holder = UIView()
        let image = UIImageView(image: AdmTheme.icon(icon))
        image.tintColor = AdmTheme.inkMuted
        image.contentMode = .scaleAspectFit
        let label = UILabel()
        label.text = lines.first
        label.font = AdmType.headline
        label.textColor = AdmTheme.ink
        label.numberOfLines = 0
        label.textAlignment = .center
        let detail = UILabel()
        detail.text = lines.count > 1 ? lines[1] : nil
        detail.isHidden = lines.count < 2
        detail.font = AdmType.sub
        detail.textColor = AdmTheme.inkSoft
        detail.numberOfLines = 0
        detail.textAlignment = .center
        let stack = UIStackView(arrangedSubviews: [image, label, detail])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 6
        stack.setCustomSpacing(12, after: image)
        stack.translatesAutoresizingMaskIntoConstraints = false
        holder.addSubview(stack)
        NSLayoutConstraint.activate([
            image.widthAnchor.constraint(equalToConstant: AdmMetric.emptyIcon),
            image.heightAnchor.constraint(equalToConstant: AdmMetric.emptyIcon),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: holder.leadingAnchor, constant: AdmMetric.inset),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: holder.trailingAnchor, constant: -AdmMetric.inset),
            stack.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: holder.safeAreaLayoutGuide.centerYAnchor, constant: -24),
        ])
        tableView.backgroundView = holder
        emptyLabel = label
    }

    // MARK: 칸 모양

    /// 테마 칸: 카드 조각 바탕(첫·끝 줄 모양은 willDisplay 에서) · 글 시작 = 화면 16 + 카드 안 16
    func themed(_ cell: UITableViewCell) -> UITableViewCell {
        AdmTable.prepare(cell)
        cell.tintColor = AdmTheme.brand
        cell.accessoryView = nil
        cell.accessoryType = .none
        cell.selectionStyle = .default
        return cell
    }

    func listCell(_ indexPath: IndexPath, text: String, secondary: String? = nil, icon: String? = nil, color: UIColor = AdmTheme.ink, subtitle: Bool = true) -> UITableViewCell {
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath))
        var c = subtitle ? UIListContentConfiguration.subtitleCell() : UIListContentConfiguration.valueCell()
        c.text = text
        c.textProperties.color = color
        c.textProperties.font = AdmType.headline
        c.secondaryText = secondary
        c.secondaryTextProperties.color = subtitle ? AdmTheme.inkSoft : AdmTheme.inkMuted
        c.secondaryTextProperties.font = AdmType.sub
        c.textToSecondaryTextVerticalPadding = 2
        AdmTable.rowMargins(&c, twoLines: subtitle && !(secondary ?? "").isEmpty)
        if let icon {
            c.image = AdmTheme.icon(icon)
            c.imageProperties.tintColor = color == AdmTheme.danger ? AdmTheme.danger : AdmTheme.inkSoft
            c.imageProperties.maximumSize = CGSize(width: AdmMetric.icon, height: AdmMetric.icon)
            c.imageProperties.reservedLayoutSize = CGSize(width: AdmMetric.icon, height: AdmMetric.icon)
            c.imageToTextPadding = 12
        }
        cell.contentConfiguration = c
        return cell
    }

    func actionCell(_ indexPath: IndexPath, _ text: String, icon: String = "AdmPlus", color: UIColor = AdmTheme.brand) -> UITableViewCell {
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath))
        var c = UIListContentConfiguration.cell()
        c.text = text
        c.textProperties.color = color
        c.textProperties.font = AdmType.headline
        c.image = AdmTheme.icon(icon)
        c.imageProperties.tintColor = color
        c.imageProperties.maximumSize = CGSize(width: AdmMetric.icon, height: AdmMetric.icon)
        c.imageProperties.reservedLayoutSize = CGSize(width: AdmMetric.icon, height: AdmMetric.icon)
        c.imageToTextPadding = 12
        AdmTable.rowMargins(&c, twoLines: false)
        cell.contentConfiguration = c
        return cell
    }

    // MARK: 섹션 라벨 · 카드 조각

    override func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard let text = self.tableView(tableView, titleForHeaderInSection: section), !text.isEmpty,
              let view = tableView.dequeueReusableHeaderFooterView(withIdentifier: AdmSectionLabelView.id) as? AdmSectionLabelView else { return nil }
        view.configure(text, footer: false, firstSection: section == 0)
        return view
    }

    override func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        if let text = self.tableView(tableView, titleForHeaderInSection: section), !text.isEmpty { return UITableView.automaticDimension }
        return section == 0 ? 8 : AdmMetric.cardGap
    }

    override func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? {
        guard let text = self.tableView(tableView, titleForFooterInSection: section), !text.isEmpty,
              let view = tableView.dequeueReusableHeaderFooterView(withIdentifier: AdmSectionLabelView.id) as? AdmSectionLabelView else { return nil }
        view.configure(text, footer: true, firstSection: false)
        return view
    }

    override func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
        if let text = self.tableView(tableView, titleForFooterInSection: section), !text.isEmpty { return UITableView.automaticDimension }
        return .leastNonzeroMagnitude
    }

    override func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        AdmTable.position(cell, in: tableView, at: indexPath)
    }

    /// 큰 제목 28 · 작은 제목 17(자간 -0.4) — 이 화면 머리에만
    func admApplyTitleFonts() {
        guard let bar = navigationController?.navigationBar else { return }
        let large: [NSAttributedString.Key: Any] = [.font: AdmType.largeTitle, .kern: AdmType.titleKern]
        let small: [NSAttributedString.Key: Any] = [.font: AdmType.headline, .kern: AdmType.titleKern]
        func tuned(_ a: UINavigationBarAppearance?) -> UINavigationBarAppearance? {
            guard let a = a?.copy() else { return nil }
            a.largeTitleTextAttributes = large
            a.titleTextAttributes = small
            return a
        }
        navigationItem.standardAppearance = tuned(bar.standardAppearance)
        navigationItem.scrollEdgeAppearance = tuned(bar.scrollEdgeAppearance ?? bar.standardAppearance)
        navigationItem.compactAppearance = tuned(bar.compactAppearance ?? bar.standardAppearance)
    }
}

/// 카드 표 공용(AdmTableController 밖의 표도 쓴다)
enum AdmTable {
    /// 칸 바탕을 카드 조각으로 · 글 여백(화면 16 + 카드 16)
    static func prepare(_ cell: UITableViewCell) {
        cell.configurationUpdateHandler = nil
        cell.backgroundConfiguration = nil
        cell.backgroundColor = .clear
        if cell is AdmCardless {
            cell.backgroundView = nil
            cell.selectedBackgroundView = nil
            cell.selectionStyle = .none
        } else {
            if !(cell.backgroundView is AdmCardSegment) { cell.backgroundView = AdmCardSegment(color: AdmTheme.surface) }
            if !(cell.selectedBackgroundView is AdmCardSegment) { cell.selectedBackgroundView = AdmCardSegment(color: AdmTheme.hover) }
        }
        let inset = AdmMetric.inset
        cell.preservesSuperviewLayoutMargins = false
        cell.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: inset, bottom: 0, trailing: inset)
        cell.contentView.preservesSuperviewLayoutMargins = false
        cell.contentView.insetsLayoutMarginsFromSafeArea = false
        cell.contentView.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 8, leading: inset, bottom: 8, trailing: inset)
    }

    /// 첫 줄·끝 줄(카드 모서리) · 꺾쇠·스위치가 붙은 줄은 글 오른쪽 여백을 줄인다
    static func position(_ cell: UITableViewCell, in tableView: UITableView, at indexPath: IndexPath) {
        let rows = tableView.numberOfRows(inSection: indexPath.section)
        for case let segment as AdmCardSegment in [cell.backgroundView, cell.selectedBackgroundView] {
            segment.first = indexPath.row == 0
            segment.last = indexPath.row == rows - 1
        }
        let hasAccessory = cell.accessoryView != nil || cell.accessoryType != .none
        let trailing: CGFloat = hasAccessory ? 8 : AdmMetric.inset
        if cell.contentView.directionalLayoutMargins.trailing != trailing, !(cell is AdmCardless) {
            cell.contentView.directionalLayoutMargins.trailing = trailing
        }
    }

    /// 한 줄 52 · 보조 글 있는 두 줄 60
    static func rowMargins(_ c: inout UIListContentConfiguration, twoLines: Bool) {
        let v: CGFloat = twoLines ? 10 : 16
        c.directionalLayoutMargins = NSDirectionalEdgeInsets(top: v, leading: 0, bottom: v, trailing: 0)
        c.axesPreservingSuperviewLayoutMargins = [.horizontal]
    }
}

/// 점선 상자(빈 화면 안내) — 다크/라이트가 바뀌면 선 색을 다시 칠한다
final class AdmDashedBox: UIView {
    private let dash = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        dash.fillColor = UIColor.clear.cgColor
        dash.lineDashPattern = [5, 4]
        dash.lineWidth = 1
        layer.addSublayer(dash)
        admObserveTraits { $0.setNeedsLayout() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        dash.frame = bounds
        dash.path = UIBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerRadius: AdmMetric.cardRadius).cgPath
        dash.strokeColor = AdmTheme.line.resolvedColor(with: traitCollection).cgColor
    }
}

/// 테두리 있는 카드 상자(숫자 칸 등) — 테두리 색을 모드에 맞춰 다시 칠한다
final class AdmCardView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = AdmTheme.surface
        layer.cornerRadius = AdmMetric.cardRadius
        layer.cornerCurve = .continuous
        admObserveTraits { $0.setNeedsLayout() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        // 테두리는 다크에서만(라이트는 흰 카드가 쿨그레이 바탕 위에서 충분히 갈린다)
        let dark = traitCollection.userInterfaceStyle == .dark
        layer.borderWidth = dark ? 1 : 0
        layer.borderColor = AdmTheme.line.resolvedColor(with: traitCollection).cgColor
    }
}

/// 표 한 줄의 카드 조각: 같은 섹션 줄들이 이어져 모서리 20 카드 하나가 된다(첫 줄 위 둥글게 · 끝 줄 아래 둥글게 ·
/// 사이 hairline 은 왼쪽·오른쪽 16 들여쓰기 · 테두리는 다크만). 카드 상자를 위아래로 넘치게 그리고 잘라서 바깥 테두리만 남긴다.
final class AdmCardSegment: UIView {
    var first = true { didSet { if first != oldValue { setNeedsLayout() } } }
    var last = true { didSet { if last != oldValue { setNeedsLayout() } } }
    var color: UIColor { didSet { card.backgroundColor = color } }
    private let card = UIView()
    private let separator = UIView()

    init(color: UIColor) {
        self.color = color
        super.init(frame: .zero)
        clipsToBounds = true
        isUserInteractionEnabled = false
        card.backgroundColor = color
        card.layer.cornerRadius = AdmMetric.cardRadius
        card.layer.cornerCurve = .continuous
        separator.backgroundColor = AdmTheme.line
        addSubview(card)
        addSubview(separator)
        admObserveTraits { $0.setNeedsLayout() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let extra = AdmMetric.cardRadius * 2
        let top: CGFloat = first ? 0 : -extra
        let bottom: CGFloat = last ? 0 : extra
        let sl = safeAreaInsets.left, sr = safeAreaInsets.right   // 듀오 세로 막대 띠 · 상세 칸 자리를 피함
        card.frame = CGRect(x: AdmMetric.side + sl, y: top, width: bounds.width - AdmMetric.side * 2 - sl - sr, height: bounds.height - top + bottom)
        let dark = traitCollection.userInterfaceStyle == .dark
        card.layer.borderWidth = dark ? 1 : 0
        card.layer.borderColor = AdmTheme.line.resolvedColor(with: traitCollection).cgColor
        let hair = 1 / max(1, traitCollection.displayScale)
        separator.isHidden = last
        separator.frame = CGRect(x: AdmMetric.inset + sl, y: bounds.height - hair, width: bounds.width - AdmMetric.inset * 2 - sl - sr, height: hair)
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }
}

/// 표 섹션 라벨(카드 위 · caption · 카드 안 글과 같은 세로줄)
final class AdmSectionLabelView: UITableViewHeaderFooterView {
    static let id = "AdmSectionLabel"
    let label = UILabel()
    private var top: NSLayoutConstraint!
    private var bottom: NSLayoutConstraint!

    override init(reuseIdentifier: String?) {
        super.init(reuseIdentifier: reuseIdentifier)
        var bg = UIBackgroundConfiguration.clear()
        bg.backgroundColor = .clear
        backgroundConfiguration = bg
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(label)
        top = label.topAnchor.constraint(equalTo: contentView.topAnchor)
        bottom = label.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        let trailing = label.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -AdmMetric.inset)
        trailing.priority = .defaultHigh
        NSLayoutConstraint.activate([top, bottom, trailing, label.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: AdmMetric.inset)])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// 표가 titleForHeader 글을 기본 글칸에 또 넣어 겹쳐 그리던 것 — 내 라벨만 남긴다
    override func layoutSubviews() {
        super.layoutSubviews()
        textLabel?.isHidden = true
        for v in contentView.subviews where v !== label { v.isHidden = true }
    }

    func configure(_ text: String, footer: Bool, firstSection: Bool) {
        automaticallyUpdatesContentConfiguration = false
        label.text = text
        label.font = AdmType.caption
        label.textColor = AdmTheme.inkMuted
        top.constant = footer ? 8 : (firstSection ? 8 : AdmMetric.sectionGap)
        bottom.constant = footer ? 0 : -AdmMetric.labelGap
    }
}

/// 카드 없이 바탕에 바로 놓이는 칸(숫자 타일 등)
protocol AdmCardless {}

extension UIView {
    /// 다크/라이트 바뀜 알림(iOS 17+ registerForTraitChanges · 그 전은 layoutSubviews 가 trait 바뀔 때 다시 불린다)
    func admObserveTraits(_ handler: @escaping (UIView) -> Void) {
        if #available(iOS 17.0, *) {
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: UIView, _: UITraitCollection) in handler(view) }
        }
    }
}

extension UIControl {
    /// 재사용 칸에 쌓인 UIAction·타깃을 모두 뗀다
    func admRemoveAllHandlers() {
        enumerateEventHandlers { action, target, event, _ in
            if let action { removeAction(action, for: event) }
            if let (t, sel) = target { removeTarget(t, action: sel, for: event) }
        }
    }
}

extension NSLayoutConstraint {
    func withPriority(_ p: UILayoutPriority) -> NSLayoutConstraint {
        priority = p
        return self
    }
}

extension UIView {
    func findFirstResponder() -> UIView? {
        if isFirstResponder { return self }
        for sub in subviews {
            if let hit = sub.findFirstResponder() { return hit }
        }
        return nil
    }
}

// MARK: - 칩(웹 Chip 과 같은 반투명 바탕 + 밝은 글자)

final class AdmChipLabel: UILabel {
    /// 칩 = 높이 30 · 모서리 14 · 좌우 12 · 13 semibold
    var insets = UIEdgeInsets(top: 0, left: AdmMetric.chipPad, bottom: 0, right: AdmMetric.chipPad)

    convenience init(_ text: String, tone: AdmTheme.Tone) {
        self.init(frame: .zero)
        apply(text, tone: tone)
    }

    func apply(_ text: String, tone: AdmTheme.Tone) {
        self.text = text
        font = AdmType.chip
        textColor = tone.text
        backgroundColor = tone.fill
        layer.cornerRadius = AdmMetric.chipR
        layer.cornerCurve = .continuous
        layer.masksToBounds = true
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: insets)) }

    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: s.width + insets.left + insets.right, height: AdmMetric.chipH)
    }
}

/// 제목 + 부제 + 오른쪽 칩들 칸(목록 공용)
final class AdmRowCell: UITableViewCell {
    static let id = "AdmRowCell"
    let titleLabel = UILabel()
    let subLabel = UILabel()
    let metaLabel = UILabel()
    let chips = UIStackView()
    let leadingDot = UIView()
    let progress = UIProgressView(progressViewStyle: .bar)
    private let textStack = UIStackView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        titleLabel.font = AdmType.headline
        titleLabel.textColor = AdmTheme.ink
        titleLabel.numberOfLines = 2
        subLabel.font = AdmType.sub
        subLabel.textColor = AdmTheme.inkSoft
        subLabel.numberOfLines = 3
        metaLabel.font = AdmType.caption
        metaLabel.textColor = AdmTheme.inkMuted
        metaLabel.numberOfLines = 1
        chips.axis = .horizontal
        chips.spacing = 6
        chips.alignment = .center
        leadingDot.layer.cornerRadius = 4
        leadingDot.translatesAutoresizingMaskIntoConstraints = false
        progress.trackTintColor = AdmTheme.line
        progress.progressTintColor = AdmTheme.brand
        progress.layer.cornerRadius = 2
        progress.clipsToBounds = true

        let chipRow = UIStackView(arrangedSubviews: [chips, UIView()])
        chipRow.axis = .horizontal
        textStack.axis = .vertical
        textStack.spacing = 2
        [titleLabel, subLabel, chipRow, progress, metaLabel].forEach { textStack.addArrangedSubview($0) }
        textStack.setCustomSpacing(8, after: subLabel)
        textStack.setCustomSpacing(8, after: chipRow)
        textStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(leadingDot)
        contentView.addSubview(textStack)
        NSLayoutConstraint.activate([
            leadingDot.widthAnchor.constraint(equalToConstant: 8),
            leadingDot.heightAnchor.constraint(equalToConstant: 8),
            leadingDot.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            leadingDot.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            textStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            textStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: AdmMetric.rowMin).withPriority(.defaultHigh),
            textStack.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            progress.heightAnchor.constraint(equalToConstant: 4),
        ])
        dotLeading = textStack.leadingAnchor.constraint(equalTo: leadingDot.trailingAnchor, constant: 10)
        plainLeading = textStack.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor)
        plainLeading.isActive = true
    }

    private var dotLeading: NSLayoutConstraint!
    private var plainLeading: NSLayoutConstraint!

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(title: String, sub: String? = nil, meta: String? = nil, chips items: [(String, AdmTheme.Tone)] = [], dot: UIColor? = nil, progress value: Float? = nil, strike: Bool = false) {
        titleLabel.numberOfLines = 2
        titleLabel.font = AdmType.headline
        subLabel.numberOfLines = 3
        metaLabel.textColor = AdmTheme.inkMuted
        if strike {
            titleLabel.attributedText = NSAttributedString(string: title, attributes: [.strikethroughStyle: NSUnderlineStyle.single.rawValue, .foregroundColor: AdmTheme.inkMuted])
        } else {
            titleLabel.attributedText = nil
            titleLabel.text = title
            titleLabel.textColor = AdmTheme.ink
        }
        subLabel.text = sub
        subLabel.isHidden = sub?.isEmpty ?? true
        metaLabel.text = meta
        metaLabel.isHidden = meta?.isEmpty ?? true
        chips.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (text, tone) in items { chips.addArrangedSubview(AdmChipLabel(text, tone: tone)) }
        chips.superview?.isHidden = items.isEmpty
        if let dot {
            leadingDot.isHidden = false
            leadingDot.backgroundColor = dot
            plainLeading.isActive = false
            dotLeading.isActive = true
        } else {
            leadingDot.isHidden = true
            dotLeading.isActive = false
            plainLeading.isActive = true
        }
        if let value {
            progress.isHidden = false
            progress.progress = value
        } else {
            progress.isHidden = true
        }
    }
}

// MARK: - 입력 칸 (설정형 폼)

/// 왼쪽 이름 + 오른쪽 입력/고르기 한 줄
final class AdmFieldCell: UITableViewCell {
    let nameLabel = UILabel()
    let field = UITextField()
    let valueButton = UIButton(type: .system)
    let picker = UIDatePicker()
    let toggle = UISwitch()
    private let stack = UIStackView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        nameLabel.font = AdmType.sub
        nameLabel.textColor = AdmTheme.inkSoft
        nameLabel.setContentHuggingPriority(.required, for: .horizontal)
        nameLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        field.font = AdmType.body
        field.textColor = AdmTheme.ink
        field.textAlignment = .right
        field.clearButtonMode = .whileEditing
        field.returnKeyType = .done
        valueButton.contentHorizontalAlignment = .trailing
        valueButton.titleLabel?.font = AdmType.body
        valueButton.setTitleColor(AdmTheme.brand, for: .normal)
        picker.preferredDatePickerStyle = .compact
        picker.locale = Locale(identifier: "ko_KR")
        picker.timeZone = TimeZone(identifier: "Asia/Seoul")
        picker.tintColor = AdmTheme.brand
        toggle.onTintColor = AdmTheme.brand
        stack.axis = .horizontal
        stack.spacing = 12
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        [nameLabel, field, valueButton, picker, toggle].forEach { stack.addArrangedSubview($0) }
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            stack.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            stack.heightAnchor.constraint(greaterThanOrEqualToConstant: 36),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    enum Kind { case text, button, date, time, toggle }

    func setup(_ name: String, kind: Kind) {
        nameLabel.text = name
        field.isHidden = kind != .text
        valueButton.isHidden = kind != .button
        picker.isHidden = kind != .date && kind != .time
        toggle.isHidden = kind != .toggle
        if kind == .date { picker.datePickerMode = .date }
        if kind == .time {
            picker.datePickerMode = .time
            picker.minuteInterval = 5
        }
        [field, valueButton, picker, toggle].forEach { $0.admRemoveAllHandlers() }
        field.keyboardType = .default
        field.isSecureTextEntry = false
        field.isEnabled = true
        field.font = AdmType.body
        field.inputAccessoryView = nil
        field.delegate = nil
        valueButton.menu = nil
        valueButton.showsMenuAsPrimaryAction = false
    }
}

/// 여러 줄 글 입력 칸
final class AdmTextViewCell: UITableViewCell, UITextViewDelegate {
    let textView = UITextView()
    private let placeholder = UILabel()
    var onChange: ((String) -> Void)?
    var onEnd: ((String) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        textView.font = AdmType.body
        textView.textColor = AdmTheme.ink
        textView.backgroundColor = .clear
        textView.isScrollEnabled = false
        textView.delegate = self
        textView.textContainerInset = UIEdgeInsets(top: 10, left: 0, bottom: 10, right: 0)
        textView.textContainer.lineFragmentPadding = 0
        textView.translatesAutoresizingMaskIntoConstraints = false
        placeholder.font = AdmType.body
        placeholder.textColor = AdmTheme.inkMuted
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(textView)
        contentView.addSubview(placeholder)
        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 2),
            textView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -2),
            textView.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            textView.heightAnchor.constraint(greaterThanOrEqualToConstant: 96),
            placeholder.topAnchor.constraint(equalTo: textView.topAnchor, constant: 10),
            placeholder.leadingAnchor.constraint(equalTo: textView.leadingAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func setup(text: String, placeholder: String) {
        textView.text = text
        self.placeholder.text = placeholder
        self.placeholder.isHidden = !text.isEmpty
    }

    func textViewDidEndEditing(_ textView: UITextView) { onEnd?(textView.text) }

    func textViewDidChange(_ textView: UITextView) {
        placeholder.isHidden = !textView.text.isEmpty
        onChange?(textView.text)
        // 높이를 글에 맞춘다
        if let table = superview as? UITableView ?? superview?.superview as? UITableView {
            UIView.performWithoutAnimation {
                table.beginUpdates()
                table.endUpdates()
            }
        }
    }
}

// MARK: - 사진 고르기

final class AdmPhotoPicker: NSObject, PHPickerViewControllerDelegate {
    private var completion: ((UIImage) -> Void)?
    private static var current: AdmPhotoPicker?

    static func pick(from vc: UIViewController, completion: @escaping (UIImage) -> Void) {
        let picker = AdmPhotoPicker()
        picker.completion = completion
        current = picker
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let controller = PHPickerViewController(configuration: config)
        controller.delegate = picker
        vc.present(controller, animated: true)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        let done = completion
        AdmPhotoPicker.current = nil
        guard let provider = results.first?.itemProvider, provider.canLoadObject(ofClass: UIImage.self) else { return }
        provider.loadObject(ofClass: UIImage.self) { object, _ in
            guard let image = object as? UIImage else { return }
            DispatchQueue.main.async { done?(image) }
        }
    }
}

// MARK: - HTML 본문 → 읽기용 글

enum AdmHTML {
    /// 서식 있는 일정 본문을 읽기 전용으로 보여 준다(편집은 웹 편집기 — 서식을 깨지 않게)
    static func attributed(_ html: String?) -> NSAttributedString? {
        guard let html, !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let styled = """
        <style>body{font-family:-apple-system;font-size:16px;line-height:1.5}img{max-width:100%;height:auto}</style>\(html)
        """
        guard let data = styled.data(using: .utf8),
              let text = try? NSMutableAttributedString(
                  data: data,
                  options: [.documentType: NSAttributedString.DocumentType.html, .characterEncoding: String.Encoding.utf8.rawValue],
                  documentAttributes: nil) else { return nil }
        while text.string.hasSuffix("\n") { text.deleteCharacters(in: NSRange(location: text.length - 1, length: 1)) }
        // 글 색 = 동적 ink(다크/라이트 따라) · 링크 = brand
        let all = NSRange(location: 0, length: text.length)
        text.addAttribute(.foregroundColor, value: AdmTheme.ink, range: all)
        text.enumerateAttribute(.link, in: all) { value, range, _ in
            if value != nil { text.addAttribute(.foregroundColor, value: AdmTheme.brand, range: range) }
        }
        return text
    }

    static func plain(_ html: String?) -> String {
        guard let html else { return "" }
        var s = html.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "</(p|div|li|h[1-6])>", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (k, v) in ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'"] { s = s.replacingOccurrences(of: k, with: v) }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// 빨간 수 배지 — 숫자 좌우 7 여백 알약
final class AdmBadgeLabel: UILabel {
    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: max(20, s.width + 14), height: 20)
    }
}

// MARK: - 칩 줄(카톡 폴더 칩 — 사장 견본 261209)

/// 가로로 미는 칩 줄. 고른 칩 = 밝은 면(라이트는 진한 면) + 굵은 글, 나머지 = 회색 면 + 옅은 글.
/// 수가 있으면 글 뒤에 빨간 알약 배지(0 이면 숨김).
final class AdmChipBar: UIView {
    var onSelect: ((Int) -> Void)?
    private(set) var selectedIndex = 0
    private let scroll = UIScrollView()
    private let row = UIStackView()
    private var chips: [AdmFolderChip] = []

    init(titles: [String]) {
        super.init(frame: .zero)
        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceHorizontal = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)
        row.axis = .horizontal
        row.spacing = 8
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(row)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: AdmMetric.side),
            row.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -AdmMetric.side),
            row.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
        ])
        for (i, title) in titles.enumerated() {
            let chip = AdmFolderChip(title: title)
            chip.addAction(UIAction { [weak self] _ in self?.tap(i) }, for: .touchUpInside)
            chips.append(chip)
            row.addArrangedSubview(chip)
        }
        restyle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func setCounts(_ counts: [Int?]) {
        for (i, chip) in chips.enumerated() { chip.count = counts[safe: i] ?? nil }
    }

    func select(_ index: Int) {
        selectedIndex = index
        restyle()
    }

    private func tap(_ index: Int) {
        guard index != selectedIndex else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        selectedIndex = index
        restyle()
        if let chip = chips[safe: index] { scroll.scrollRectToVisible(chip.frame.insetBy(dx: -AdmMetric.side, dy: 0), animated: true) }
        onSelect?(index)
    }

    private func restyle() {
        for (i, chip) in chips.enumerated() { chip.isOn = i == selectedIndex }
    }
}

/// 칩 하나: [글 | (빨간 수 배지)] · 높이 36 · 알약
final class AdmFolderChip: UIControl {
    static let onFill = AdmTheme.dyn(0xF2F2F2, 0x191F28)
    static let onText = AdmTheme.dyn(0x111111, 0xFFFFFF)
    static let offFill = AdmTheme.dyn(0x232C45, 0xF2F4F6)
    static let offText = AdmTheme.dyn(0xC9D1DE, 0x4E5968)
    static let badgeFill = UIColor(admHex: 0xF0533C)

    private let label = UILabel()
    private let badge = AdmBadgeLabel()
    private let stack = UIStackView()

    var isOn = false { didSet { update() } }
    var count: Int? { didSet { update() } }

    init(title: String) {
        super.init(frame: .zero)
        label.text = title
        badge.textColor = .white
        badge.font = .monospacedDigitSystemFont(ofSize: 13, weight: .bold)
        badge.textAlignment = .center
        badge.backgroundColor = Self.badgeFill
        badge.layer.cornerRadius = 10
        badge.clipsToBounds = true
        stack.axis = .horizontal
        stack.spacing = 6
        stack.alignment = .center
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(label)
        stack.addArrangedSubview(badge)
        addSubview(stack)
        layer.cornerCurve = .continuous
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 36),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            badge.heightAnchor.constraint(equalToConstant: 20),
            badge.widthAnchor.constraint(greaterThanOrEqualToConstant: 20),
        ])
        update()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
    }

    override var isHighlighted: Bool {
        didSet { UIView.animate(withDuration: 0.16) { self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.96, y: 0.96) : .identity } }
    }

    private func update() {
        backgroundColor = isOn ? Self.onFill : Self.offFill
        label.textColor = isOn ? Self.onText : Self.offText
        label.font = .systemFont(ofSize: 16, weight: isOn ? .bold : .semibold)
        if let count, count > 0 {
            badge.isHidden = false
            badge.text = count > 999 ? "999+" : "\(count)"
        } else {
            badge.isHidden = true
        }
        accessibilityLabel = (label.text ?? "") + ((count ?? 0) > 0 ? " \(count!)건" : "")
        accessibilityTraits = isOn ? [.button, .selected] : .button
        isAccessibilityElement = true
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
