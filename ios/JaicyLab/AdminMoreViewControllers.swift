import UIKit

// 팀 어드민 마이페이지 메뉴 네이티브판: 대시보드(/admin) · 프로젝트(/admin/projects) · 계약서(/admin/contracts) · 설정(/admin/settings).
// 계약서 문서 편집·PDF 는 서식이 깨지지 않게 웹 화면을 그대로 연다.

enum AdmProject {
    static let statuses: [(key: String, label: String, tone: String)] = [
        ("planning", "기획", "purple"), ("in_progress", "진행중", "blue"), ("review", "검수", "amber"), ("done", "완료", "green"), ("paused", "보류", "gray"),
    ]

    /// 이름 밑에 적는 폴더 이름 — 이름이 같으면 두 번 적지 않는다
    static func folder(_ p: AdmJSON) -> String? { p["client_name"].text.flatMap { $0 == p["name"].str ? nil : $0 } }

    static func chip(_ status: String) -> (String, AdmTheme.Tone) {
        let s = statuses.first { $0.key == status } ?? statuses[0]
        return (s.label, AdmTheme.tone(s.tone))
    }

    /// 웹 대시보드 dueLabel 과 같은 글(오늘·내일·N일 지남·N일 남음)
    static func dueLabel(_ due: String?) -> (String, UIColor)? {
        guard let due, let d = AdmTheme.dayFormatter.date(from: due), let today = AdmTheme.dayFormatter.date(from: AdmTheme.todayISO()) else { return nil }
        let diff = Int((d.timeIntervalSince(today) / 86_400).rounded())
        if diff < 0 { return ("\(-diff)일 지남", AdmTheme.tone("red").text) }
        if diff == 0 { return ("오늘", AdmTheme.brand) }
        if diff == 1 { return ("내일", AdmTheme.inkSoft) }
        return ("\(diff)일 남음", AdmTheme.inkMuted)
    }
}

// MARK: - 대시보드

final class AdminDashboardViewController: AdmTableController {
    private var stats = AdmJSON(nil)
    private var projects: [AdmJSON] = []
    private var tasks: [AdmJSON] = []

    init() {
        super.init(title: "대시보드")
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(AdmRowCell.self, forCellReuseIdentifier: AdmRowCell.id)
        tableView.register(AdmStatsCell.self, forCellReuseIdentifier: AdmStatsCell.id)
    }

    override func reload() async throws {
        let json = try await AdmAPI.call("GET", "dashboard")
        stats = json["stats"]
        projects = json["projects"].array
        tasks = json["tasks"].array
        tableView.reloadData()
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 3 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return 1
        case 1: return max(projects.count, 1)
        default: return max(tasks.count, 1)
        }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        ["", "진행 중 프로젝트", "할 일"][section].isEmpty ? nil : ["", "진행 중 프로젝트", "할 일"][section]
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch indexPath.section {
        case 0:
            let cell = tableView.dequeueReusableCell(withIdentifier: AdmStatsCell.id, for: indexPath) as! AdmStatsCell
            AdmTable.prepare(cell)
            cell.backgroundConfiguration = UIBackgroundConfiguration.clear()
            cell.selectionStyle = .none
            cell.set([
                ("진행 중 프로젝트", stats["active_projects"].int ?? 0, AdmTheme.ink),
                ("클라이언트", stats["total_clients"].int ?? 0, AdmTheme.ink),
                ("남은 할 일", stats["open_tasks"].int ?? 0, AdmTheme.ink),
                ("마감 지난·오늘", stats["due_tasks"].int ?? 0, (stats["due_tasks"].int ?? 0) > 0 ? AdmTheme.tone("red").text : AdmTheme.ink),
            ])
            return cell
        case 1:
            guard !projects.isEmpty else { return emptyCell(indexPath, "진행 중인 프로젝트가 없어요") }
            let p = projects[indexPath.row]
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
            let progress = p["progress"].int ?? 0
            cell.configure(title: p["name"].str, sub: AdmProject.folder(p), meta: "진행률 \(progress)%", chips: [AdmProject.chip(p["status"].str)], progress: Float(progress) / 100)
            cell.showMark(p["name"].str, icon: p["icon"].text)
            cell.accessoryView = AdmTheme.chevron()
            return cell
        default:
            guard !tasks.isEmpty else { return emptyCell(indexPath, "남은 할 일이 없어요") }
            let t = tasks[indexPath.row]
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
            let due = AdmProject.dueLabel(t["due_date"].text)
            cell.configure(title: t["title"].str, sub: t["project_name"].text, meta: due?.0)
            cell.metaLabel.textColor = due?.1 ?? AdmTheme.inkMuted
            let check = UIButton(type: .system)
            check.setImage(AdmTheme.icon("AdmCircle"), for: .normal)
            check.tintColor = AdmTheme.inkMuted
            check.frame = CGRect(x: 0, y: 0, width: 36, height: 36)
            check.accessibilityLabel = "완료 처리"
            let id = t["id"].int ?? 0
            check.addAction(UIAction { [weak self] _ in
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                self?.admRun("완료했어요", { try await AdmAPI.call("POST", "tasks/\(id)/toggle") }, then: { self?.refresh(silent: true) })
            }, for: .touchUpInside)
            cell.accessoryView = check
            return cell
        }
    }

    private func emptyCell(_ indexPath: IndexPath, _ text: String) -> UITableViewCell {
        let cell = listCell(indexPath, text: text, color: AdmTheme.inkMuted, subtitle: false)
        cell.selectionStyle = .none
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 1, indexPath.row < projects.count, let id = projects[indexPath.row]["id"].int {
            navigationController?.pushViewController(AdminProjectDetailViewController(projectId: id), animated: true)
        } else if indexPath.section == 2, indexPath.row < tasks.count, let id = tasks[indexPath.row]["project_id"].int {
            navigationController?.pushViewController(AdminProjectDetailViewController(projectId: id), animated: true)
        }
    }
}

