import UIKit

// 팀 어드민 캘린더의 편집 화면들: 일정 편집 · 식단 · 타임라인 · 지난 완료.

// MARK: - 일정 편집(제목·날짜·시간·카테고리 = 네이티브 자동 저장 · 서식 본문 = 웹 편집기)

final class AdminEventViewController: AdmTableController, UITextFieldDelegate {
    private enum Row { case title, date, hasTime, time, category, body, editBody, meta, delete }

    let eventId: Int
    var onChange: (() -> Void)?
    private var event: AdmEvent?
    private var dirty = false
    private var saveTimer: Timer?
    private var saving = false
    private var sections: [[Row]] = []
    private var bodyText: NSAttributedString?
    private var renderedHTML: String?? = .none

    /// 새 일정: 제목을 받아 바로 만들고(웹 '일정 추가'와 같은 자동 제목) 편집 화면을 연다
    static func create(on date: String, from presenter: UIViewController, nav: UINavigationController?, onChange: @escaping () -> Void) {
        OLPopup.prompt("새 일정", message: AdmTheme.dayLabel(date), fields: [OLPopup.Field("제목 (비우면 자동으로 지어져요)")], confirm: "만들기", cancel: "취소", from: presenter, onCancel: nil) { values in
            let title = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            presenter.admRun(nil, {
                let result = try await AdmAPI.call("POST", "events", body: ["event_date": date, "title": title])
                guard let id = result["event"]["id"].int else { throw APIError.http(500, nil) }
                onChange()
                let editor = AdminEventViewController(eventId: id)
                editor.onChange = onChange
                nav?.pushViewController(editor, animated: true)
            })
        }
    }

    init(eventId: Int) {
        self.eventId = eventId
        super.init(title: "일정")
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(AdmFieldCell.self, forCellReuseIdentifier: "field")
        rebuildRows()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        view.endEditing(true)
        if dirty { save() }
    }

    override var pausesAutoRefresh: Bool { super.pausesAutoRefresh || dirty || saving }

    override func reload() async throws {
        let json = try await AdmAPI.call("GET", "events/\(eventId)")
        let fresh = AdmEvent(json["event"])
        if AdmScheduleMeta.categories.isEmpty { _ = try? await AdmScheduleMeta.load() }
        if dirty, var current = event {
            // 고치는 중이면 본문·수정 정보만 받는다
            current.bodyHTML = fresh.bodyHTML
            current.updatedAt = fresh.updatedAt
            current.updatedBy = fresh.updatedBy
            event = current
        } else {
            event = fresh
        }
        if event?.bodyHTML != renderedHTML {
            // HTML 읽기 변환은 무거워(웹킷) 본문이 바뀌었을 때만
            renderedHTML = event?.bodyHTML
            bodyText = AdmHTML.attributed(event?.bodyHTML)
        }
        rebuildRows()
        tableView.reloadData()
    }

    private func rebuildRows() {
        guard let event else {
            sections = []
            return
        }
        var first: [Row] = [.title, .date, .hasTime]
        if event.time != nil { first.append(.time) }
        first.append(.category)
        sections = [first, [.body, .editBody], [.meta], [.delete]]
    }

