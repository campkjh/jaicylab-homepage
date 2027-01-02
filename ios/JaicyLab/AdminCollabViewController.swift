import SwiftUI
import UIKit

// 협업 — 밖에 전달하는 계정(볼 수 있는 폴더·화면을 정해 준다) · 폴더별 캘린더 · 진행 보고 · 인수인계.
// 데이터 = /api/admin/collab/**(웹 '협업' · 맥과 같은 길). 계정을 만들고 고치는 것은 정훈만(서버가 막고, 앱은 단추를 숨긴다).

private let root = "/api/admin/collab/"

extension CollabLook {
    @MainActor static var phone: CollabLook {
        func c(_ u: UIColor) -> Color { Color(u) }
        return CollabLook(ink: c(AdmTheme.ink), soft: c(AdmTheme.inkSoft), muted: c(AdmTheme.inkMuted), line: c(AdmTheme.line), fill: c(AdmTheme.brandSoft), mark: c(AdmTheme.fill),
                          red: c(AdmTheme.danger), blue: c(AdmTheme.tone("blue").text), font: { size, weight in
                              Font(UIFont.systemFont(ofSize: size, weight: weight == .bold ? .bold : weight == .semibold ? .semibold : weight == .medium ? .medium : .regular))
                          }, strip: 16, small: 11, week: 58)
    }
}

private extension AdmJSON { var no: Int { self["id"].int ?? 0 } }

/// 카드 바탕 없는 칸(달력 · 글)
private final class AdmBareCell: UITableViewCell, AdmCardless {}

// MARK: - 첫 화면: 전달한 계정 + 폴더

final class AdminCollabViewController: AdmTableController {
    private var home = AdmJSON(nil)
    private var people: [AdmJSON] { home["partners"].array }
    private var folders: [AdmJSON] { home["clients"].array }
    private var owner: Bool { home["me"]["owner"].bool }

    init() {
        super.init(title: "협업")
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.backButtonDisplayMode = .minimal
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var liveTables: Set<String>? { ["partners", "clients"] }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(AdmRowCell.self, forCellReuseIdentifier: AdmRowCell.id)
    }