/// 숫자 4칸(2×2)
final class AdmStatsCell: UITableViewCell, AdmCardless {
    static let id = "AdmStatsCell"
    private let grid = UIStackView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        grid.axis = .vertical
        grid.spacing = AdmMetric.cardGap
        grid.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            grid.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4),
            grid.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: AdmMetric.side),
            grid.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -AdmMetric.side),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func set(_ items: [(String, Int, UIColor)]) {
        grid.arrangedSubviews.forEach { $0.removeFromSuperview() }
        stride(from: 0, to: items.count, by: 2).forEach { i in
            let row = UIStackView(arrangedSubviews: items[i..<min(i + 2, items.count)].map { tile($0) })
            row.axis = .horizontal
            row.spacing = AdmMetric.cardGap
            row.distribution = .fillEqually
            grid.addArrangedSubview(row)
        }
    }

    private func tile(_ item: (String, Int, UIColor)) -> UIView {
        let box = AdmCardView()
        let name = UILabel()
        name.text = item.0
        name.font = AdmType.caption
        name.textColor = AdmTheme.inkMuted
        let value = UILabel()
        value.text = "\(item.1)"
        value.font = AdmType.digits(AdmType.title)
        value.textColor = item.2
        let stack = UIStackView(arrangedSubviews: [name, value])
        stack.axis = .vertical
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: box.topAnchor, constant: 14),
            stack.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -14),
            stack.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -16),
        ])
        return box
    }
}

// MARK: - 프로젝트

final class AdminProjectsViewController: AdmTableController {
    private var projects: [AdmJSON] = []

