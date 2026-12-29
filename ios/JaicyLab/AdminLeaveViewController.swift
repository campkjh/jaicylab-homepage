import Charts
import SwiftUI
import UIKit

// 휴가 — 한 사람이 1년에 12개. 일정에 이름을 붙이면(leave_of) 그 날수만큼 줄어든다. 주말·공휴일은 서버가 빼고 센다.
// 같은 화면에서 쉰 날 분석(쉰 날·일한 날·월별·요일별·같이 쉰 날·일정 종류)까지 본다.

struct AdmLeavePerson {
    struct Use {
        let id: Int
        let title: String
        let start: String
        let end: String
        let days: Int
    }

    let name: String
    let color: String
    let total: Int
    let used: Int
    let left: Int
    let uses: [Use]

    static func list(_ j: AdmJSON) -> [AdmLeavePerson] {
        j["people"].array.map { p in
            AdmLeavePerson(name: p["name"].str, color: p["color"].text ?? "gray", total: p["total"].int ?? 0, used: p["used"].int ?? 0, left: p["left"].int ?? 0,
                           uses: p["uses"].array.map { Use(id: $0["id"].int ?? 0, title: $0["title"].str, start: $0["start"].str, end: $0["end"].str, days: $0["days"].int ?? 0) })
        }
    }
}

/// 쉰 날 분석(schedule/report)
private struct AdmLeaveReport {
    struct Fact {
        let label: String
        let note: String?
        let value: String
    }
    struct Person {
        let sum: AdmLeavePerson
        let months: [Int]
        let weekdays: [Int]
        let facts: [Fact]
    }

    let year: Int
    let years: [Int]
    let people: [Person]
    let together: [String]
    let kinds: [(name: String, count: Int)]

    init(_ j: AdmJSON) {
        year = j["year"].int ?? 0
        years = j["years"].array.compactMap(\.int)
        together = j["together"].array.map(\.str)
        kinds = j["kinds"].array.map { ($0["name"].str, $0["count"].int ?? 0) }
        let sums = AdmLeavePerson.list(j)
        people = zip(j["people"].array, sums).map { p, sum in
            var facts: [Fact] = []
            let rested = p["rested"]["total"].int ?? 0, worked = p["worked"].int ?? 0
            if rested + worked > 0 {
                facts.append(Fact(label: "쉰 날", note: "휴가 \(p["rested"]["leave"].int ?? 0) · 주말 \(p["rested"]["weekend"].int ?? 0) · 공휴일 \(p["rested"]["holiday"].int ?? 0)", value: "\(rested)일"))
                facts.append(Fact(label: "일한 날", note: nil, value: "\(worked)일"))
            }
            if let n = p["longest"]["days"].int { facts.append(Fact(label: "가장 길게 쉰 때", note: Self.span(p["longest"]["start"].str, p["longest"]["end"].str), value: "\(n)일")) }
            if let n = p["last"]["days"].int { facts.append(Fact(label: "마지막 휴가", note: Self.day(p["last"]["date"].str), value: n == 0 ? "오늘" : "\(n)일 전")) }
            if let n = p["next"]["days"].int { facts.append(Fact(label: "다음 휴가", note: Self.day(p["next"]["date"].str), value: "\(n)일 뒤")) }
            return Person(sum: sum, months: p["months"].array.map { $0.int ?? 0 }, weekdays: p["weekdays"].array.map { $0.int ?? 0 }, facts: facts)
        }
    }

    static func day(_ iso: String) -> String { AdmTheme.dayLabel(iso) }
    static func span(_ a: String, _ b: String) -> String { a == b ? day(a) : "\(day(a)) – \(day(b))" }
}

final class AdminLeaveViewController: AdmTableController {
    private enum Row {
        case sum(AdmLeavePerson)
        case fact(AdmLeaveReport.Fact)
        case bars(title: String, labels: [String], values: [Int], top: Int, color: String)
        case use(AdmLeavePerson.Use, String)
        case days([String])
        case kinds([(name: String, count: Int)])
    }

    private var sections: [(title: String?, rows: [Row])] = []
    /// 보는 해(nil = 올해)
    private var year: Int?