    private func changed() {
        dirty = true
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 0.9, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.save() }
        }
    }

    /// 웹 autosaveEventMeta 와 같은 저장(PATCH)
    private func save() {
        saveTimer?.invalidate()
        guard let event, dirty else { return }
        dirty = false
        saving = true
        var body: [String: Any] = ["title": event.title, "event_date": event.date, "event_time": event.time ?? ""]
        body["category_id"] = event.categoryId ?? 0
        Task { @MainActor in
            defer { saving = false }
            do {
                let result = try await AdmAPI.call("PATCH", "events/\(eventId)", body: body)
                if !dirty {
                    let fresh = AdmEvent(result["event"])
                    self.event?.updatedAt = fresh.updatedAt
                    self.event?.updatedBy = fresh.updatedBy
                    if let index = sections.firstIndex(of: [.meta]) { tableView.reloadSections(IndexSet(integer: index), with: .none) }
                }
                onChange?()
            } catch {
                dirty = true
                admHandle(error)
            }
        }
    }

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].count }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        sections[section].first == .body ? "본문" : nil
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if sections[section].first == .title { return "고치면 바로 저장되고 웹 캘린더에도 보여요." }
        if sections[section].first == .body { return "목록·굵게·그림 같은 서식이 깨지지 않도록 본문은 웹 편집기에서 고쳐요." }
        return nil
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let event else { return UITableViewCell() }
        let row = sections[indexPath.section][indexPath.row]
        let field = { () -> AdmFieldCell in
            self.themed(tableView.dequeueReusableCell(withIdentifier: "field", for: indexPath)) as! AdmFieldCell
        }
        switch row {
        case .title:
            let cell = field()
            cell.setup("제목", kind: .text)
            cell.field.text = event.title
            cell.field.placeholder = "제목 없는 일정"
            cell.field.delegate = self
            cell.field.addAction(UIAction { [weak self, weak cell] _ in
                self?.event?.title = cell?.field.text ?? ""
                self?.changed()
            }, for: .editingChanged)
            cell.selectionStyle = .none
            return cell
        case .date:
            let cell = field()
            cell.setup("날짜", kind: .date)
            cell.picker.date = AdmTheme.dayFormatter.date(from: event.date) ?? Date()
            cell.picker.addAction(UIAction { [weak self, weak cell] _ in
                guard let date = cell?.picker.date else { return }
                self?.event?.date = AdmTheme.dayFormatter.string(from: date)
                self?.changed()
            }, for: .valueChanged)
            cell.selectionStyle = .none
            return cell
        case .hasTime:
            let cell = field()
            cell.setup("시간 지정", kind: .toggle)
            cell.toggle.isOn = event.time != nil
            cell.toggle.addAction(UIAction { [weak self, weak cell] _ in
                guard let self, let on = cell?.toggle.isOn else { return }
                self.event?.time = on ? "09:00" : nil
                self.rebuildRows()
                self.tableView.reloadSections(IndexSet(integer: 0), with: .automatic)
                self.changed()
            }, for: .valueChanged)
            cell.selectionStyle = .none
            return cell
        case .time:
            let cell = field()
            cell.setup("시간", kind: .time)
            cell.picker.date = AdmTheme.timeFormatter.date(from: event.time ?? "09:00") ?? Date()
            cell.picker.addAction(UIAction { [weak self, weak cell] _ in
                guard let date = cell?.picker.date else { return }
                self?.event?.time = AdmTheme.timeFormatter.string(from: date)
                self?.changed()
            }, for: .valueChanged)
            cell.selectionStyle = .none
            return cell
        case .category:
            let cell = field()
            cell.setup("카테고리", kind: .button)
            let name = AdmScheduleMeta.categories.first { $0.id == event.categoryId }?.name ?? event.categoryName ?? "없음"
            cell.valueButton.setTitle(name, for: .normal)
            cell.valueButton.setTitleColor(event.categoryId == nil ? AdmTheme.inkMuted : AdmTheme.tone(event.color).text, for: .normal)
            cell.valueButton.addAction(UIAction { [weak self] _ in self?.chooseCategory() }, for: .touchUpInside)
            cell.selectionStyle = .none
            return cell
        case .body:
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath))
            var c = UIListContentConfiguration.cell()
            if let bodyText {
                c.attributedText = bodyText
            } else {
                c.text = "본문이 없어요"
                c.textProperties.color = AdmTheme.inkMuted
                c.textProperties.font = AdmType.body
            }
            c.textProperties.numberOfLines = 0
            cell.contentConfiguration = c
            cell.selectionStyle = .none
            return cell
        case .editBody:
            return actionCell(indexPath, "본문 편집 (웹 편집기)", icon: "AdmPencil")
        case .meta:
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath))
            var c = UIListContentConfiguration.valueCell()
            c.text = "마지막 수정"
            c.textProperties.color = AdmTheme.inkSoft
            c.secondaryText = [event.updatedBy, Self.prettyTime(event.updatedAt)].compactMap { $0 }.joined(separator: " · ")
            c.secondaryTextProperties.color = AdmTheme.inkMuted
            cell.contentConfiguration = c
            cell.selectionStyle = .none
            return cell
        case .delete:
            return actionCell(indexPath, "일정 삭제", icon: "AdmBin", color: AdmTheme.danger)
        }
    }

    private static func prettyTime(_ iso: String?) -> String? {
        guard let iso, iso.count >= 16 else { return nil }
        let date = String(iso.prefix(10))
        let time = String(iso.dropFirst(11).prefix(5))
        return "\(AdmTheme.dayLabel(date)) \(time)"
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch sections[indexPath.section][indexPath.row] {
        case .editBody:
            if dirty { save() }
            admOpenWeb("/admin/schedule/event/\(eventId)", title: "본문 편집")
        case .category:
            chooseCategory()
        case .delete:
            admConfirmDelete("일정을 지울까요?", message: event?.title) { [weak self] in
                guard let self else { return }
                self.dirty = false
                self.admRun("지웠어요", { try await AdmAPI.call("DELETE", "events/\(self.eventId)") }, then: {
                    self.onChange?()
                    self.navigationController?.popViewController(animated: true)
                })
            }
        default:
            break
        }
    }

    private func chooseCategory() {
        var items = AdmScheduleMeta.categories.map { c in
            OLPopup.MenuItem(c.name + (c.id == event?.categoryId ? " ✓" : "")) { [weak self] in
                self?.event?.categoryId = c.id
                self?.event?.categoryName = c.name
                self?.event?.color = c.color
                self?.tableView.reloadData()
                self?.changed()
            }
        }
        items.append(OLPopup.MenuItem("카테고리 없음") { [weak self] in
            self?.event?.categoryId = nil
            self?.event?.categoryName = nil
            self?.event?.color = "gray"
            self?.tableView.reloadData()
            self?.changed()
        })
        OLPopup.menu("카테고리", message: nil, items: items, cancel: "취소", from: self)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}