    init() {
        super.init(title: "프로젝트")
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(AdmRowCell.self, forCellReuseIdentifier: AdmRowCell.id)
        navigationItem.rightBarButtonItem = AdmTheme.iconButton("AdmPlus", label: "프로젝트 추가", target: self, action: #selector(addProject))
    }

    override func reload() async throws {
        projects = try await AdmAPI.call("GET", "projects")["projects"].array
        showEmpty(projects.isEmpty ? "프로젝트가 없어요.\n오른쪽 위 + 로 추가해 보세요." : nil)
        tableView.reloadData()
    }

    @objc private func addProject() {
        OLPopup.prompt("프로젝트 추가", message: nil, fields: [OLPopup.Field("프로젝트 이름")], confirm: "추가", cancel: "취소", from: self, onCancel: nil) { [weak self] values in
            let name = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            self?.admRun("추가했어요", {
                let result = try await AdmAPI.call("POST", "projects", body: ["name": name])
                if let id = result["id"].int {
                    self?.navigationController?.pushViewController(AdminProjectDetailViewController(projectId: id), animated: true)
                }
            }, then: { self?.refresh(silent: true) })
        }
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { projects.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let p = projects[indexPath.row]
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
        let progress = p["progress"].int ?? 0
        let open = p["tasks"].array.filter { !$0["done"].bool }.count
        let meta = ["진행률 \(progress)%", open > 0 ? "할 일 \(open)개" : nil, p["due_date"].text.map { "마감 \($0)" }].compactMap { $0 }.joined(separator: " · ")
        cell.configure(title: p["name"].str, sub: AdmProject.folder(p), meta: meta, chips: [AdmProject.chip(p["status"].str)], progress: Float(progress) / 100)
        cell.showMark(p["name"].str, icon: p["icon"].text)
        cell.accessoryView = AdmTheme.chevron()
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard let id = projects[indexPath.row]["id"].int else { return }
        navigationController?.pushViewController(AdminProjectDetailViewController(projectId: id), animated: true)
    }
}

/// 프로젝트 상세: 정보(저장 단추) · 할 일 · 메모
final class AdminProjectDetailViewController: AdmTableController, UITextFieldDelegate {
    private enum Row { case mark, name, client, status, progress, start, due, description, task(Int), addTask, note(Int), addNote, delete }

    let projectId: Int
    private var form: [String: Any] = [:]
    private var icon: String?
    private var clients: [(id: Int, name: String)] = []
    private var tasks: [AdmJSON] = []
    private var notes: [AdmJSON] = []
    private var dirty = false
    private var sections: [(String?, [Row])] = []

    init(projectId: Int) {
        self.projectId = projectId
        super.init(title: "프로젝트")
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(AdmFieldCell.self, forCellReuseIdentifier: "field")
        tableView.register(AdmTextViewCell.self, forCellReuseIdentifier: "text")
        tableView.register(AdmMarkCell.self, forCellReuseIdentifier: "mark")
        tableView.register(AdmRowCell.self, forCellReuseIdentifier: AdmRowCell.id)
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "저장", style: .plain, target: self, action: #selector(save))
        navigationItem.rightBarButtonItem?.isEnabled = false
    }

    override var pausesAutoRefresh: Bool { super.pausesAutoRefresh || dirty }

    override func reload() async throws {
        let json = try await AdmAPI.call("GET", "projects")
        clients = json["clients"].array.map { ($0["id"].int ?? 0, $0["name"].str) }
        guard let p = json["projects"].array.first(where: { $0["id"].int == projectId }) else {
            OLToast.show("지워진 프로젝트예요", kind: .info)
            navigationController?.popViewController(animated: true)
            return
        }
        tasks = p["tasks"].array
        notes = p["notes"].array
        icon = p["icon"].text
        if !dirty {
            form = [
                "name": p["name"].str, "client_id": p["client_id"].int ?? 0, "status": p["status"].text ?? "planning",
                "progress": p["progress"].int ?? 0, "description": p["description"].str,
                "start_date": p["start_date"].str, "due_date": p["due_date"].str,
            ]
            title = p["name"].text ?? "프로젝트"
        }
        rebuild()
        tableView.reloadData()
    }

    private func rebuild() {
        sections = [
            (nil, [.mark]),
            (nil, [.name, .client, .status, .progress, .start, .due]),
            ("설명", [.description]),
            ("할 일", tasks.indices.map { .task($0) } + [.addTask]),
            ("메모", notes.indices.map { .note($0) } + [.addNote]),
            (nil, [.delete]),
        ]
    }

    private func edit(_ key: String, _ value: Any) {
        form[key] = value
        dirty = true
        navigationItem.rightBarButtonItem?.isEnabled = true
    }

    @objc private func save() {
        view.endEditing(true)
        let body = form
        admRun("저장했어요", { [weak self] in
            guard let self else { return }
            try await AdmAPI.call("PATCH", "projects/\(self.projectId)", body: body)
            self.dirty = false
            self.navigationItem.rightBarButtonItem?.isEnabled = false
        }, then: { [weak self] in self?.refresh(silent: true) })
    }

    private func str(_ key: String) -> String { form[key] as? String ?? "" }

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].1.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { sections[section].0 }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let field = { () -> AdmFieldCell in
            self.themed(tableView.dequeueReusableCell(withIdentifier: "field", for: indexPath)) as! AdmFieldCell
        }
        switch sections[indexPath.section].1[indexPath.row] {
        case .mark:
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: "mark", for: indexPath)) as! AdmMarkCell
            cell.configure(str("name"), icon: icon, menu: AdmMark.menu(has: icon != nil, from: self) { [weak self] v in
                guard let self else { return }
                self.admRun(nil, { try await AdmAPI.call("PATCH", "projects/\(self.projectId)", body: ["icon": v ?? ""]) }, then: { self.refresh(silent: true); AdmWork.changed() })
            })
            return cell
        case .name:
            let cell = field()
            cell.setup("이름", kind: .text)
            cell.field.text = str("name")
            cell.field.placeholder = "제목 없는 프로젝트"
            cell.field.delegate = self
            cell.field.addAction(UIAction { [weak self, weak cell] _ in self?.edit("name", cell?.field.text ?? "") }, for: .editingChanged)
            return cell
        case .client:
            let cell = field()
            cell.setup("클라이언트", kind: .button)
            let id = form["client_id"] as? Int ?? 0
            cell.choose(clients.first { $0.id == id }?.name ?? "없음")
            cell.valueButton.addAction(UIAction { [weak self] _ in self?.chooseClient() }, for: .touchUpInside)
            return cell
        case .status:
            let cell = field()
            cell.setup("상태", kind: .button)
            let chip = AdmProject.chip(str("status"))
            cell.choose(chip.0, ink: chip.1.text)
            cell.valueButton.addAction(UIAction { [weak self] _ in self?.chooseStatus() }, for: .touchUpInside)
            return cell
        case .progress:
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: "value", for: indexPath))
            cell.contentView.subviews.filter { $0.tag == 77 }.forEach { $0.removeFromSuperview() }
            cell.contentConfiguration = nil
            let name = UILabel()
            name.font = AdmType.sub
            name.textColor = AdmTheme.inkSoft
            let value = form["progress"] as? Int ?? 0
            name.text = "진행률 \(value)%"
            let slider = UISlider()
            slider.minimumValue = 0
            slider.maximumValue = 100
            slider.value = Float(value)
            slider.minimumTrackTintColor = AdmTheme.brand
            slider.addAction(UIAction { [weak self, weak slider, weak name] _ in
                guard let v = slider?.value else { return }
                let stepped = Int((v / 5).rounded()) * 5
                name?.text = "진행률 \(stepped)%"
                self?.edit("progress", stepped)
            }, for: .valueChanged)
            let stack = UIStackView(arrangedSubviews: [name, slider])
            stack.axis = .vertical
            stack.spacing = 6
            stack.tag = 77
            stack.translatesAutoresizingMaskIntoConstraints = false
            cell.contentView.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 10),
                stack.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -10),
                stack.leadingAnchor.constraint(equalTo: cell.contentView.layoutMarginsGuide.leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: cell.contentView.layoutMarginsGuide.trailingAnchor),
            ])
            cell.selectionStyle = .none
            return cell
        case .start, .due:
            var isStart = false
            if case .start = sections[indexPath.section].1[indexPath.row] { isStart = true }
            let key = isStart ? "start_date" : "due_date"
            let cell = field()
            let current = str(key)
            if current.isEmpty {
                cell.setup(isStart ? "시작일" : "마감일", kind: .button)
                cell.choose("정하기")
                cell.valueButton.addAction(UIAction { [weak self] _ in
                    self?.edit(key, AdmTheme.todayISO())
                    self?.tableView.reloadRows(at: [indexPath], with: .none)
                }, for: .touchUpInside)
            } else {
                cell.setup(isStart ? "시작일" : "마감일", kind: .date)
                cell.picker.date = AdmTheme.dayFormatter.date(from: current) ?? Date()
                cell.picker.addAction(UIAction { [weak self, weak cell] _ in
                    guard let d = cell?.picker.date else { return }
                    self?.edit(key, AdmTheme.dayFormatter.string(from: d))
                }, for: .valueChanged)
            }
            return cell
        case .description:
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: "text", for: indexPath)) as! AdmTextViewCell
            cell.setup(text: str("description"), placeholder: "프로젝트 설명")
            cell.onChange = { [weak self] text in self?.edit("description", text) }
            cell.selectionStyle = .none
            return cell
        case .task(let i):
            let t = tasks[i]
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
            let done = t["done"].bool
            let due = done ? nil : AdmProject.dueLabel(t["due_date"].text)
            cell.configure(title: t["title"].str, meta: due?.0, strike: done)
            cell.metaLabel.textColor = due?.1 ?? AdmTheme.inkMuted
            let icon = UIImageView(image: AdmTheme.icon(done ? "AdmCheckCircle" : "AdmCircle"))
            icon.tintColor = done ? AdmTheme.tone("green").dot : AdmTheme.inkMuted
            icon.frame = CGRect(x: 0, y: 0, width: 24, height: 24)
            cell.accessoryView = icon
            return cell
        case .addTask:
            return actionCell(indexPath, "할 일 추가")
        case .note(let i):
            let n = notes[i]
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
            cell.configure(title: n["body"].str, meta: n["created_at"].text)
            cell.titleLabel.numberOfLines = 0
            cell.titleLabel.font = AdmType.body
            cell.selectionStyle = .none
            return cell
        case .addNote:
            return actionCell(indexPath, "메모 추가")
        case .delete:
            return actionCell(indexPath, "프로젝트 삭제", icon: "AdmBin", color: AdmTheme.danger)
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch sections[indexPath.section].1[indexPath.row] {
        case .client: chooseClient()
        case .status: chooseStatus()
        case .task(let i):
            guard let id = tasks[i]["id"].int else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            admRun(nil, { try await AdmAPI.call("POST", "tasks/\(id)/toggle") }, then: { [weak self] in self?.refresh(silent: true) })
        case .addTask:
            OLPopup.prompt("할 일 추가", fields: [
                OLPopup.Field("할 일"),
                OLPopup.Field("마감일 (예: \(AdmTheme.todayISO()))", keyboard: .numbersAndPunctuation),
            ], confirm: "추가", cancel: "취소", from: self, onCancel: nil) { [weak self] values in
                guard let self else { return }
                let title = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard !title.isEmpty else { return }
                let due = values.count > 1 ? values[1].trimmingCharacters(in: .whitespaces) : ""
                self.admRun(nil, { try await AdmAPI.call("POST", "projects/\(self.projectId)/tasks", body: ["title": title, "due_date": due]) }, then: { self.refresh(silent: true) })
            }
        case .addNote:
            OLPopup.prompt("메모 추가", message: nil, fields: [OLPopup.Field("메모")], confirm: "추가", cancel: "취소", from: self, onCancel: nil) { [weak self] values in
                guard let self else { return }
                let text = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard !text.isEmpty else { return }
                self.admRun(nil, { try await AdmAPI.call("POST", "projects/\(self.projectId)/notes", body: ["body": text]) }, then: { self.refresh(silent: true) })
            }
        case .delete:
            admConfirmDelete("프로젝트를 지울까요?", message: "할 일·메모도 같이 지워지고 되돌릴 수 없어요.") { [weak self] in
                guard let self else { return }
                self.dirty = false
                self.admRun("지웠어요", { try await AdmAPI.call("DELETE", "projects/\(self.projectId)") }, then: { self.navigationController?.popViewController(animated: true) })
            }
        default: break
        }
    }

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let row = sections[indexPath.section].1[indexPath.row]
        var path: String?
        switch row {
        case .task(let i): path = tasks[i]["id"].int.map { "tasks/\($0)" }
        case .note(let i): path = notes[i]["id"].int.map { "notes/\($0)" }
        default: return nil
        }
        guard let path else { return nil }
        let delete = UIContextualAction(style: .destructive, title: "삭제") { [weak self] _, _, done in
            done(true)
            self?.admRun(nil, { try await AdmAPI.call("DELETE", path) }, then: { self?.refresh(silent: true) })
        }
        return UISwipeActionsConfiguration(actions: [delete])
    }

    private func chooseClient() {
        let current = form["client_id"] as? Int ?? 0
        var items = clients.map { c in
            OLPopup.MenuItem(c.name + (c.id == current ? " ✓" : "")) { [weak self] in
                self?.edit("client_id", c.id)
                self?.tableView.reloadData()
            }
        }
        items.append(OLPopup.MenuItem("없음") { [weak self] in
            self?.edit("client_id", 0)
            self?.tableView.reloadData()
        })
        OLPopup.menu("클라이언트", message: nil, items: items, cancel: "취소", from: self)
    }

    private func chooseStatus() {
        let current = str("status")
        let items = AdmProject.statuses.map { s in
            OLPopup.MenuItem(s.label + (s.key == current ? " ✓" : "")) { [weak self] in
                self?.edit("status", s.key)
                self?.tableView.reloadData()
            }
        }
        OLPopup.menu("상태", message: nil, items: items, cancel: "취소", from: self)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}

