import Combine
import Foundation

/// 앱 견적 계산(만원 단위). 웹 src/data/estimate-items.ts 의 calcEstimate 와 같은 식 — 고치면 둘 다 고칠 것.
struct EstimateResult {
    struct Role { let id: String; let mm: Double }
    var baseSum = 0.0
    var nativeAdd = 0.0
    var designAdd = 0.0
    var timeAdd = 0.0
    var subtotal = 0.0
    var vat = 0.0
    var total: Double { subtotal + vat }
    var totalMM = 0.0
    var months = 0.0
    var team: [Role] = []
}

enum NativeMode: String {
    case both, single, cross
    var mult: Double { self == .both ? 1.6 : self == .single ? 1.1 : 1 }
    /// 서버로 보내는 이름(웹과 같은 한국어)
    var base: String {
        switch self {
        case .both: return "iOS + Android 양쪽 네이티브"
        case .single: return "단일 네이티브"
        case .cross: return "크로스플랫폼 / 단일 OS"
        }
    }

    init(_ selected: Set<String>) {
        let ios = selected.contains("pf-ios"), aos = selected.contains("pf-android")
        let cross = selected.contains("pf-rn") || selected.contains("pf-flutter")
        self = cross ? .cross : ios && aos ? .both : ios || aos ? .single : .cross
    }
}

enum EstimateMath {
    /// 자바스크립트 Math.round 와 같은 반올림(.5 는 위로)
    private static func jsRound(_ v: Double) -> Double { (v + 0.5).rounded(.down) }

    static func calc(_ e: AppContent.Estimate, selected: Set<String>, design: String, timeline: String) -> EstimateResult {
        var r = EstimateResult()
        var appSum = 0.0
        var order: [String] = []                    // 역할이 처음 나온 차례(같은 값이면 이 차례를 지킨다 — 웹과 같게)
        var weight: [String: Double] = [:]
        func add(_ role: String, _ value: Double) {
            if weight[role] == nil { order.append(role) }
            weight[role, default: 0] += value
        }
        for cat in e.categories {
            var sum = 0.0
            for item in cat.items where selected.contains(item.id) {
                sum += item.price
                if cat.id != "platform" { appSum += item.price }
            }
            r.baseSum += sum
            if sum > 0, let roles = e.rolesByCategory[cat.id], !roles.isEmpty {
                for role in roles { add(role, sum / Double(roles.count)) }
            }
        }
        r.nativeAdd = appSum * (NativeMode(selected).mult - 1)
        let afterNative = r.baseSum + r.nativeAdd
        let designMult = e.designs.first { $0.id == design }?.mult ?? 1
        let timeMult = e.timelines.first { $0.id == timeline }?.mult ?? 1
        r.designAdd = afterNative * (designMult - 1)
        let afterDesign = afterNative + r.designAdd
        r.timeAdd = afterDesign * (timeMult - 1)
        r.subtotal = jsRound(afterDesign + r.timeAdd)
        r.vat = jsRound(r.subtotal * 0.1)
        r.totalMM = r.subtotal / e.manMonthRate
        if r.baseSum > 0 {
            add("pm", r.baseSum * 0.15)
            add("designer", r.baseSum * 0.12)
        }
        let sum = weight.values.reduce(0, +)
        let whole = sum == 0 ? 1 : sum
        var team: [EstimateResult.Role] = []
        for role in order {
            let mm = (weight[role] ?? 0) / whole * r.totalMM
            if mm >= 0.05 { team.append(EstimateResult.Role(id: role, mm: mm)) }
        }
        // 많은 차례로, 같으면 처음 나온 차례 그대로(웹 sort 와 같게 — Swift 정렬은 같은 값의 차례를 보장하지 않는다)
        r.team = team.enumerated().sorted { a, b in a.element.mm == b.element.mm ? a.offset < b.offset : a.element.mm > b.element.mm }.map(\.element)
        let parallel = max(2.5, min(6, Double(r.team.count) * 0.7))
        r.months = r.totalMM / parallel / (timeMult > 1 ? timeMult * 0.9 : 1)
        return r
    }

    static func price(_ ids: [String], _ prices: [String: Double]) -> Double { ids.reduce(0) { $0 + (prices[$1] ?? 0) } }
}