// MARK: - 식단(새로 만들기·고치기)

final class AdminMealViewController: AdmTableController, UITextFieldDelegate {
    private enum Row { case date, slot, title, kcal, memo, photo, delete }

    var onChange: (() -> Void)?
    private var meal: AdmMeal
    private var sections: [[Row]] = []
    private var photo: UIImage?
    private var uploading = false

    init(meal: AdmMeal) {
        self.meal = meal
        super.init(title: meal.id == 0 ? "식단 추가" : "식단")
        navigationItem.largeTitleDisplayMode = .never
        refreshInterval = 0
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        refreshControl = nil
        tableView.register(AdmFieldCell.self, forCellReuseIdentifier: "field")
        tableView.register(AdmTextViewCell.self, forCellReuseIdentifier: "text")
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "seg")
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "저장", style: .done, target: self, action: #selector(saveTapped))
        sections = [[.date, .slot, .title, .kcal], [.memo], [.photo]]
        if meal.id != 0 { sections.append([.delete]) }
        loadPhoto()
    }

    override func reload() async throws {}

    private func loadPhoto() {
        guard let url = AdmAPI.imageURL(meal.imageURL) else { return }
        Task { @MainActor in
            photo = await AdmImageCache.load(url)
            tableView.reloadData()
        }
    }

    @objc private func saveTapped() {
        view.endEditing(true)
        let title = meal.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            OLToast.show("메뉴 이름을 적어 주세요.", kind: .warning)
            return
        }
        guard !uploading else {
            OLToast.show("사진을 올리는 중이에요. 잠시만요.", kind: .info)
            return
        }
        let body: [String: Any] = [
            "meal_date": meal.date, "slot": meal.slot, "title": title,
            "memo": meal.memo ?? "", "image_url": meal.imageURL ?? "", "kcal": meal.kcal ?? 0,
        ]
        navigationItem.rightBarButtonItem?.isEnabled = false
        let isNew = meal.id == 0
        Task { @MainActor in
            defer { navigationItem.rightBarButtonItem?.isEnabled = true }
            do {
                if isNew {
                    try await AdmAPI.call("POST", "meals", body: body)
                } else {
                    try await AdmAPI.call("PATCH", "meals/\(meal.id)", body: body)
                }
                OLToast.show(isNew ? "식단을 올렸어요" : "저장했어요", kind: .success)
                onChange?()
                navigationController?.popViewController(animated: true)
            } catch {
                admHandle(error)
            }
        }
    }

    private func pickPhoto() {
        var items = [OLPopup.MenuItem("사진 고르기", symbol: "photo") { [weak self] in
            guard let self else { return }
            AdmPhotoPicker.pick(from: self) { image in self.upload(image) }
        }]
        if meal.imageURL != nil {
            items.append(OLPopup.MenuItem("사진 빼기", symbol: "trash", destructive: true) { [weak self] in
                self?.meal.imageURL = nil
                self?.photo = nil
                self?.tableView.reloadData()
            })
        }
        OLPopup.menu("사진", message: nil, items: items, cancel: "취소", from: self)
    }

    private func upload(_ image: UIImage) {
        uploading = true
        photo = image
        tableView.reloadData()
        Task { @MainActor in
            defer {
                uploading = false
                tableView.reloadData()
            }
            do {
                meal.imageURL = try await AdmAPI.upload(image, folder: "event")
            } catch {
                photo = nil
                admHandle(error)
            }
        }
    }

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].count }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch sections[section].first {
        case .memo: return "메모"
        case .photo: return "사진"
        default: return nil
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        sections[section].first == .date && meal.id == 0 ? "올리면 팀원들에게 '새 식단' 알림이 가요." : nil
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let field = { () -> AdmFieldCell in
            self.themed(tableView.dequeueReusableCell(withIdentifier: "field", for: indexPath)) as! AdmFieldCell
        }
        switch sections[indexPath.section][indexPath.row] {
        case .date:
            let cell = field()
            cell.setup("날짜", kind: .date)
            cell.picker.date = AdmTheme.dayFormatter.date(from: meal.date) ?? Date()
            cell.picker.addAction(UIAction { [weak self, weak cell] _ in
                guard let d = cell?.picker.date else { return }
                self?.meal.date = AdmTheme.dayFormatter.string(from: d)
            }, for: .valueChanged)
            cell.selectionStyle = .none
            return cell
        case .slot:
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: "seg", for: indexPath))
            cell.contentView.subviews.filter { $0 is UISegmentedControl }.forEach { $0.removeFromSuperview() }
            cell.contentConfiguration = nil
            let seg = UISegmentedControl(items: AdmMealSlot.order.map(AdmMealSlot.label))
            seg.selectedSegmentIndex = AdmMealSlot.order.firstIndex(of: meal.slot) ?? 1
            seg.selectedSegmentTintColor = AdmTheme.brandSoft
            seg.setTitleTextAttributes([.foregroundColor: AdmTheme.ink, .font: AdmType.chip], for: .normal)
            seg.addAction(UIAction { [weak self, weak seg] _ in
                guard let i = seg?.selectedSegmentIndex, i >= 0 else { return }
                self?.meal.slot = AdmMealSlot.order[i]
            }, for: .valueChanged)
            seg.translatesAutoresizingMaskIntoConstraints = false
            cell.contentView.addSubview(seg)
            NSLayoutConstraint.activate([
                seg.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 10),
                seg.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -10),
                seg.leadingAnchor.constraint(equalTo: cell.contentView.layoutMarginsGuide.leadingAnchor),
                seg.trailingAnchor.constraint(equalTo: cell.contentView.layoutMarginsGuide.trailingAnchor),
            ])
            cell.selectionStyle = .none
            return cell
        case .title:
            let cell = field()
            cell.setup("메뉴", kind: .text)
            cell.field.text = meal.title
            cell.field.placeholder = "예: 김치찌개"
            cell.field.delegate = self
            cell.field.addAction(UIAction { [weak self, weak cell] _ in self?.meal.title = cell?.field.text ?? "" }, for: .editingChanged)
            return cell
        case .kcal:
            let cell = field()
            cell.setup("칼로리(kcal)", kind: .text)
            cell.field.text = meal.kcal.map(String.init)
            cell.field.placeholder = "선택"
            cell.field.keyboardType = .numberPad
            cell.field.addAction(UIAction { [weak self, weak cell] _ in self?.meal.kcal = Int(cell?.field.text ?? "") }, for: .editingChanged)
            return cell
        case .memo:
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: "text", for: indexPath)) as! AdmTextViewCell
            cell.setup(text: meal.memo ?? "", placeholder: "맛·가게·같이 먹은 사람 등")
            cell.onChange = { [weak self] text in self?.meal.memo = text }
            cell.selectionStyle = .none
            return cell
        case .photo:
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath))
            var c = UIListContentConfiguration.cell()
            if let photo {
                c.image = photo
                c.imageProperties.maximumSize = CGSize(width: 96, height: 96)
                c.imageProperties.cornerRadius = 12
                c.text = uploading ? "올리는 중…" : "사진 바꾸기"
            } else {
                c.image = AdmTheme.icon("AdmPicture")
                c.imageProperties.tintColor = AdmTheme.inkSoft
                c.imageProperties.maximumSize = CGSize(width: AdmMetric.icon, height: AdmMetric.icon)
                c.text = "사진 추가"
            }
            c.textProperties.color = AdmTheme.brand
            c.textProperties.font = AdmType.headline
            cell.contentConfiguration = c
            return cell
        case .delete:
            return actionCell(indexPath, "식단 삭제", icon: "AdmBin", color: AdmTheme.danger)
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch sections[indexPath.section][indexPath.row] {
        case .photo: pickPhoto()
        case .delete:
            admConfirmDelete("식단을 지울까요?", message: meal.title) { [weak self] in
                guard let self else { return }
                self.admRun("지웠어요", { try await AdmAPI.call("DELETE", "meals/\(self.meal.id)") }, then: {
                    self.onChange?()
                    self.navigationController?.popViewController(animated: true)
                })
            }
        default: break
        }
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}