// MARK: - 설정(프로필 · 팀원 승인 · 일정 카테고리 · 타임라인 상태 · 계정 종류)

final class AdminSettingsViewController: AdmTableController {
    private enum Section { case profile, members, categories, statuses, accountCategories, access }
    private var sections: [Section] = [.profile, .members, .categories, .statuses, .accountCategories]
    private var profile = AdmJSON(nil)
    private var owner = false
    private var avatar: UIImage?
    private var categories: [AdmJSON] = []
    private var statuses: [AdmJSON] = []
    private var accountCategories: [AdmJSON] = []
    private var members: [AdmJSON] = []
    private var canApprove = false
    private var membersError: String?

    init() {
        super.init(title: "설정")
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(AdmRowCell.self, forCellReuseIdentifier: AdmRowCell.id)
    }

    override func reload() async throws {
        let json = try await AdmAPI.call("GET", "settings")
        profile = json["profile"]
        owner = json["owner"].bool
        categories = json["categories"].array
        statuses = json["statuses"].array
        accountCategories = json["accountCategories"].array
        // 팀원 승인(메인 API) — 없거나 실패하면 빈 칸으로
        do {
            let m = try await AdmAPI.call("GET", "/api/admin/members")
            canApprove = m["canApprove"].bool
            members = m["members"].array
            membersError = nil
        } catch let error as APIError where error.status == 401 {
            throw error
        } catch {
            members = []
            membersError = (error as? APIError)?.status == 404 ? "팀원 승인 기능을 준비 중이에요." : "팀원 목록을 불러오지 못했어요."
        }
        sections = [.profile, .members, .categories, .statuses, .accountCategories] + (owner ? [.access] : [])
        tableView.reloadData()
        if let url = AdmAPI.imageURL(profile["avatar_url"].text) {
            avatar = await AdmImageCache.load(url)
            tableView.reloadSections(IndexSet(integer: 0), with: .none)
        } else {
            avatar = nil
        }
    }