    override func reload() async throws {
        home = try await AdmAPI.call("GET", root + "home")
        navigationItem.rightBarButtonItem = owner ? AdmTheme.iconButton("AdmPlus", label: "계정 만들기", target: self, action: #selector(add)) : nil
        tableView.reloadData()
    }

    @objc private func add() { navigationController?.pushViewController(AdminPartnerViewController(nil, folders: folders), animated: true) }

    override func numberOfSections(in tableView: UITableView) -> Int { hasLoaded || home.exists ? 2 : 0 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { section == 0 ? max(1, people.count) : folders.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { section == 0 ? "전달한 계정" : folders.isEmpty ? nil : "폴더" }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 1 {
            let f = folders[indexPath.row], n = people.filter { CollabInfo.folders(of: $0).contains(f.no) }.count
            let cell = folderCell(indexPath, name: f["name"].str, count: n, color: f["color"].text, mark: f["icon"].text)
            if n == 0, var c = cell.contentConfiguration as? UIListContentConfiguration { c.secondaryText = nil; cell.contentConfiguration = c }
            return cell
        }
        guard let p = people[safe: indexPath.row] else {
            let cell = listCell(indexPath, text: "전달한 계정이 없어요", color: AdmTheme.inkMuted, subtitle: false)
            cell.selectionStyle = .none
            return cell
        }
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
        let ids = CollabInfo.folders(of: p), names = folders.filter { ids.contains($0.no) }.map { $0["name"].str }.joined(separator: " · ")
        let seen = CollabInfo.when(p["lastLoginAt"].text).map { "\($0) 접속" } ?? "아직 접속 안 함"
        cell.configure(title: p["name"].str, sub: names, meta: "\(p["loginId"].str) · \(seen)", chips: p["active"].bool ? [] : [("꺼 둠", AdmTheme.tone("gray"))])
        if owner { cell.accessoryView = AdmTheme.chevron() } else { cell.selectionStyle = .none }
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 1 {
            navigationController?.pushViewController(AdminCollabFolderViewController(folders[indexPath.row]), animated: true)
        } else if owner, let p = people[safe: indexPath.row] {
            navigationController?.pushViewController(AdminPartnerViewController(p, folders: folders), animated: true)
        }
    }
}

// MARK: - 폴더 하나: 캘린더 · 진행 보고 · 인수인계

final class AdminCollabFolderViewController: AdmTableController {
    private enum Part: Int { case calendar, reports, handover }

    private let folder: AdmJSON
    private var part = Part.calendar
    private let chips = AdmChipBar(titles: ["캘린더", "진행 보고", "인수인계"])
    private var ym = String(AdmTheme.todayISO().prefix(7))
    private var day = AdmTheme.todayISO()
    private var events: [AdmJSON] = []
    private var reports: [AdmJSON] = []
    private var people: [AdmJSON] = []
    private var note = AdmJSON(nil)
    private var blocks: [CollabText.Block] = []
    /// 받아 둔 칸(받기 전에는 빈 글을 띄우지 않는다)
    private var got: Set<Int> = []

    init(_ folder: AdmJSON) {
        self.folder = folder
        super.init(title: folder["name"].str)
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.backButtonDisplayMode = .minimal
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var liveTables: Set<String>? { ["collab_events", "collab_reports", "collab_handover", "partners"] }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(AdmRowCell.self, forCellReuseIdentifier: AdmRowCell.id)
        for id in ["month", "block"] { tableView.register(AdmBareCell.self, forCellReuseIdentifier: id) }
        let head = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 52))
        chips.translatesAutoresizingMaskIntoConstraints = false
        head.addSubview(chips)
        NSLayoutConstraint.activate([
            chips.topAnchor.constraint(equalTo: head.topAnchor, constant: 8),
            chips.heightAnchor.constraint(equalToConstant: 36),
            chips.leadingAnchor.constraint(equalTo: head.safeAreaLayoutGuide.leadingAnchor),
            chips.trailingAnchor.constraint(equalTo: head.safeAreaLayoutGuide.trailingAnchor),
        ])
        tableView.tableHeaderView = head
        chips.onSelect = { [weak self] i in
            guard let self, let t = Part(rawValue: i) else { return }
            self.part = t
            self.draw()
            self.load()
        }
        draw()
    }

    override func reload() async throws {
        let id = folder.no, now = part, month = ym
        switch now {
        case .calendar:
            let list = try await AdmAPI.call("GET", root + "calendar?client=\(id)&ym=\(month)")["events"].array
            guard month == ym else { return }
            events = list
        case .reports:
            async let list = AdmAPI.call("GET", root + "reports?client=\(id)")
            async let home = AdmAPI.call("GET", root + "home")
            reports = try await list["reports"].array
            people = CollabInfo.reporters(try await home, id)
        case .handover:
            note = try await AdmAPI.call("GET", root + "handover?client=\(id)")
            blocks = CollabText.blocks(note["body"].str)
        }
        got.insert(now.rawValue)
        draw()
    }

    /// 칸 · 달을 바꾼 직후 — 주기 갱신이 도는 중이어도 기다리지 않고 받는다
    private func load() {
        Task { @MainActor in
            do { try await reload() } catch { admHandle(error) }
        }
    }