    init() {
        super.init(title: "휴가")
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.backButtonDisplayMode = .minimal
        sections = AdmScheduleMeta.leave.map { (nil, [.sum($0)]) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var liveTables: Set<String>? { ["schedule_events"] }

    /// 그 해 첫 평일(1월 1일은 공휴일이라 휴가로 세지 않는다)
    private static func firstWorkday(_ year: Int) -> String {
        var day = "\(year)-01-02"
        while [0, 6].contains(AdmTheme.diffDays("1970-01-04", day) % 7) { day = AdmTheme.addDays(day, 1) }   // 1970-01-04 = 일요일
        return day
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(AdmLeaveCell.self, forCellReuseIdentifier: AdmLeaveCell.id)
        tableView.register(AdmRowCell.self, forCellReuseIdentifier: AdmRowCell.id)
        let add = UIBarButtonItem(title: "휴가 쓰기", primaryAction: UIAction { [weak self] _ in
            guard let self else { return }
            let now = Calendar.current.component(.year, from: Date())
            self.compose(nil, date: self.year.flatMap { $0 == now ? nil : Self.firstWorkday($0) }, leaveOf: AdmScheduleMeta.me ?? AdmScheduleMeta.leave.first?.name)
        })
        add.tintColor = AdmTheme.ink
        navigationItem.rightBarButtonItem = add
    }

    override func reload() async throws {
        async let meta = AdmScheduleMeta.load()   // 일정 쓰기의 '남은 수'도 같이 새로
        let json = try await AdmAPI.call("GET", "schedule/report" + (year.map { "?year=\($0)" } ?? ""))
        _ = try? await meta
        show(AdmLeaveReport(json["report"]))
    }

    private func show(_ r: AdmLeaveReport) {
        let top = max(1, r.people.flatMap(\.months).max() ?? 1), topDay = max(1, r.people.flatMap(\.weekdays).max() ?? 1)
        sections = r.people.map { p in
            let c = p.sum.color
            let charts: [Row] = p.months.allSatisfy { $0 == 0 } ? [] : [   // 쓴 날이 없는 해는 빈 그래프를 그리지 않는다
                .bars(title: "월별", labels: (1...12).map(String.init), values: p.months, top: top, color: c),
                .bars(title: "요일별", labels: ["월", "화", "수", "목", "금"], values: p.weekdays, top: topDay, color: c),
            ]
            return (nil, [.sum(p.sum)] + p.facts.map { .fact($0) } + charts + p.sum.uses.map { .use($0, c) })
        }
        if !r.together.isEmpty { sections.append(("같이 쉰 날 \(r.together.count)일", [.days(r.together)])) }
        if !r.kinds.isEmpty { sections.append(("일정 종류 \(r.kinds.reduce(0) { $0 + $1.count })건", [.kinds(r.kinds)])) }
        title = r.years.count > 1 ? "\(r.year)년 휴가" : "휴가"
        // 해 고르기 = 제목 메뉴(시스템)
        navigationItem.titleMenuProvider = r.years.count > 1 ? { [weak self] _ in
            UIMenu(children: r.years.map { y in
                UIAction(title: "\(y)년", state: y == r.year ? .on : .off) { _ in
                    self?.year = y
                    self?.refresh(silent: true)
                }
            })
        } : nil
        tableView.reloadData()
    }

    private func compose(_ id: Int?, date: String? = nil, leaveOf: String? = nil) {
        AdminEventComposer.present(eventId: id, date: date, leaveOf: leaveOf, from: self) { [weak self] in self?.refresh(silent: true) }
    }

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].rows.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { sections[section].title }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        /// SwiftUI 칸(차트·값 줄)
        func host<V: View>(_ id: String, _ v: CGFloat, @ViewBuilder _ content: () -> V) -> UITableViewCell {
            tableView.register(UITableViewCell.self, forCellReuseIdentifier: id)
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: id, for: indexPath))
            cell.selectionStyle = .none
            cell.contentConfiguration = UIHostingConfiguration(content: content).margins(.vertical, v).margins(.horizontal, AdmMetric.inset)
            return cell
        }
        switch sections[indexPath.section].rows[indexPath.row] {
        case .sum(let p):
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmLeaveCell.id, for: indexPath)) as! AdmLeaveCell
            cell.configure(p)
            return cell
        case .fact(let f):
            return host("fact", 7) { AdmFactRow(label: f.label, note: f.note, value: f.value) }
        case let .bars(title, labels, values, top, color):
            return host("bars", 12) { AdmBars(title: title, labels: labels, values: values, top: top, color: Color(AdmTheme.tone(color).dot)) }
        case let .use(u, color):
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
            cell.configure(title: u.title, sub: AdmLeaveReport.span(u.start, u.end), chips: [("\(u.days)개", AdmTheme.tone(color))])
            cell.accessoryView = AdmTheme.chevron()
            return cell
        case .days(let days):
            return host("days", 14) {
                Text(days.map(AdmTheme.dayLabel).joined(separator: ", ")).font(Font(AdmType.sub)).foregroundStyle(Color(AdmTheme.ink)).frame(maxWidth: .infinity, alignment: .leading)
            }
        case .kinds(let kinds):
            return host("kinds", 14) { AdmKinds(kinds: kinds) }
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if case .use(let u, _) = sections[indexPath.section].rows[indexPath.row] { compose(u.id, date: u.start) }
    }
}