/// 홈페이지 견적 계산(원 단위). 웹 src/data/medinity.ts · WebQuotePanel.tsx 와 같은 식.
struct WebQuoteResult {
    struct Line: Identifiable { let id, label: String; let sub: String?; let price: Double }
    struct Group { let title: String; let items: [Line] }
    var lines: [Line] = []
    var groups: [Group] = []
    var totalPages = 0
    var basePages = 0
    var subtotal = 0.0
    var discount = 0.0
    var vat = 0.0
    var total: Double { subtotal - discount + vat }
    var totalMM: Double { subtotal / 6_000_000 }
    var months: Double { max(0.5, totalMM / 1.8) }
    var team: [(role: String, mm: Double)] {
        [("프로덕트 디자이너", 0.34), ("프론트엔드 개발자", 0.4), ("백엔드 개발자", 0.14), ("프로젝트 매니저 (PM)", 0.12)]
            .map { ($0.0, totalMM * $0.1) }.filter { $0.1 > 0 }
    }
}

struct WebQuoteState: Equatable {
    var singles: [String: String] = [:]
    var multi: Set<String> = []
    var steppers: [String: Int] = [:]
    var googleMap = true
    var discount = 0.0

    typealias Quote = AppContent.WebQuote

    init(_ q: Quote) {
        for s in q.sections {
            if s.mode == "single", let first = s.choices?.first { singles[s.id] = first.id }
            if let st = s.stepper { steppers[st.id] = st.default }
        }
    }

    var picked: Set<String> { Set(singles.values).union(multi) }

    private static func index(_ q: Quote) -> [String: (choice: Quote.Choice, section: Quote.Section)] {
        var out: [String: (Quote.Choice, Quote.Section)] = [:]
        for s in q.sections {
            for c in s.choices ?? [] {
                out[c.id] = (c, s)
                for child in c.children ?? [] { out[child.id] = (child, s) }
            }
        }
        return out
    }

    /// 하나만 고르는 묶음. 고른 것을 다시 누르면 뺀다. 묶음 상품이면 딸린 것도 같이 켠다.
    mutating func pick(_ choiceID: String, in sectionID: String, _ q: Quote) {
        if singles[sectionID] == choiceID { singles[sectionID] = nil; return }
        singles[sectionID] = choiceID
        let index = Self.index(q)
        for id in index[choiceID]?.choice.includes ?? [] {
            guard let found = index[id] else { continue }
            if found.section.mode == "single" { singles[found.section.id] = id } else if found.section.mode == "multi" { multi.insert(id) }
        }
    }

    mutating func toggle(_ choice: Quote.Choice) {
        if multi.remove(choice.id) != nil { choice.children?.forEach { multi.remove($0.id) } } else { multi.insert(choice.id) }
    }

    var extraPages: Int { max(0, steppers["extra-page"] ?? 0) }

    /// '4섹션 초과' 장수는 추가 페이지 장수를 넘을 수 없다
    func limit(_ st: Quote.Stepper) -> Int { st.id == "dense-page" ? min(st.max, extraPages) : st.max }
    func quantity(_ st: Quote.Stepper) -> Int { max(st.min, min(limit(st), steppers[st.id] ?? 0)) }
    static func price(_ st: Quote.Stepper, _ quantity: Int) -> Double { st.unitPrice * Double(max(0, quantity - (st.freeUnits ?? 0))) }

    static func languageUnit(_ pages: Int) -> Double { pages > 20 ? 300_000 : pages > 10 ? 200_000 : 100_000 }

    func included(_ q: Quote) -> Set<String> {
        let index = Self.index(q)
        return Set(picked.flatMap { index[$0]?.choice.includes ?? [] })
    }

    func totalPages(_ q: Quote) -> Int {
        let index = Self.index(q)
        return picked.reduce(0) { $0 + (index[$1]?.choice.pages ?? 0) } + extraPages
    }

    func price(_ c: Quote.Choice, pages: Int, _ q: Quote) -> Double {
        if c.perLang == true {
            let unit = Self.languageUnit(pages)
            let pair = q.chinesePair.allSatisfy(picked.contains)
            return pair && q.chinesePair.contains(c.id) ? (unit * q.chinesePairRate).rounded() : unit
        }
        return c.perPage.map { $0 * Double(pages) } ?? c.price
    }