// MARK: - 지난 완료 타임라인

final class AdminTimelineArchiveViewController: AdmTableController {
    private var items: [AdmTimeline] = []

    init() {
        super.init(title: "지난 완료")
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(AdmRowCell.self, forCellReuseIdentifier: AdmRowCell.id)
    }

    override func reload() async throws {
        items = try await AdmAPI.call("GET", "timelines?archived=1")["timelines"].array.map(AdmTimeline.init)
        showEmpty(items.isEmpty ? "지난 완료 항목이 없어요." : nil)
        tableView.reloadData()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { items.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let t = items[indexPath.row]
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
        cell.configure(title: t.title, sub: t.assignee, meta: t.doneAt.map { "\(AdmTheme.dayLabel($0)) 완료" },
                       chips: t.statusLabel.map { [($0, AdmTheme.tone(t.statusColor))] } ?? [], dot: AdmTheme.tone(t.color).dot)
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let t = items[indexPath.row]
        OLPopup.menu(t.title, message: nil, items: [
            OLPopup.MenuItem("완료 취소", symbol: "arrow.uturn.backward") { [weak self] in
                self?.admRun("되돌렸어요", { try await AdmAPI.call("POST", "timelines/\(t.id)/toggle") }, then: { self?.refresh(silent: true) })
            },
            OLPopup.MenuItem("삭제", symbol: "trash", destructive: true) { [weak self] in
                self?.admConfirmDelete("타임라인을 지울까요?", message: t.title) {
                    self?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "timelines/\(t.id)") }, then: { self?.refresh(silent: true) })
                }
            },
        ], cancel: "닫기", from: self)
    }
}