    private func draw() {
        let ready = got.contains(part.rawValue)
        showEmpty(!ready ? nil : part == .reports && reports.isEmpty ? "진행 보고가 없어요" : part == .handover && blocks.isEmpty ? "인수인계 글이 없어요" : nil)
        var items: [UIBarButtonItem] = []
        switch part {
        case .calendar: items = [AdmTheme.iconButton("AdmPlus", label: "일정 추가", target: self, action: #selector(add))]
        case .reports: items = [AdmTheme.iconButton("AdmPlus", label: "보고 요청", target: self, action: #selector(add))]
        case .handover where ready:
            items = [AdmTheme.iconButton("AdmPencil", label: "고치기", target: self, action: #selector(add))]
            if !blocks.isEmpty {
                let share = UIBarButtonItem(image: UIImage(systemName: "square.and.arrow.up"), primaryAction: UIAction { [weak self] _ in self?.share() })
                share.accessibilityLabel = "파일로 보내기"
                share.tintColor = AdmTheme.ink
                items.append(share)
            }
        default: break
        }
        navigationItem.rightBarButtonItems = items
        tableView.reloadData()
    }

    @objc private func add() {
        switch part {
        case .calendar: open(event: nil)
        case .reports:
            guard got.contains(part.rawValue) else { return }
            guard !people.isEmpty else { return OLToast.show("이 폴더의 진행 보고를 낼 계정이 없어요", kind: .warning) }
            navigationController?.pushViewController(AdminCollabForm.ask(folder: folder.no, people: people), animated: true)
        case .handover: navigationController?.pushViewController(AdminCollabForm.handover(folder: folder.no, text: note["body"].str), animated: true)
        }
    }

    private func open(event: AdmJSON?) { navigationController?.pushViewController(AdminCollabForm.event(event, folder: folder.no, day: day), animated: true) }

    private func share() {
        let name = "\(folder["name"].str) 인수인계.md".components(separatedBy: CharacterSet(charactersIn: "/\\:")).joined(separator: " ")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        guard (try? Data(note["body"].str.utf8).write(to: url)) != nil else { return OLToast.show("파일을 만들지 못했어요", kind: .error) }
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.popoverPresentationController?.barButtonItem = navigationItem.rightBarButtonItems?.last
        present(sheet, animated: true)
    }

    private func move(_ n: Int) {
        ym = CollabDay.shift(ym, n)
        day = ym == AdmTheme.todayISO().prefix(7) ? AdmTheme.todayISO() : ym + "-01"
        events = []
        tableView.reloadData()
        load()
    }

    private func pick(_ d: String) {
        UISelectionFeedbackGenerator().selectionChanged()
        if !d.hasPrefix(ym) {
            ym = String(d.prefix(7))
            load()
        }
        day = d
        tableView.reloadData()
    }

    // MARK: 표

    private var today: [AdmJSON] { CollabDay.on(day, events) }

    override func numberOfSections(in tableView: UITableView) -> Int { part == .calendar ? 2 : 1 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch part {
        case .calendar: return section == 0 ? 1 : max(1, today.count)
        case .reports: return reports.count
        case .handover: return blocks.count
        }
    }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { part == .calendar && section == 1 ? AdmTheme.dayLabel(day) : nil }

    private func bare<V: View>(_ id: String, _ indexPath: IndexPath, _ v: CGFloat, @ViewBuilder _ content: () -> V) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: id, for: indexPath)
        AdmTable.prepare(cell)
        cell.contentConfiguration = UIHostingConfiguration(content: content).margins(.vertical, v).margins(.horizontal, AdmMetric.side).minSize(width: 0, height: 0)
        return cell
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch part {
        case .calendar where indexPath.section == 0:
            return bare("month", indexPath, 4) {
                VStack(spacing: 4) {
                    HStack(spacing: 4) {
                        Text(CollabDay.title(ym)).font(Font(AdmType.digits(AdmType.title))).foregroundStyle(Color(AdmTheme.ink))
                        Spacer(minLength: 0)
                        AdmMonthButton(back: true, label: "지난달") { [weak self] in self?.move(-1) }
                        AdmMonthButton(back: false, label: "다음 달") { [weak self] in self?.move(1) }
                    }
                    CollabMonth(ym: ym, today: AdmTheme.todayISO(), chosen: day, events: events, look: .phone, day: { [weak self] in self?.pick($0) })
                }
            }
        case .calendar:
            guard let e = today[safe: indexPath.row] else {
                let cell = listCell(indexPath, text: "일정이 없어요", color: AdmTheme.inkMuted, subtitle: false)
                cell.selectionStyle = .none
                return cell
            }
            let span = e["endDate"].text.map { "\(CollabInfo.day(e["date"].str)) – \(CollabInfo.day($0))" }
            let cell = listCell(indexPath, text: e["title"].str, secondary: [span, e["time"].text, e["by"].text].compactMap { $0 }.joined(separator: " · "))
            cell.accessoryView = AdmTheme.chevron()
            return cell
        case .reports:
            let r = reports[indexPath.row], n = r["progress"].int
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
            let waits = r["status"].str == "requested"
            cell.configure(title: r["title"].str, sub: r["done"].text ?? r["message"].text, meta: [n.map { "\($0)%" }, CollabInfo.note(r)].compactMap { $0 }.joined(separator: " · "),
                           chips: waits ? [("기다리는 중", AdmTheme.tone("amber"))] : n == nil ? [("답 옴", AdmTheme.tone("green"))] : [], progress: n.map { Float($0) / 100 })
            cell.subLabel.numberOfLines = 2
            cell.accessoryView = AdmTheme.chevron()
            return cell
        case .handover:
            let room = tableView.bounds.width - tableView.safeAreaInsets.left - tableView.safeAreaInsets.right - AdmMetric.side * 2
            return bare("block", indexPath, 5) { CollabBlock(block: blocks[indexPath.row], room: room, look: .phone).textSelection(.enabled) }
        }
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: nil) { [weak self] _ in self?.tableView.reloadData() }   // 표 칸 폭을 새 폭에 맞춘다
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch part {
        case .calendar: if indexPath.section == 1, let e = today[safe: indexPath.row] { open(event: e) }
        case .reports: navigationController?.pushViewController(AdminCollabReportViewController(reports[indexPath.row]), animated: true)
        case .handover: break
        }
    }
}

private struct AdmMonthButton: View {
    let back: Bool, label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image("AdmChevron").renderingMode(.template).resizable().scaledToFit().frame(width: 18, height: 18).rotationEffect(.degrees(back ? 180 : 0)).foregroundStyle(Color(AdmTheme.ink)).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }
}

// MARK: - 보고 한 건

final class AdminCollabReportViewController: AdmTableController {
    private let r: AdmJSON
    private let parts: [(title: String, text: String)]

    init(_ r: AdmJSON) {
        self.r = r
        parts = CollabInfo.parts(r)
        super.init(title: r["partnerName"].str)
        navigationItem.largeTitleDisplayMode = .never
        refreshInterval = 0
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var liveTables: Set<String>? { [] }

    override func viewDidLoad() {
        super.viewDidLoad()
        refreshControl = nil
        tableView.register(AdmRowCell.self, forCellReuseIdentifier: AdmRowCell.id)
        navigationItem.rightBarButtonItem = AdmTheme.iconButton("AdmBin", label: "삭제", target: self, action: #selector(remove))
    }

    @objc private func remove() {
        admConfirmDelete("이 보고를 지울까요?") { [weak self] in
            guard let self else { return }
            self.admRun("지웠어요", { try await AdmAPI.call("DELETE", root + "reports/\(self.r.no)") }, then: { self.navigationController?.popViewController(animated: true) })
        }
    }

    override func numberOfSections(in tableView: UITableView) -> Int { parts.count + 1 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 1 }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { section == 0 ? nil : parts[section - 1].title }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 0 {
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
            let n = r["progress"].int
            cell.configure(title: r["title"].str, meta: [n.map { "\($0)%" }, CollabInfo.note(r)].compactMap { $0 }.joined(separator: " · "),
                           chips: r["status"].str == "requested" ? [("기다리는 중", AdmTheme.tone("amber"))] : [], progress: n.map { Float($0) / 100 })
            cell.selectionStyle = .none
            return cell
        }
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: "value", for: indexPath))
        cell.selectionStyle = .none
        let text = parts[indexPath.section - 1].text
        cell.contentConfiguration = UIHostingConfiguration {
            Text(text).font(Font(AdmType.body)).foregroundStyle(Color(AdmTheme.ink)).lineSpacing(5).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
        .margins(.vertical, 14).margins(.horizontal, AdmMetric.inset)
        return cell
    }
}

// MARK: - 적는 화면(계정 · 일정 · 요청 · 인수인계가 같이 쓴다)

class AdminCollabForm: AdmTableController, UITextFieldDelegate {
    enum Row {
        case text(String, key: String, hint: String = "")
        case fixed(String, String)
        case choice(String, key: String, [(key: String, label: String)])
        /// must = 꼭 있어야 하는 날
        case date(String, key: String, must: Bool = false)
        case time(String, key: String)
        case toggle(String, key: String)
        case area(key: String, tall: Bool = false)
        case check(String, icon: String?, on: () -> Bool, flip: () -> Void)
        case action(String, icon: String, danger: Bool, () -> Void)
    }

    var values: [String: Any]
    var sections: () -> [(title: String?, rows: [Row])] = { [] }
    private var shown: [(title: String?, rows: [Row])] = []
    private let done: String
    /// 보낼 것 — 끝나면 앞 화면으로
    var send: (AdminCollabForm) async throws -> Void = { _ in }
    var ready: (AdminCollabForm) -> Bool = { _ in true }
    private(set) var dirty = false
    private(set) var busy = false
    var closes = true

    init(_ title: String, done: String, values: [String: Any]) {
        self.values = values
        self.done = done
        super.init(title: title)
        navigationItem.largeTitleDisplayMode = .never
        refreshInterval = 0
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var liveTables: Set<String>? { [] }
    func str(_ k: String) -> String { values[k] as? String ?? "" }

    override func viewDidLoad() {
        super.viewDidLoad()
        refreshControl = nil
        tableView.register(AdmFieldCell.self, forCellReuseIdentifier: "field")
        tableView.register(AdmTextViewCell.self, forCellReuseIdentifier: "text")
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: done, style: .plain, target: self, action: #selector(save))
        navigationItem.rightBarButtonItem?.tintColor = AdmTheme.ink
        draw()
    }

    func draw() {
        shown = sections()
        tableView.reloadData()
        check()
    }

    func touched(redraw: Bool = false) {
        dirty = true
        if redraw { draw() } else { check() }
    }

    private func check() { navigationItem.rightBarButtonItem?.isEnabled = !busy && dirty && ready(self) }

    func work(_ job: @escaping () async throws -> Void) {
        guard !busy else { return }
        busy = true
        check()
        Task { @MainActor in
            do { try await job() } catch { admHandle(error) }
            busy = false
            check()
        }
    }

    @objc private func save() {
        view.endEditing(true)
        work { [weak self] in
            guard let self else { return }
            try await self.send(self)
            self.dirty = false
            if self.closes { self.navigationController?.popViewController(animated: true) }
        }
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool { textField.resignFirstResponder() }

    override func numberOfSections(in tableView: UITableView) -> Int { shown.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { shown[section].rows.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { shown[section].title }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        func field(_ name: String, _ kind: AdmFieldCell.Kind) -> AdmFieldCell {
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: "field", for: indexPath)) as! AdmFieldCell
            cell.setup(name, kind: kind)
            cell.selectionStyle = .none
            return cell
        }
        /// 안 정한 값은 단추로 두고, 누르면 오늘(10시)부터 고른다
        func moment(_ name: String, _ key: String, _ kind: AdmFieldCell.Kind, _ f: DateFormatter, start: String, must: Bool) -> UITableViewCell {
            guard let d = f.date(from: str(key)) else {
                let cell = field(name, .button)
                cell.choose("정하기")
                cell.valueButton.addAction(UIAction { [weak self] _ in self?.values[key] = start; self?.touched(redraw: true) }, for: .touchUpInside)
                return cell
            }
            let cell = field(name, kind)
            cell.picker.date = d
            cell.picker.addAction(UIAction { [weak self, weak cell] _ in
                guard let d = cell?.picker.date else { return }
                self?.values[key] = f.string(from: d)
                self?.touched()
            }, for: .valueChanged)
            if !must {
                let clear = UIButton(type: .system)
                clear.setImage(AdmTheme.icon("AdmX")?.admResized(maxSide: 14).withRenderingMode(.alwaysTemplate), for: .normal)
                clear.tintColor = AdmTheme.inkMuted
                clear.frame = CGRect(x: 0, y: 0, width: 36, height: 40)
                clear.accessibilityLabel = "\(name) 지우기"
                clear.addAction(UIAction { [weak self] _ in self?.values[key] = ""; self?.touched(redraw: true) }, for: .touchUpInside)
                cell.accessoryView = clear
            }
            return cell
        }
        switch shown[indexPath.section].rows[indexPath.row] {
        case let .text(name, key, hint):
            let cell = field(name, .text)
            cell.field.text = str(key)
            cell.field.placeholder = hint
            cell.field.delegate = self
            cell.field.autocapitalizationType = key == "loginId" ? .none : .sentences
            cell.field.autocorrectionType = key == "loginId" ? .no : .default
            cell.field.keyboardType = key == "loginId" ? .asciiCapable : .default
            cell.field.addAction(UIAction { [weak self, weak cell] _ in self?.values[key] = cell?.field.text ?? ""; self?.touched() }, for: .editingChanged)
            return cell
        case let .fixed(name, value):
            let cell = field(name, .fixed)
            cell.field.text = value
            return cell
        case let .choice(name, key, options):
            let cell = field(name, .button)
            cell.choose(options.first { $0.key == str(key) }?.label ?? "")
            cell.valueButton.menu = UIMenu(children: options.map { o in
                UIAction(title: o.label, state: o.key == str(key) ? .on : .off) { [weak self] _ in self?.values[key] = o.key; self?.touched(redraw: true) }
            })
            cell.valueButton.showsMenuAsPrimaryAction = true
            return cell
        case let .date(name, key, must): return moment(name, key, .date, AdmTheme.dayFormatter, start: str("date").isEmpty ? AdmTheme.todayISO() : str("date"), must: must)
        case let .time(name, key): return moment(name, key, .time, AdmTheme.timeFormatter, start: "10:00", must: false)
        case let .toggle(name, key):
            let cell = field(name, .toggle)
            cell.toggle.isOn = values[key] as? Bool ?? false
            cell.toggle.addAction(UIAction { [weak self, weak cell] _ in self?.values[key] = cell?.toggle.isOn ?? false; self?.touched() }, for: .valueChanged)
            return cell
        case let .area(key, tall):
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: "text", for: indexPath)) as! AdmTextViewCell
            cell.setup(text: str(key), placeholder: "")
            cell.textView.autocorrectionType = tall ? .no : .default
            cell.onChange = { [weak self] in self?.values[key] = $0; self?.touched() }
            return cell
        case let .check(name, icon, on, _):
            let cell = listCell(indexPath, text: name, icon: icon == nil ? nil : "AdmProject", subtitle: false)
            if let icon, var c = cell.contentConfiguration as? UIListContentConfiguration {
                if let image = AdmMark.image(icon, loaded: { [weak self] in if self?.tableView.isDragging == false { self?.tableView.reloadData() } }) { c.image = image }
                cell.contentConfiguration = c
            }
            let mark = UIImageView(image: AdmTheme.icon("AdmCheck"))
            mark.frame = CGRect(x: 0, y: 0, width: 36, height: 20)
            mark.contentMode = .scaleAspectFit
            mark.tintColor = on() ? AdmTheme.ink : .clear
            cell.accessoryView = mark
            cell.accessibilityTraits = on() ? [.button, .selected] : .button
            return cell
        case let .action(name, icon, danger, _): return actionCell(indexPath, name, icon: icon, color: danger ? AdmTheme.danger : AdmTheme.ink)
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch shown[indexPath.section].rows[indexPath.row] {
        case let .check(_, _, _, flip):
            UISelectionFeedbackGenerator().selectionChanged()
            flip()
            touched(redraw: true)
        case let .action(_, _, _, run): run()
        default: break
        }
    }

    // MARK: 일정 · 요청 · 인수인계

    static func event(_ e: AdmJSON?, folder: Int, day: String) -> AdminCollabForm {
        let f = AdminCollabForm(e == nil ? "새 일정" : "일정", done: e == nil ? "추가" : "저장", values: [
            "title": e?["title"].str ?? "", "date": e?["date"].str ?? day, "endDate": e?["endDate"].str ?? "", "time": e?["time"].str ?? "", "memo": e?["memo"].str ?? "",
        ])
        f.ready = { !$0.str("title").trimmingCharacters(in: .whitespaces).isEmpty }
        f.sections = { [weak f] in
            [(nil, [.text("제목", key: "title"), .date("시작", key: "date", must: true), .date("끝", key: "endDate"), .time("시간", key: "time")]), ("메모", [.area(key: "memo")])]
                + (e == nil ? [] : [(nil, [.action("삭제", icon: "AdmBin", danger: true) {
                    f?.admConfirmDelete("이 일정을 지울까요?") {
                        f?.admRun("지웠어요", { try await AdmAPI.call("DELETE", root + "calendar/\(e!.no)") }, then: { f?.navigationController?.popViewController(animated: true) })
                    }
                }])])
        }
        f.send = { f in
            let body = f.values.merging(["client": folder]) { a, _ in a }
            if let e { try await AdmAPI.call("PATCH", root + "calendar/\(e.no)", body: body) } else { try await AdmAPI.call("POST", root + "calendar", body: body) }
        }
        return f
    }

    static func ask(folder: Int, people: [AdmJSON]) -> AdminCollabForm {
        let f = AdminCollabForm("보고 요청", done: "요청", values: ["partnerId": "\(people.first?.no ?? 0)", "kind": "weekly", "weekStart": AdmTheme.todayISO(), "title": "", "dueDate": "", "message": ""])
        f.ready = { $0.str("kind") == "weekly" || !$0.str("title").trimmingCharacters(in: .whitespaces).isEmpty }
        f.sections = { [weak f] in
            [(nil, [.choice("받는 사람", key: "partnerId", people.map { ("\($0.no)", $0["name"].str) }), .choice("종류", key: "kind", [("weekly", "주간 진행 보고"), ("etc", "다른 요청")]),
                    f?.str("kind") == "etc" ? .text("제목", key: "title") : .date("보고할 주", key: "weekStart", must: true), .date("언제까지", key: "dueDate")]),
             ("전할 말", [.area(key: "message")])]
        }
        f.send = { f in
            var body = f.values.merging(["client": folder]) { a, _ in a }
            if f.str("kind") == "weekly" { body["title"] = "" }
            try await AdmAPI.call("POST", root + "reports", body: body)
            OLToast.show("요청했어요", kind: .success)
        }
        f.touched()   // 고른 값 그대로 바로 보낼 수 있다
        return f
    }

    static func handover(folder: Int, text: String) -> AdminCollabForm {
        let f = AdminCollabForm("인수인계", done: "저장", values: ["body": text])
        f.sections = { [(nil, [.area(key: "body", tall: true)])] }
        f.send = { try await AdmAPI.call("PUT", root + "handover", body: ["client": folder, "body": $0.str("body")]) }
        return f
    }
}

// MARK: - 전달용 계정(정훈만)

final class AdminPartnerViewController: AdminCollabForm {
    private var it: AdmJSON?
    private var ids: Set<Int>
    private var can: [String: Bool]

    init(_ it: AdmJSON?, folders: [AdmJSON]) {
        self.it = it
        ids = Set(it.map(CollabInfo.folders) ?? [])
        can = it?["can"].object.mapValues(\.bool) ?? CollabInfo.first
        super.init(it?["name"].str ?? "계정 만들기", done: it == nil ? "만들기" : "저장", values: ["name": it?["name"].str ?? "", "loginId": it?["loginId"].str ?? "", "active": it?["active"].bool ?? true])
        closes = false
        ready = { [weak self] f in self?.ids.isEmpty == false && !f.str("name").trimmingCharacters(in: .whitespaces).isEmpty && !f.str("loginId").isEmpty }
        sections = { [weak self] in
            guard let self else { return [] }
            var out: [(title: String?, rows: [Row])] = [
                (nil, [.text("이름", key: "name"), self.it == nil ? .text("아이디", key: "loginId", hint: "영문 · 숫자 4~20자") : .fixed("아이디", self.str("loginId"))]),
                ("볼 수 있는 폴더", folders.map { f in .check(f["name"].str, icon: f["icon"].str, on: { self.ids.contains(f.no) }, flip: { self.ids.formSymmetricDifference([f.no]) }) }),
                ("볼 수 있는 화면", CollabInfo.screens.filter { $0.key != "secrets" || self.can["accounts"] == true }.map { s in
                    .check(s.label, icon: nil, on: { self.can[s.key] == true }, flip: {
                        self.can[s.key] = self.can[s.key] != true
                        if s.key == "accounts" { self.can["secrets"] = false }
                    })
                }),
            ]
            if self.it != nil {
                out.append((nil, [.toggle("계정 켜기", key: "active"), .action("새 비밀번호", icon: "AdmLock", danger: false) { self.fresh() }]))
                out.append((nil, [.action("삭제", icon: "AdmBin", danger: true) { self.remove() }]))
            }
            return out
        }
        send = { [weak self] _ in try await self?.store() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private func store() async throws {
        let body = values.merging(["clientIds": Array(ids), "can": can]) { a, _ in a }
        if let it {
            self.it = try await AdmAPI.call("PATCH", root + "partners/\(it.no)", body: body)["partner"]
            title = str("name")
            OLToast.show("저장했어요", kind: .success)
            navigationController?.popViewController(animated: true)
        } else {
            let r = try await AdmAPI.call("POST", root + "partners", body: body)
            it = r["partner"]
            title = str("name")
            navigationItem.rightBarButtonItem?.title = "저장"
            draw()
            hand(r["password"].str)
        }
    }

    /// 비밀번호는 만든 직후 한 번만 볼 수 있다
    private func hand(_ password: String) {
        let text = CollabInfo.handed(id: str("loginId"), password: password)
        OLPopup.confirm("전달할 내용", message: text + "\n\n비밀번호는 지금만 보여요.", confirm: "복사", cancel: "닫기", from: self) {
            UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: text]], options: [.expirationDate: Date().addingTimeInterval(600)])
            OLToast.show("복사했어요", kind: .success)
        }
    }

    private func fresh() {
        guard let it else { return }
        OLPopup.confirm("새 비밀번호를 만들까요?", message: "지금 비밀번호와 로그인은 바로 끊겨요.", confirm: "만들기", from: self) { [weak self] in
            self?.work { self?.hand(try await AdmAPI.call("POST", root + "partners/\(it.no)/password")["password"].str) }
        }
    }

    private func remove() {
        guard let it else { return }
        admConfirmDelete("\(it["name"].str) 계정을 지울까요?") { [weak self] in
            self?.admRun("지웠어요", { try await AdmAPI.call("DELETE", root + "partners/\(it.no)") }, then: { self?.navigationController?.popViewController(animated: true) })
        }
    }
}