    func result(_ q: Quote) -> WebQuoteResult {
        var r = WebQuoteResult()
        let picked = picked, included = included(q)
        r.totalPages = totalPages(q)
        r.basePages = r.totalPages - extraPages
        let pair = q.chinesePair.allSatisfy(picked.contains)
        for s in q.sections {
            var group: [WebQuoteResult.Line] = []
            for c in s.choices ?? [] where picked.contains(c.id) {
                let free = included.contains(c.id)
                let cost = free ? 0 : price(c, pages: r.totalPages, q)
                let byPage = c.perPage != nil || c.perLang == true
                let sub = free ? "\(s.title) · 기본 포함"
                    : byPage ? "\(s.title) · \(r.totalPages)페이지 기준" + (pair && q.chinesePair.contains(c.id) ? " · 2종 동시 할인" : "") : s.title
                r.lines.append(.init(id: c.id, label: c.name, sub: sub, price: cost))
                group.append(.init(id: c.id, label: c.name, sub: c.desc, price: cost))
                for child in c.children ?? [] where picked.contains(child.id) {
                    r.lines.append(.init(id: child.id, label: child.name, sub: c.name, price: child.price))
                    group.append(.init(id: child.id, label: "└ \(child.name)", sub: nil, price: child.price))
                }
            }
            if s.id == "integration", !picked.contains("int-navermap"), googleMap {
                r.lines.append(.init(id: "googlemap", label: "구글 지도 연동", sub: "연동 · 기본 무료", price: 0))
                group.append(.init(id: "googlemap", label: "구글 지도 연동", sub: "기본 무료", price: 0))
            }
            if let st = s.stepper {
                let n = quantity(st)
                if n > 0 {
                    let free = st.freeUnits.map { " · \($0)\(st.unit)까지 무료" } ?? ""
                    let cost = Self.price(st, n)
                    r.lines.append(.init(id: st.id, label: "\(st.name) \(n)\(st.unit)", sub: s.title + free, price: cost))
                    group.append(.init(id: st.id, label: "\(st.name) \(n)\(st.unit)", sub: nil, price: cost))
                }
            }
            if !group.isEmpty { r.groups.append(.init(title: s.title, items: group)) }
        }
        r.subtotal = r.lines.reduce(0) { $0 + $1.price }
        r.discount = min(max(0, discount), r.subtotal)
        r.vat = ((r.subtotal - r.discount) * q.vatRate).rounded()
        return r
    }
}

/// 자가견적 상태 — 견적 탭의 모든 화면(목록·상세·요약·요청)이 같이 본다.
@MainActor
final class EstimateModel: ObservableObject {
    enum Kind: Int { case app, web }

    @Published var kind: Kind = .app
    @Published var selected: Set<String> = [] { didSet { recalc() } }
    @Published var design = "custom" { didSet { recalc() } }
    @Published var timeline = "normal" { didSet { recalc() } }
    @Published private(set) var packageID: String?
    @Published private(set) var tierID: String?
    @Published private(set) var result = EstimateResult()
    @Published var query = ""
    @Published var web: WebQuoteState { didSet { if web != oldValue { webResult = web.result(quote) } } }
    @Published private(set) var webResult: WebQuoteResult
    // 요청 칸 — 보내기 전까지 화면을 닫아도 남는다
    @Published var phone = ""
    @Published var email = ""
    @Published var memo = ""
    @Published var agreed = false

    private(set) var content: AppContent
    private(set) var prices: [String: Double] = [:]
    private var labels: [String: String] = [:]
    private var order: [String] = []
    private var watch: AnyCancellable?

    var data: AppContent.Estimate { content.estimate }
    var text: AppContent.Estimate.Text { content.estimate.text }
    var quote: AppContent.WebQuote { content.webQuote }
    var package: AppContent.Estimate.Package? { data.packages.first { $0.id == packageID } }
    var tier: AppContent.Estimate.Tier? { data.tiers.first { $0.id == tierID } }
    var mode: NativeMode { NativeMode(selected) }

    init() {
        let c = AppContentStore.shared.content
        content = c
        web = WebQuoteState(c.webQuote)
        webResult = WebQuoteState(c.webQuote).result(c.webQuote)
        adopt(c)
        // 웹과 같은 첫 모습: 쇼핑몰 · Basic
        if let shop = c.estimate.packages.first(where: { $0.id == "shop" }) { apply(shop, tier: "basic") }
        watch = AppContentStore.shared.$content.dropFirst().sink { [weak self] in self?.adopt($0) }
    }

    /// 서버에서 새 가격·글이 오거나 언어가 바뀌면 고른 것은 두고 다시 계산한다
    private func adopt(_ c: AppContent) {
        objectWillChange.send()
        content = c
        let items = c.estimate.categories.flatMap(\.items)
        prices = Dictionary(items.map { ($0.id, $0.price) }, uniquingKeysWith: { a, _ in a })
        labels = Dictionary(items.map { ($0.id, $0.label) }, uniquingKeysWith: { a, _ in a })
        order = items.map(\.id)
        let gone = selected.subtracting(prices.keys)
        if gone.isEmpty { recalc() } else { selected.subtract(gone) }
        webResult = web.result(c.webQuote)
    }

    private func recalc() { result = EstimateMath.calc(data, selected: selected, design: design, timeline: timeline) }

    func apply(_ package: AppContent.Estimate.Package, tier: String) {
        packageID = package.id
        tierID = tier
        selected = Set(package.tiers[tier] ?? []).intersection(prices.keys)
    }