    private var pendingCount: Int { members.filter { $0["status"].str == "pending" }.count }

    // MARK: 표

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch sections[section] {
        case .profile: return 2
        case .members: return max(members.count, 1)
        case .categories: return categories.count + 1
        case .statuses: return statuses.count + 1
        case .accountCategories: return accountCategories.count + 1
        case .access: return 1
        }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch sections[section] {
        case .profile: return "내 프로필"
        case .members: return pendingCount > 0 ? "팀원 승인 · 대기 \(pendingCount)명" : "팀원 승인"
        case .categories: return "일정 카테고리"
        case .statuses: return "타임라인 상태"
        case .accountCategories: return "계정 종류"
        case .access: return "팀"
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch sections[indexPath.section] {
        case .profile:
            if indexPath.row == 0 {
                let cell = themed(tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath))
                var c = UIListContentConfiguration.subtitleCell()
                c.text = profile["name"].text ?? "팀원"
                c.textProperties.font = AdmType.title
                c.textProperties.color = AdmTheme.ink
                c.secondaryText = "사진을 누르면 바꿀 수 있어요"
                c.secondaryTextProperties.color = AdmTheme.inkMuted
                if let avatar {
                    c.image = avatar
                    c.imageProperties.maximumSize = CGSize(width: 52, height: 52)
                    c.imageProperties.reservedLayoutSize = CGSize(width: 52, height: 52)
                    c.imageProperties.cornerRadius = 26
                } else {
                    c.image = AdmTheme.icon("AdmUser")
                    c.imageProperties.tintColor = AdmTheme.brand
                    c.imageProperties.maximumSize = CGSize(width: 40, height: 40)
                    c.imageProperties.reservedLayoutSize = CGSize(width: 52, height: 52)
                }
                cell.contentConfiguration = c
                return cell
            }
            return listCell(indexPath, text: "직책", secondary: profile["position"].text ?? "정하기", icon: "AdmTag", color: AdmTheme.ink, subtitle: false)
        case .members:
            guard !members.isEmpty else {
                let cell = listCell(indexPath, text: membersError ?? "가입 신청한 팀원이 없어요", icon: "AdmUserCheck", color: AdmTheme.inkMuted, subtitle: false)
                cell.selectionStyle = .none
                return cell
            }
            let m = members[indexPath.row]
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
            let status = m["status"].str
            let chip: (String, AdmTheme.Tone) = status == "approved" ? ("승인됨", AdmTheme.tone("green")) : (status == "rejected" ? ("거절됨", AdmTheme.tone("red")) : ("대기", AdmTheme.tone("amber")))
            let provider = ["apple": "Apple", "kakao": "카카오"][m["provider"].str] ?? "아이디"
            let sub = [m["loginId"].text, provider].compactMap { $0 }.joined(separator: " · ")
            let meta = m["decidedBy"].text.map { "\($0) 처리" } ?? (m["createdAt"].text.map { "신청 \($0.prefix(10))" })
            cell.configure(title: m["name"].str, sub: sub, meta: meta, chips: [chip])
            return cell
        case .categories:
            guard indexPath.row < categories.count else { return actionCell(indexPath, "카테고리 추가") }
            let c = categories[indexPath.row]
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
            cell.configure(title: c["name"].str, meta: "일정 \(c["usage"].int ?? 0)개", dot: AdmTheme.tone(c["color"].text).dot)
            return cell
        case .statuses:
            guard indexPath.row < statuses.count else { return actionCell(indexPath, "상태 추가") }
            let s = statuses[indexPath.row]
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
            var chips = [(s["label"].str, AdmTheme.tone(s["color"].text))]
            if s["is_done"].bool { chips.append(("완료", AdmTheme.tone("green"))) }
            cell.configure(title: s["label"].str, meta: "타임라인 \(s["usage"].int ?? 0)개", chips: chips, dot: AdmTheme.tone(s["color"].text).dot)
            return cell
        case .accountCategories:
            guard indexPath.row < accountCategories.count else { return actionCell(indexPath, "계정 종류 추가") }
            let k = accountCategories[indexPath.row]
            return listCell(indexPath, text: k["label"].str, secondary: "계정 \(k["usage"].int ?? 0)개", icon: "AdmLock", color: AdmTheme.ink, subtitle: false)
        case .access:
            let cell = listCell(indexPath, text: "접속 기록", icon: "AdmClock", color: AdmTheme.ink, subtitle: false)
            cell.accessoryView = AdmTheme.chevron()
            return cell
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch sections[indexPath.section] {
        case .profile: indexPath.row == 0 ? changeAvatar() : changePosition()
        case .members: if indexPath.row < members.count { memberMenu(members[indexPath.row]) }
        case .categories: indexPath.row < categories.count ? categoryMenu(categories[indexPath.row]) : addCategory()
        case .statuses: indexPath.row < statuses.count ? statusMenu(statuses[indexPath.row]) : addStatus()
        case .accountCategories: indexPath.row < accountCategories.count ? accountCategoryMenu(accountCategories[indexPath.row]) : addAccountCategory()
        case .access: navigationController?.pushViewController(AdminAccessViewController(), animated: true)
        }
    }