// MARK: - 타임라인(웹 스케줄 옆 타임라인 패널)

final class AdminTimelinesViewController: AdmTableController {
    private var timelines: [AdmTimeline] = []

    init() {
        super.init(title: "타임라인")
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(AdmRowCell.self, forCellReuseIdentifier: AdmRowCell.id)
        navigationItem.rightBarButtonItem = AdmTheme.iconButton("AdmPlus", label: "타임라인 추가", target: self, action: #selector(addTapped))
    }

    override func reload() async throws {
        timelines = try await AdmScheduleMeta.load()
        tableView.reloadData()
    }

    @objc private func addTapped() { newTimeline() }

    private func done() { refresh(silent: true) }

    private func newTimeline() {
        OLPopup.prompt("타임라인 추가", message: "할 일을 적으면 내 담당으로 들어가요.", fields: [OLPopup.Field("할 일")], confirm: "추가", cancel: "취소", from: self, onCancel: nil) { [weak self] values in
            let title = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !title.isEmpty else { return }
            var body: [String: Any] = ["title": title]
            if let me = AdmScheduleMeta.me, AdmScheduleMeta.admins.contains(me) { body["assignee"] = me }
            self?.admRun("추가했어요", { try await AdmAPI.call("POST", "timelines", body: body) }, then: { self?.done() })
        }
    }

    private func patch(_ t: AdmTimeline, _ body: [String: Any]) {
        admRun(nil, { try await AdmAPI.call("PATCH", "timelines/\(t.id)", body: body) }, then: { [weak self] in self?.done() })
    }

    private func toggle(_ t: AdmTimeline) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        admRun(nil, { try await AdmAPI.call("POST", "timelines/\(t.id)/toggle") }, then: { [weak self] in self?.done() })
    }