    func toggle(_ id: String) {
        packageID = nil; tierID = nil
        if selected.remove(id) == nil { selected.insert(id) }
    }

    func setAll(_ category: AppContent.Estimate.Category, on: Bool) {
        packageID = nil; tierID = nil
        let ids = category.items.map(\.id)
        if on { selected.formUnion(ids) } else { selected.subtract(ids) }
    }

    func clear() {
        packageID = nil; tierID = nil
        selected = []
    }

    func picked(in category: AppContent.Estimate.Category) -> [AppContent.Estimate.Item] { category.items.filter { selected.contains($0.id) } }

    var selectedLabels: [String] { order.filter(selected.contains).compactMap { labels[$0] } }

    var modeLabel: String {
        switch mode {
        case .both: return text.devModeBothNative
        case .single: return text.devModeSingleNative
        case .cross: return text.devModeCross
        }
    }

    // MARK: 서버로 보내기(만원 단위 — /api/inquiry · /api/ai-draft)

    private var designBase: String { data.designs.first { $0.id == design }?.base ?? "" }
    private var timelineBase: String { data.timelines.first { $0.id == timeline }?.base ?? "" }

    var isEmpty: Bool { kind == .app ? selected.isEmpty : webResult.lines.isEmpty }

    private var summary: [String: Any] {
        if kind == .web {
            let r = webResult
            return ["subtotal": (r.subtotal - r.discount) / 10_000, "vat": r.vat / 10_000, "total": r.total / 10_000,
                    "totalMM": r.totalMM, "calMonths": r.months, "selectedCount": r.lines.count, "activePkg": "홈페이지 제작"]
        }
        var s: [String: Any] = ["subtotal": result.subtotal, "vat": result.vat, "total": result.total,
                                "totalMM": result.totalMM, "calMonths": result.months, "selectedCount": selected.count,
                                "nativeMode": mode.base, "design": designBase, "timeline": timelineBase]
        s["activePkg"] = package?.label
        s["activeTier"] = tier?.label
        return s
    }

    private var itemLines: [String] {
        guard kind == .web else { return selectedLabels }
        var out = webResult.lines.map { line -> String in
            if line.label == "미포함" { return "\(line.sub ?? "") · 미포함" }   // 관리자 페이지처럼 '안 넣음'을 고른 줄
            return "\(line.label) · \(line.price == 0 ? "포함" : Won.full(line.price))"
        }
        if webResult.discount > 0 { out.append("할인 · −\(Won.full(webResult.discount))") }
        return out
    }

    func send() async throws {
        let mail = email.trimmingCharacters(in: .whitespaces)
        let _: API.OK = try await API.request("/api/inquiry", method: "POST", json: [
            "name": String(mail.split(separator: "@").first ?? ""), "phone": phone.trimmingCharacters(in: .whitespaces), "email": mail,
            "memo": memo.trimmingCharacters(in: .whitespacesAndNewlines), "summary": summary, "items": itemLines,
        ])
        phone = ""; email = ""; memo = ""; agreed = false
    }

    private struct Draft: Decodable { let text: String; let ai: Bool? }

    /// 고른 항목으로 요청사항 초안. 돌려주는 값: AI 가 썼으면 true, 정해진 틀이면 false
    func draft() async throws -> Bool {
        var body = summary
        body["items"] = itemLines
        body["packageName"] = kind == .web ? "홈페이지 제작" : package?.label
        body["tier"] = kind == .web ? nil : tier?.label
        let d: Draft = try await API.request("/api/ai-draft", method: "POST", json: body)
        memo = d.text
        return d.ai ?? false
    }
}

enum Won {
    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "ko_KR")
        f.maximumFractionDigits = 0
        return f
    }()

    static func number(_ v: Double) -> String { formatter.string(from: NSNumber(value: v.rounded())) ?? "0" }
    static func full(_ won: Double) -> String { "\(number(won))원" }
    /// 만원 단위 → "2,040만원" (외국어는 "₩20,400,000")
    static func man(_ v: Double) -> String { Site.locale == "ko" ? "\(number(v))만원" : "₩\(number(v * 10_000))" }
}

/// 견적 화면·견적서가 같이 쓰는 글자
enum QuoteText {
    /// 맨먼스 — 0.1 보다 작으면 "0.0" 대신 둘째 자리까지
    static func mm(_ v: Double) -> String { String(format: v > 0 && v < 0.1 ? "%.2f MM" : "%.1f MM", v) }
    /// 홈페이지 견적 한 줄의 값: 고른 것이 '미포함'이면 줄표, 0원이면 '포함'
    static func price(_ label: String, _ v: Double) -> String { label == "미포함" ? "–" : v == 0 ? T.included : Won.full(v) }
}