    // MARK: 프로필

    private func changeAvatar() {
        var items = [OLPopup.MenuItem("사진 고르기", symbol: "photo") { [weak self] in
            guard let self else { return }
            AdmPhotoPicker.pick(from: self) { image in
                self.admRun("프로필 사진을 바꿨어요", {
                    let url = try await AdmAPI.upload(image, folder: "avatar")
                    try await AdmAPI.call("PATCH", "settings/profile", body: ["avatar_url": url])
                }, then: { self.refresh(silent: true) })
            }
        }]
        if profile["avatar_url"].text != nil {
            items.append(OLPopup.MenuItem("사진 지우기", symbol: "trash", destructive: true) { [weak self] in
                self?.admRun(nil, { try await AdmAPI.call("PATCH", "settings/profile", body: ["avatar_url": ""]) }, then: { self?.refresh(silent: true) })
            })
        }
        OLPopup.menu("프로필 사진", message: nil, items: items, cancel: "취소", from: self)
    }

    private func changePosition() {
        OLPopup.prompt("직책", fields: [OLPopup.Field("예: 디자이너", text: profile["position"].text)], confirm: "저장", cancel: "취소", from: self, onCancel: nil) { [weak self] values in
            let position = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            self?.admRun("저장했어요", { try await AdmAPI.call("PATCH", "settings/profile", body: ["position": position]) }, then: { self?.refresh(silent: true) })
        }
    }

    // MARK: 팀원 승인

    private func memberMenu(_ m: AdmJSON) {
        guard canApprove, let id = m["id"].int else {
            OLToast.show("승인은 대표 계정만 할 수 있어요", kind: .info)
            return
        }
        let name = m["name"].str
        let act = { [weak self] (action: String, done: String) in
            self?.admRun(done, { try await AdmAPI.call("POST", "/api/admin/members/\(id)", body: ["action": action]) }, then: { self?.refresh(silent: true) })
        }
        var items: [OLPopup.MenuItem] = []
        switch m["status"].str {
        case "pending":
            items.append(OLPopup.MenuItem("승인", symbol: "checkmark") { act("approve", "\(name)님을 승인했어요") })
            items.append(OLPopup.MenuItem("거절", symbol: "xmark", destructive: true) { act("reject", "거절했어요") })
        case "rejected":
            items.append(OLPopup.MenuItem("다시 승인", symbol: "checkmark") { act("approve", "\(name)님을 승인했어요") })
            items.append(OLPopup.MenuItem("목록에서 지우기", symbol: "trash", destructive: true) { act("remove", "지웠어요") })
        default:
            items.append(OLPopup.MenuItem("팀에서 내보내기", symbol: "person.badge.minus", destructive: true) { [weak self] in
                self?.admConfirmDelete("\(name)님을 내보낼까요?", message: "팀 어드민에 더는 들어올 수 없어요.", confirm: "내보내기") { act("remove", "내보냈어요") }
            })
        }
        OLPopup.menu(name, message: [m["loginId"].text, m["provider"].text].compactMap { $0 }.joined(separator: " · "), items: items, cancel: "닫기", from: self)
    }

    // MARK: 일정 카테고리 · 타임라인 상태 · 계정 종류