    private func menu(_ t: AdmTimeline) {
        OLPopup.menu(t.title, message: [t.assignee, t.statusLabel].compactMap { $0 }.joined(separator: " · "), items: [
            OLPopup.MenuItem(t.statusIsDone ? "완료 취소" : "완료로 표시", symbol: "checkmark.circle") { [weak self] in self?.toggle(t) },
            OLPopup.MenuItem("상태 바꾸기", symbol: "tag") { [weak self] in self?.chooseStatus(t) },
            OLPopup.MenuItem("담당자 바꾸기", symbol: "person") { [weak self] in self?.chooseAssignee(t) },
            OLPopup.MenuItem("이름 바꾸기", symbol: "pencil") { [weak self] in self?.rename(t) },
            OLPopup.MenuItem("삭제", symbol: "trash", destructive: true) { [weak self] in
                self?.admConfirmDelete("타임라인을 지울까요?", message: t.title) {
                    self?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "timelines/\(t.id)") }, then: { self?.done() })
                }
            },
        ], cancel: "닫기", from: self)
    }

    private func chooseStatus(_ t: AdmTimeline) {
        var items = AdmScheduleMeta.statuses.map { s in
            OLPopup.MenuItem(s.label + (s.key == t.status ? " ✓" : "")) { [weak self] in self?.patch(t, ["status": s.key]) }
        }
        items.append(OLPopup.MenuItem("상태 없음") { [weak self] in self?.patch(t, ["status": NSNull()]) })
        OLPopup.menu("상태", message: t.title, items: items, cancel: "취소", from: self)
    }

    private func chooseAssignee(_ t: AdmTimeline) {
        var items = AdmScheduleMeta.admins.map { name in
            OLPopup.MenuItem(name + (name == t.assignee ? " ✓" : "")) { [weak self] in self?.patch(t, ["assignee": name]) }
        }
        items.append(OLPopup.MenuItem("담당자 없음") { [weak self] in self?.patch(t, ["assignee": NSNull()]) })
        OLPopup.menu("담당자", message: t.title, items: items, cancel: "취소", from: self)
    }

    private func rename(_ t: AdmTimeline) {
        OLPopup.prompt("이름 바꾸기", message: nil, fields: [OLPopup.Field("할 일", text: t.title)], confirm: "저장", cancel: "취소", from: self, onCancel: nil) { [weak self] values in
            let title = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !title.isEmpty, title != t.title else { return }
            self?.patch(t, ["title": title])
        }
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 2 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { section == 0 ? timelines.count + 1 : 1 }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        section == 0 ? "누르면 상태·담당자를 바꿔요 · 왼쪽으로 밀면 완료" : nil
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 1 {
            return listCell(indexPath, text: "지난 완료 보기", icon: "AdmArchive", color: AdmTheme.inkSoft, subtitle: false)
        }
        guard indexPath.row < timelines.count else { return actionCell(indexPath, "타임라인 추가") }
        let t = timelines[indexPath.row]
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
        cell.configure(title: t.title, sub: t.assignee ?? "담당자 없음", chips: t.statusLabel.map { [($0, AdmTheme.tone(t.statusColor))] } ?? [],
                       dot: AdmTheme.tone(t.color).dot, strike: t.statusIsDone)
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 1 {
            navigationController?.pushViewController(AdminTimelineArchiveViewController(), animated: true)
        } else if indexPath.row < timelines.count {
            menu(timelines[indexPath.row])
        } else {
            newTimeline()
        }
    }

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard indexPath.section == 0, indexPath.row < timelines.count else { return nil }
        let t = timelines[indexPath.row]
        let action = UIContextualAction(style: .normal, title: t.statusIsDone ? "취소" : "완료") { [weak self] _, _, finish in
            finish(true)
            self?.toggle(t)
        }
        action.backgroundColor = AdmTheme.tone("green").dot
        return UISwipeActionsConfiguration(actions: [action])
    }
}