private struct AdmFactRow: View {
    let label: String
    let note: String?
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(Font(AdmType.body)).foregroundStyle(Color(AdmTheme.ink))
                if let note { Text(note).font(Font(AdmType.caption)).foregroundStyle(Color(AdmTheme.inkMuted)) }
            }
            Spacer(minLength: 0)
            Text(value).font(Font(AdmType.digits(AdmType.headline))).foregroundStyle(Color(AdmTheme.ink))
        }
        .accessibilityElement(children: .combine)
    }
}

/// 세로 막대 — 한 사람 색 하나, 0 이 아닌 칸 위에만 숫자. 두 사람의 높이 기준(top)은 같다
private struct AdmBars: View {
    let title: String
    let labels: [String]
    let values: [Int]
    let top: Int
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(Font(AdmType.caption)).foregroundStyle(Color(AdmTheme.inkMuted))
            Chart(Array(zip(labels, values)), id: \.0) { label, value in
                BarMark(x: .value(title, label), y: .value("휴가", value), width: .fixed(labels.count > 6 ? 12 : 20))
                    .foregroundStyle(color)
                    .clipShape(AdmTopRound())
                    .annotation(position: .top, spacing: 3) {
                        if value > 0 { Text("\(value)").font(Font(AdmType.digits(AdmType.caption))).foregroundStyle(Color(AdmTheme.ink)) }
                    }
            }
            .chartXScale(domain: labels)
            .chartYScale(domain: 0...(Double(top) * 1.28))
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks { v in
                    AxisValueLabel { Text(v.as(String.self) ?? "").font(Font(AdmType.digits(AdmType.caption))).foregroundStyle(Color(AdmTheme.inkMuted)) }
                }
            }
            .chartPlotStyle { plot in
                plot.overlay(alignment: .bottom) { Rectangle().fill(Color(AdmTheme.line)).frame(height: 1) }
            }
            .frame(height: 116)
        }
    }
}

/// 막대 끝(위)만 둥글게
private struct AdmTopRound: Shape {
    func path(in r: CGRect) -> Path {
        Path(UIBezierPath(roundedRect: r, byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: 4, height: 4)).cgPath)
    }
}

/// 가로 막대 — 일정 종류별 개수(색 하나)
private struct AdmKinds: View {
    let kinds: [(name: String, count: Int)]

    var body: some View {
        let top = CGFloat(max(1, kinds.map(\.count).max() ?? 1))
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
            ForEach(kinds, id: \.name) { k in
                GridRow {
                    Text(k.name).font(Font(AdmType.sub)).foregroundStyle(Color(AdmTheme.inkSoft)).lineLimit(1).fixedSize()
                    GeometryReader { g in
                        HStack(spacing: 8) {
                            UnevenBar().fill(Color(AdmTheme.brand)).frame(width: max(4, (g.size.width - 36) * CGFloat(k.count) / top), height: 14)
                            Text("\(k.count)").font(Font(AdmType.digits(AdmType.sub))).foregroundStyle(Color(AdmTheme.ink))
                        }
                        .frame(maxHeight: .infinity)
                    }
                    .frame(height: 20)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// 오른쪽 끝만 둥글게
    private struct UnevenBar: Shape {
        func path(in r: CGRect) -> Path {
            Path(UIBezierPath(roundedRect: r, byRoundingCorners: [.topRight, .bottomRight], cornerRadii: CGSize(width: 4, height: 4)).cgPath)
        }
    }
}

/// 한 사람 요약: 이름 · 남은 수 · 쓴 만큼 줄
private final class AdmLeaveCell: UITableViewCell {
    static let id = "AdmLeaveCell"
    private let name = UILabel()
    private let left = UILabel()
    private let bar = UIProgressView(progressViewStyle: .default)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        name.font = AdmType.headline
        name.textColor = AdmTheme.ink
        left.textColor = AdmTheme.inkMuted
        left.setContentHuggingPriority(.required, for: .horizontal)
        bar.trackTintColor = AdmTheme.fill
        let row = UIStackView(arrangedSubviews: [name, left])
        row.alignment = .firstBaseline
        let stack = UIStackView(arrangedSubviews: [row, bar])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -18),
            stack.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            bar.heightAnchor.constraint(equalToConstant: 6),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(_ p: AdmLeavePerson) {
        selectionStyle = .none
        name.text = p.name
        let text = NSMutableAttributedString(string: "\(p.left)", attributes: [.font: AdmType.digits(AdmType.largeTitle), .foregroundColor: p.left < 0 ? AdmTheme.danger : AdmTheme.ink])
        text.append(NSAttributedString(string: " / \(p.total)개 남음", attributes: [.font: AdmType.sub]))
        left.attributedText = text
        bar.progressTintColor = AdmTheme.tone(p.color).dot
        bar.progress = p.total > 0 ? min(1, max(0, Float(p.left) / Float(p.total))) : 0
    }
}