    private func chooseColor(_ title: String, then: @escaping (String) -> Void) {
        OLPopup.menu(title, items: AdmTheme.colorChoices.map { c in OLPopup.MenuItem(c.label) { then(c.key) } }, cancel: "취소", from: self)
    }

    private func send(_ method: String, _ path: String, _ body: [String: Any]? = nil, done: String? = nil) {
        admRun(done, { try await AdmAPI.call(method, path, body: body) }, then: { [weak self] in self?.refresh(silent: true) })
    }

    private func addCategory() {
        OLPopup.prompt("일정 카테고리 추가", message: nil, fields: [OLPopup.Field("이름")], confirm: "다음", cancel: "취소", from: self, onCancel: nil) { [weak self] values in
            let name = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else { return }
            self?.chooseColor(name) { color in self?.send("POST", "settings/categories", ["name": name, "color": color], done: "추가했어요") }
        }
    }

    private func categoryMenu(_ c: AdmJSON) {
        guard let id = c["id"].int else { return }
        let name = c["name"].str
        let color = c["color"].text ?? "blue"
        OLPopup.menu(name, message: "일정 \(c["usage"].int ?? 0)개", items: [
            OLPopup.MenuItem("이름 바꾸기", symbol: "pencil") { [weak self] in
                OLPopup.prompt("이름 바꾸기", message: nil, fields: [OLPopup.Field("이름", text: name)], confirm: "저장", cancel: "취소", from: self, onCancel: nil) { values in
                    let next = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    guard !next.isEmpty else { return }
                    self?.send("PATCH", "settings/categories/\(id)", ["name": next, "color": color])
                }
            },
            OLPopup.MenuItem("색 바꾸기", symbol: "paintpalette") { [weak self] in
                self?.chooseColor(name) { next in self?.send("PATCH", "settings/categories/\(id)", ["name": name, "color": next]) }
            },
            OLPopup.MenuItem("위로", symbol: "arrow.up") { [weak self] in self?.send("POST", "settings/categories/\(id)/move", ["dir": "up"]) },
            OLPopup.MenuItem("아래로", symbol: "arrow.down") { [weak self] in self?.send("POST", "settings/categories/\(id)/move", ["dir": "down"]) },
            OLPopup.MenuItem("삭제", symbol: "trash", destructive: true) { [weak self] in
                self?.admConfirmDelete("카테고리를 지울까요?", message: "이 카테고리의 일정은 카테고리 없음이 돼요.") {
                    self?.send("DELETE", "settings/categories/\(id)", done: "지웠어요")
                }
            },
        ], cancel: "닫기", from: self)
    }

    private func addStatus() {
        OLPopup.prompt("타임라인 상태 추가", message: nil, fields: [OLPopup.Field("이름 (예: 진행 중)")], confirm: "다음", cancel: "취소", from: self, onCancel: nil) { [weak self] values in
            let label = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !label.isEmpty else { return }
            self?.chooseColor(label) { color in self?.send("POST", "settings/statuses", ["label": label, "color": color, "is_done": false], done: "추가했어요") }
        }
    }

    private func statusMenu(_ s: AdmJSON) {
        guard let id = s["id"].int else { return }
        let label = s["label"].str
        let color = s["color"].text ?? "gray"
        let isDone = s["is_done"].bool
        OLPopup.menu(label, message: "타임라인 \(s["usage"].int ?? 0)개", items: [
            OLPopup.MenuItem("이름 바꾸기", symbol: "pencil") { [weak self] in
                OLPopup.prompt("이름 바꾸기", message: nil, fields: [OLPopup.Field("이름", text: label)], confirm: "저장", cancel: "취소", from: self, onCancel: nil) { values in
                    let next = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    guard !next.isEmpty else { return }
                    self?.send("PATCH", "settings/statuses/\(id)", ["label": next, "color": color, "is_done": isDone])
                }
            },
            OLPopup.MenuItem("색 바꾸기", symbol: "paintpalette") { [weak self] in
                self?.chooseColor(label) { next in self?.send("PATCH", "settings/statuses/\(id)", ["label": label, "color": next, "is_done": isDone]) }
            },
            OLPopup.MenuItem(isDone ? "완료 상태 끄기" : "완료 상태로 표시", symbol: "checkmark.circle") { [weak self] in
                self?.send("PATCH", "settings/statuses/\(id)", ["label": label, "color": color, "is_done": !isDone])
            },
            OLPopup.MenuItem("위로", symbol: "arrow.up") { [weak self] in self?.send("POST", "settings/statuses/\(id)/move", ["dir": "up"]) },
            OLPopup.MenuItem("아래로", symbol: "arrow.down") { [weak self] in self?.send("POST", "settings/statuses/\(id)/move", ["dir": "down"]) },
            OLPopup.MenuItem("삭제", symbol: "trash", destructive: true) { [weak self] in
                self?.admConfirmDelete("상태를 지울까요?", message: "이 상태의 타임라인은 상태 없음이 돼요.") {
                    self?.send("DELETE", "settings/statuses/\(id)", done: "지웠어요")
                }
            },
        ], cancel: "닫기", from: self)
    }

    private func addAccountCategory() {
        OLPopup.prompt("계정 종류 추가", message: nil, fields: [OLPopup.Field("이름 (예: 카카오 비즈)")], confirm: "추가", cancel: "취소", from: self, onCancel: nil) { [weak self] values in
            let label = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !label.isEmpty else { return }
            self?.send("POST", "settings/account-categories", ["label": label], done: "추가했어요")
        }
    }

    private func accountCategoryMenu(_ k: AdmJSON) {
        guard let id = k["id"].int else { return }
        let label = k["label"].str
        OLPopup.menu(label, message: "계정 \(k["usage"].int ?? 0)개", items: [
            OLPopup.MenuItem("이름 바꾸기", symbol: "pencil") { [weak self] in
                OLPopup.prompt("이름 바꾸기", message: "이 종류의 계정 이름도 같이 바뀌어요.", fields: [OLPopup.Field("이름", text: label)], confirm: "저장", cancel: "취소", from: self, onCancel: nil) { values in
                    let next = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    guard !next.isEmpty else { return }
                    self?.send("PATCH", "settings/account-categories/\(id)", ["label": next])
                }
            },
            OLPopup.MenuItem("위로", symbol: "arrow.up") { [weak self] in self?.send("POST", "settings/account-categories/\(id)/move", ["dir": "up"]) },
            OLPopup.MenuItem("아래로", symbol: "arrow.down") { [weak self] in self?.send("POST", "settings/account-categories/\(id)/move", ["dir": "down"]) },
            OLPopup.MenuItem("삭제", symbol: "trash", destructive: true) { [weak self] in
                self?.admConfirmDelete("계정 종류를 지울까요?", message: "이 종류의 계정은 ‘기타’로 옮겨져요.") {
                    self?.send("DELETE", "settings/account-categories/\(id)", done: "지웠어요")
                }
            },
        ], cancel: "닫기", from: self)
    }
}

// MARK: - 접속 기록(대표만 · GET settings/access)

final class AdminAccessViewController: AdmTableController {
    private var sections: [(title: String, rows: [(title: String, sub: String, meta: String?)])] = []

    init() {
        super.init(title: "접속 기록")
        navigationItem.largeTitleDisplayMode = .never
        refreshInterval = 60
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var liveTables: Set<String>? { [] }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(AdmRowCell.self, forCellReuseIdentifier: AdmRowCell.id)
    }

    override func reload() async throws {
        let json = try await AdmAPI.call("GET", "settings/access")
        let people = json["summary"].array.map { p in
            (title: p["name"].str, sub: "오늘 \(Self.length(p["today_sec"].int)) · 7일 \(Self.length(p["week_sec"].int)) · 30일 \(Self.length(p["month_sec"].int))", meta: Self.stamp(p["last_at"].text, "M월 d일 HH:mm").map { "마지막 \($0)" })
        }
        var days: [(String, [(title: String, sub: String, meta: String?)])] = []
        for d in json["days"].array {
            let day = AdmTheme.dayLabel(d["day"].str)
            let span = [Self.stamp(d["first_at"].text, "HH:mm"), Self.stamp(d["last_at"].text, "HH:mm")].compactMap { $0 }.joined(separator: " – ")
            let row = (title: d["name"].str, sub: "\(Self.length(d["seconds"].int)) · \(d["sessions"].int ?? 0)번", meta: Optional(span))
            if days.last?.0 == day { days[days.count - 1].1.append(row) } else { days.append((day, [row])) }
        }
        var pages: [(String, [(title: String, sub: String, meta: String?)])] = []
        for p in json["pages"].array {
            let who = "\(p["name"].str) · 7일 화면별"
            let row = (title: Self.screen(p["location"].str), sub: Self.length(p["seconds"].int), meta: String?.none)
            if pages.last?.0 == who {
                if pages[pages.count - 1].1.count < 8 { pages[pages.count - 1].1.append(row) }
            } else { pages.append((who, [row])) }
        }
        sections = (people.isEmpty ? [] : [("사람별", people)]) + pages.map { ($0.0, $0.1) } + days.map { ($0.0, $0.1) }
        showEmpty(sections.isEmpty ? "아직 접속 기록이 없어요" : nil, icon: "AdmClock")
        tableView.reloadData()
    }

    private static func length(_ sec: Int?) -> String {
        let s = max(0, sec ?? 0)
        if s < 60 { return s == 0 ? "0분" : "1분 미만" }
        let h = s / 3600, m = Int((Double(s % 3600) / 60).rounded())
        return h == 0 ? "\(m)분" : (m == 0 ? "\(h)시간" : "\(h)시간 \(m)분")
    }

    private static func stamp(_ iso: String?, _ format: String) -> String? {
        guard let iso else { return nil }
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = parser.date(from: iso) ?? ISO8601DateFormatter().date(from: iso) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.timeZone = TimeZone(identifier: "Asia/Seoul")
        f.dateFormat = format
        return f.string(from: date)
    }

    private static func screen(_ path: String) -> String {
        let names = [("/admin/schedule", "스케줄"), ("/admin/projects", "프로젝트"), ("/admin/clients", "계정"), ("/admin/quotes", "견적함"), ("/admin/contracts", "계약서"), ("/admin/phrases", "메모"), ("/admin/settings", "설정")]
        if path == "/admin" { return "대시보드" }
        return names.first { path == $0.0 || path.hasPrefix($0.0 + "/") }?.1 ?? path
    }

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].rows.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { sections[section].title }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let r = sections[indexPath.section].rows[indexPath.row]
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
        cell.configure(title: r.title, sub: r.sub, meta: r.meta)
        cell.selectionStyle = .none
        return cell
    }
}
