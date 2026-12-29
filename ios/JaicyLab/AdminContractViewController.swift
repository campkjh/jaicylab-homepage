import PDFKit
import UIKit

// 계약서 한 건(전부 네이티브) — 칸마다 바로 저장 · 투입 인력 · 특약 · A4 문서(PDF).
// 금액·비중 계산과 약관 문구는 서버가 내려준다(GET contracts/:id · contracts/:id/doc) — 웹 계약서와 같은 값.

private extension AdmJSON {
    var double: Double { (raw as? NSNumber)?.doubleValue ?? Double(str) ?? 0 }
    /// 67 → "67" · 33.5 → "33.5"
    var trimmed: String { String(format: "%g", double) }
    /// 'N/A'도 빈 칸으로 본다
    var filled: String? { text.flatMap { $0 == "N/A" ? nil : $0 } }
}

private func mmText(_ v: Double) -> String { String(format: "%g", (v * 100).rounded() / 100) + " MM" }

// MARK: - 계약서 한 건

final class AdminContractViewController: AdmAutosaveController {
    private enum Row {
        case tiles
        case status, folder, kind, type, date
        case client, gap(String, String, Input), moreGap(Int)
        case amount, vat, total, payment, stage(Int), addStage
        case term(String, String), moreTerm(Int)
        case rate, role(Int), addRole
        case tech(Int), addTech
        case special(Int), addSpecial
        case delete
    }

    private let contractId: Int
    private var c = AdmJSON(nil)
    private var sections: [(title: String?, footer: String?, rows: [Row])] = []
    private var showAllGap = false
    private var showAllTerm = false
    private var saving: Task<Void, Never>?
    private var inflight = 0

    init(contractId: Int) {
        self.contractId = contractId
        super.init(title: nil)
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.backButtonDisplayMode = .minimal
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var liveTables: Set<String>? { AdmWork.tables }

    override func viewDidLoad() {
        super.viewDidLoad()
        registerWorkCells()
    }

    override func reload() async throws {
        do {
            let json = try await AdmAPI.call("GET", "contracts/\(contractId)")
            if AdmWork.latest == nil { _ = try? await AdmWork.load() }
            guard inflight == 0 else { return }   // 저장 중이면 저장 답이 더 새것
            c = json["contract"]
            redraw()
        } catch let error as APIError where error.status == 404 {
            navigationController?.popViewController(animated: true)
        }
    }

    // MARK: 저장(순서대로 하나씩 · 화면엔 먼저 반영)

    private func save(_ body: [String: Any]) {
        var now = c.raw as? [String: Any] ?? [:]
        now.merge(body) { _, new in new }
        c = AdmJSON(now)
        inflight += 1
        let before = saving
        let id = contractId
        saving = Task { @MainActor [weak self] in
            await before?.value
            do {
                let json = try await AdmAPI.call("PATCH", "contracts/\(id)", body: body)
                guard let self else { return AdmWork.changed() }
                self.inflight -= 1
                if self.inflight == 0 {
                    self.c = json["contract"]
                    self.redraw()
                    AdmWork.changed()
                }
            } catch {
                guard let self else { return OLToast.show("계약서를 저장하지 못했어요", kind: .error) }
                self.inflight -= 1
                self.admHandle(error)
                self.refresh(silent: true)
            }
        }
    }

    private func list(_ key: String) -> [[String: Any]] { c[key].array.compactMap { $0.raw as? [String: Any] } }

    /// 목록 한 줄 바꾸기·더하기(i = 끝)·빼기(row = nil)
    private func saveRow(_ key: String, _ i: Int, _ row: [String: Any]?) {
        var rows = list(key)
        if let row {
            if rows.indices.contains(i) { rows[i] = row } else { rows.append(row) }
        } else if rows.indices.contains(i) {
            rows.remove(at: i)
        }
        save([key: rows])
        redraw()
    }

    // MARK: 칸 구성

    override func rebuildRows() {
        guard c.exists else { return }
        title = c["gap_company"].text ?? c["title"].text ?? "계약서"

        let gaps: [(String, String, Input)] = [("gap_ceo", "대표자", .text), ("gap_phone", "전화", .phone), ("gap_biz_no", "사업자번호", .plain), ("gap_address", "주소", .text)]
        let shownGaps = gaps.filter { showAllGap || c[$0.0].filled != nil }
        var gapRows: [Row] = [.client, .gap("gap_company", "상호", .text)] + shownGaps.map { .gap($0.0, $0.1, $0.2) }
        if shownGaps.count < gaps.count { gapRows.append(.moreGap(gaps.count - shownGaps.count)) }

        var money: [Row] = [.amount, .vat, .total, .payment]
        var moneyNote: String?
        if c["payment_type"].str == "installment" {
            let stages = c["payment_schedule"].array
            money += stages.indices.map { .stage($0) } + [.addStage]
            moneyNote = sumNote(stages.map { $0["percent"].double })
        }

        let extras: [(String, String)] = [("deposit", "계약 보증금"), ("deposit_type", "보증금 구분"), ("payment_terms", "대금지급"), ("penalty_rate", "지체상금율")]
        let shownExtras = extras.filter { showAllTerm || c[$0.0].filled != nil }
        var terms: [Row] = [.term("title", "계약명"), .term("period", "계약기간"), .term("warranty", "사후오류보증"), .term("account", "입금계좌")] + shownExtras.map { .term($0.0, $0.1) }
        if shownExtras.count < extras.count { terms.append(.moreTerm(extras.count - shownExtras.count)) }

        let roles = c["roles"].array
        sections = [
            (nil, nil, [.tiles]),
            (nil, nil, [.status, .folder, .kind, .type, .date]),
            ("고객", nil, gapRows),
            ("금액", moneyNote, money),
            ("계약 조건", nil, terms),
            (roles.isEmpty ? "투입 인력" : "투입 인력 · \(mmText(c["total_mm"].double))", roles.isEmpty ? nil : sumNote(roles.map { $0["weight"].double }), [.rate] + roles.indices.map { .role($0) } + [.addRole]),
            ("기술스택", nil, c["tech_stack"].array.indices.map { .tech($0) } + [.addTech]),
            ("특약", nil, c["special_terms"].array.indices.map { .special($0) } + [.addSpecial]),
            (nil, nil, [.delete]),
        ]
    }

    /// 합이 100% 가 아니면 알린다
    private func sumNote(_ parts: [Double]) -> String? {
        let sum = parts.reduce(0, +)
        return abs(sum - 100) < 0.01 ? nil : "합계 \(String(format: "%g", sum))% · 100%가 되게 맞춰 주세요"
    }

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].rows.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { sections[section].title }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? { sections[section].footer }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch sections[indexPath.section].rows[indexPath.row] {
        case .tiles:
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: "tiles", for: indexPath)) as! AdmTilesCell
            var tiles: [(title: String, icon: String, action: () -> Void)] = [
                ("계약서 보기", "doc.text", { [weak self] in self?.openDocument(share: false) }),
                ("PDF 보내기", "square.and.arrow.up", { [weak self] in self?.openDocument(share: true) }),
            ]
            if let phone = c["gap_phone"].text {
                tiles.append(("전화", "phone", {
                    let digits = phone.filter { $0.isNumber || $0 == "+" }
                    if let url = URL(string: "tel:\(digits)") { UIApplication.shared.open(url) }
                }))
            }
            cell.configure(tiles)
            return cell
        case .status:
            return choiceCell(indexPath, "상태", options: [("draft", "작성 중", nil), ("signed", "체결", nil)], current: c["status"].str) { [weak self] in self?.pick("status", $0) }
        case .folder:
            let folders = (AdmWork.latest?.folders ?? []).map { ("\($0.id)", $0.name, Optional(AdmFolderKind.swatch(AdmTheme.tone($0.color).dot))) }
            return choiceCell(indexPath, "폴더", options: [("0", "폴더 없음", nil)] + folders, current: "\(c["folder_id"].int ?? 0)") { [weak self] in self?.save(["folder_id": Int($0) ?? 0]) }
        case .kind:
            return choiceCell(indexPath, "분야", options: [("homepage", "홈페이지 개발", nil), ("app", "앱 개발", nil)], current: c["kind"].str) { [weak self] in self?.pick("kind", $0) }
        case .type:
            return choiceCell(indexPath, "종류", options: [("new", "신규개발", nil), ("addon", "추가개발", nil), ("maintenance", "유지보수", nil), ("small", "소규모개발", nil)], current: c["contract_type"].str) { [weak self] in self?.pick("contract_type", $0) }
        case .date:
            let cell = buttonCell(indexPath, "계약일", c["contract_date"].text.map(AdmTheme.dayLabel) ?? "고르기")
            cell.valueButton.addAction(UIAction { [weak self] _ in self?.pickDate() }, for: .touchUpInside)
            return cell

        case .client:
            let clients = (AdmWork.latest?.accountFolders ?? []).map { ("\($0.id)", $0.name, Optional(AdmFolderKind.swatch(AdmTheme.tone($0.color).dot))) }
            return choiceCell(indexPath, "고객 불러오기", options: (c["client_id"].int == nil ? [] : [("0", "연결 끊기", nil)]) + clients, current: "\(c["client_id"].int ?? 0)") { [weak self] in self?.save(["client_id": Int($0) ?? 0]) }
        case .gap(let key, let name, let input):
            return textCell(indexPath, name, value: c[key].str, placeholder: "없음", input: input) { [weak self] in self?.save([key: $0]) }
        case .moreGap(let n), .moreTerm(let n):
            return actionCell(indexPath, "빈 칸 \(n)개 더 적기")

        case .amount:
            return textCell(indexPath, "공급가", value: "\(c["dev_amount"].int ?? 0)", placeholder: "0", input: .amount) { [weak self] in self?.save(["dev_amount": Int($0) ?? 0]) }
        case .vat: return fixedCell(indexPath, "부가세", AdmTheme.won(c["vat"].int))
        case .total: return fixedCell(indexPath, "합계", AdmTheme.won(c["total"].int), strong: true)
        case .payment:
            return choiceCell(indexPath, "대금 방식", options: [("lump", "일시금", nil), ("installment", "나눠 받기", nil)], current: c["payment_type"].str) { [weak self] in self?.pick("payment_type", $0) }
        case .stage(let i):
            let s = c["payment_schedule"].array[safe: i] ?? AdmJSON(nil)
            let won = c["schedule_amounts"].array[safe: i].map { AdmTheme.won($0.int) }
            return listCell(indexPath, text: s["label"].text ?? "단계 \(i + 1)", secondary: ["\(s["percent"].trimmed)%", won].compactMap { $0 }.joined(separator: " · "), subtitle: false)
        case .addStage: return actionCell(indexPath, "단계 추가")

        case .term(let key, let name):
            return textCell(indexPath, name, value: c[key].filled ?? "", placeholder: "없음") { [weak self] in self?.save([key: $0]) }

        case .rate:
            return textCell(indexPath, "맨먼스 단가", value: "\(c["manmonth_rate"].int ?? 0)", placeholder: "0", input: .amount) { [weak self] in self?.save(["manmonth_rate": Int($0) ?? 0]) }
        case .role(let i):
            let r = c["roles"].array[safe: i] ?? AdmJSON(nil)
            let cost = c["role_costs"].array[safe: i]
            let sub = [r["grade"].text, "\(r["headcount"].trimmed)명", "비중 \(r["weight"].trimmed)%"].compactMap { $0 }.joined(separator: " · ")
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
            cell.configure(title: r["role"].text ?? "역할 \(i + 1)", sub: sub, meta: cost.map { "\(mmText($0["mm"].double)) · \(AdmTheme.won($0["cost"].int))" })
            cell.accessoryView = AdmTheme.chevron()
            return cell
        case .addRole: return actionCell(indexPath, "인력 추가")

        case .tech(let i): return listCell(indexPath, text: c["tech_stack"].array[safe: i]?.str ?? "", subtitle: false)
        case .addTech: return actionCell(indexPath, "기술 추가")

        case .special(let i):
            let t = c["special_terms"].array[safe: i] ?? AdmJSON(nil)
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
            cell.configure(title: t["title"].text ?? "특약 \(i + 1)", sub: t["body"].text)
            cell.accessoryView = AdmTheme.chevron()
            return cell
        case .addSpecial: return actionCell(indexPath, "특약 추가")
        case .delete: return actionCell(indexPath, "계약서 삭제", icon: "AdmBin", color: AdmTheme.danger)
        }
    }

    private func buttonCell(_ indexPath: IndexPath, _ name: String, _ value: String) -> AdmFieldCell {
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: "field", for: indexPath)) as! AdmFieldCell
        cell.setup(name, kind: .button)
        cell.selectionStyle = .none
        cell.valueButton.setTitle(value, for: .normal)
        return cell
    }

    /// 계산된 값(고칠 수 없음)
    private func fixedCell(_ indexPath: IndexPath, _ name: String, _ value: String, strong: Bool = false) -> UITableViewCell {
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: "field", for: indexPath)) as! AdmFieldCell
        cell.setup(name, kind: .text)
        cell.selectionStyle = .none
        cell.field.isEnabled = false
        cell.field.text = value
        if strong { cell.field.font = AdmType.headline }
        return cell
    }

    private func pick(_ key: String, _ value: String) { save([key: value]) }

    private func pickDate() {
        view.endEditing(true)
        let now = c["contract_date"].text.flatMap { AdmTheme.dayFormatter.date(from: $0) } ?? Date()
        present(AdmPickerSheet(mode: .date, date: now, allowClear: true, clearTitle: "날짜 없음") { [weak self] date in
            self?.save(["contract_date": date.map { AdmTheme.dayFormatter.string(from: $0) } ?? ""])
        }, animated: true)
    }

    private func openDocument(share: Bool) {
        view.endEditing(true)
        let pending = saving
        let name = c["gap_company"].text ?? "계약서"
        Task { @MainActor [weak self] in
            await pending?.value   // 방금 고친 값까지 담기게
            guard let self else { return }
            self.navigationController?.pushViewController(AdminContractDocViewController(contractId: self.contractId, name: name, share: share), animated: true)
        }
    }

    // MARK: 누르기 · 밀기

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let row = sections[indexPath.section].rows[indexPath.row]
        switch row {
        case .moreGap, .moreTerm, .stage, .addStage, .role, .addRole, .tech, .addTech, .special, .addSpecial, .delete: view.endEditing(true)
        default: return
        }
        switch row {
        case .moreGap:
            showAllGap = true
            redraw()
        case .moreTerm:
            showAllTerm = true
            redraw()
        case .stage(let i): editStage(i)
        case .addStage: editStage(nil)
        case .role(let i): openRole(i)
        case .addRole:
            let i = list("roles").count
            saveRow("roles", i, ["role": "", "grade": "고급", "headcount": 1, "participation": 100, "weight": 0])
            openRole(i)
        case .tech(let i): editTech(i)
        case .addTech: editTech(nil)
        case .special(let i): openSpecial(i)
        case .addSpecial: openSpecial(list("special_terms").count)
        case .delete:
            AdmWorkActions.deleteContract(contractId, name: title ?? "계약서", from: self) { [weak self] in self?.navigationController?.popViewController(animated: true) }
        default: break
        }
    }

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let target: (String, Int)
        switch sections[indexPath.section].rows[indexPath.row] {
        case .stage(let i): target = ("payment_schedule", i)
        case .role(let i): target = ("roles", i)
        case .special(let i): target = ("special_terms", i)
        case .tech(let i): target = ("tech_stack", i)
        default: return nil
        }
        return UISwipeActionsConfiguration(actions: [UIContextualAction(style: .destructive, title: "삭제") { [weak self] _, _, done in
            done(false)
            guard let self else { return }
            self.view.endEditing(true)
            if target.0 == "tech_stack" {
                var all = self.c["tech_stack"].array.map(\.str)
                if all.indices.contains(target.1) { all.remove(at: target.1) }
                self.save(["tech_stack": all])
                self.redraw()
            } else {
                self.saveRow(target.0, target.1, nil)
            }
        }])
    }

    private func editStage(_ i: Int?) {
        let s = i.flatMap { c["payment_schedule"].array[safe: $0] }
        OLPopup.prompt(i == nil ? "단계 추가" : "대금 단계", message: nil, fields: [
            OLPopup.Field("이름 (예: 중도금)", text: s?["label"].str),
            OLPopup.Field("비율 %", text: s.map { $0["percent"].trimmed }, keyboard: .decimalPad),
        ], confirm: "저장", cancel: "취소", from: self, onCancel: nil) { [weak self] values in
            guard let self, values.count == 2 else { return }
            self.saveRow("payment_schedule", i ?? self.list("payment_schedule").count, ["label": values[0].trimmingCharacters(in: .whitespaces), "percent": Double(values[1]) ?? 0])
        }
    }

    private func editTech(_ i: Int?) {
        let all = c["tech_stack"].array.map(\.str)
        OLPopup.prompt(i == nil ? "기술 추가" : "기술 이름", message: nil, fields: [OLPopup.Field("예: Next.js", text: i.flatMap { all[safe: $0] })], confirm: "저장", cancel: "취소", from: self, onCancel: nil) { [weak self] values in
            let name = values.first?.trimmingCharacters(in: .whitespaces) ?? ""
            var next = all
            if let i, next.indices.contains(i) { next[i] = name } else { next.append(name) }
            self?.save(["tech_stack": next.filter { !$0.isEmpty }])
            self?.redraw()
        }
    }

    private func openRole(_ i: Int) {
        let next = AdminContractPartViewController(kind: .role, values: list("roles")[safe: i] ?? [:]) { [weak self] row in self?.saveRow("roles", i, row) }
        navigationController?.pushViewController(next, animated: true)
    }

    private func openSpecial(_ i: Int) {
        let next = AdminContractPartViewController(kind: .special, values: list("special_terms")[safe: i] ?? ["title": "", "body": ""]) { [weak self] row in self?.saveRow("special_terms", i, row) }
        navigationController?.pushViewController(next, animated: true)
    }
}

// MARK: - 투입 인력 한 명 · 특약 한 건

private final class AdminContractPartViewController: AdmAutosaveController {
    enum Kind { case role, special }
    private let kind: Kind
    private var values: [String: Any]
    private let onSave: ([String: Any]) -> Void

    init(kind: Kind, values: [String: Any], onSave: @escaping ([String: Any]) -> Void) {
        self.kind = kind
        self.values = values
        self.onSave = onSave
        super.init(title: kind == .role ? "투입 인력" : "특약")
        navigationItem.largeTitleDisplayMode = .never
        refreshInterval = 0
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var liveTables: Set<String>? { [] }

    override func viewDidLoad() {
        super.viewDidLoad()
        registerWorkCells()
        refreshControl = nil
        tableView.reloadData()
    }

    override func reload() async throws {}

    private func set(_ key: String, _ value: Any) {
        values[key] = value
        onSave(values)
    }

    private var fields: [(key: String, name: String, number: Bool)] {
        kind == .role
            ? [("role", "역할", false), ("grade", "등급", false), ("headcount", "인원", true), ("participation", "참여율 %", true), ("weight", "비중 %", true)]
            : [("title", "제목", false)]
    }

    override func numberOfSections(in tableView: UITableView) -> Int { kind == .role ? 1 : 2 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { section == 0 ? fields.count : 1 }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 1 {
            return memoCell(indexPath, value: values["body"] as? String ?? "", placeholder: "내용") { [weak self] in self?.set("body", $0) }
        }
        let f = fields[indexPath.row]
        let now = AdmJSON(values[f.key])
        return textCell(indexPath, f.name, value: f.number ? now.trimmed : now.str, placeholder: f.number ? "0" : "없음", input: f.number ? .number : .text) { [weak self] text in
            self?.set(f.key, f.number ? (Double(text) ?? 0) : text)
        }
    }
}

// MARK: - 계약서 문서(PDF) 보기 · 보내기

final class AdminContractDocViewController: UIViewController {
    private let contractId: Int
    private let name: String
    private var shareWhenReady: Bool
    private let pdfView = PDFView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var file: URL?

    init(contractId: Int, name: String, share: Bool = false) {
        self.contractId = contractId
        self.name = name
        shareWhenReady = share
        super.init(nibName: nil, bundle: nil)
        title = "계약서"
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    deinit { if let file { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) } }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AdmTheme.canvas
        pdfView.backgroundColor = .clear
        pdfView.displayMode = .singlePageContinuous
        pdfView.pageShadowsEnabled = false
        pdfView.pageBreakMargins = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
        pdfView.autoScales = true
        spinner.startAnimating()
        for v in [pdfView, spinner] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            pdfView.topAnchor.constraint(equalTo: safe.topAnchor),
            pdfView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            pdfView.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            pdfView.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            spinner.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: safe.centerYAnchor),
        ])
        let share = UIBarButtonItem(image: UIImage(systemName: "square.and.arrow.up"), primaryAction: UIAction { [weak self] _ in self?.share() })
        share.accessibilityLabel = "PDF 보내기"
        share.isEnabled = false
        navigationItem.rightBarButtonItem = share
        load()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        toTop()
        if shareWhenReady, file != nil { share() }
    }

    private var atTop = false

    /// 처음 한 번 — 첫 장 맨 위부터 보이게(PDFView 가 머리 높이만큼 내려앉는다)
    private func toTop() {
        guard !atTop, view.window != nil, let first = pdfView.document?.page(at: 0) else { return }
        atTop = true
        view.layoutIfNeeded()
        pdfView.go(to: CGRect(x: 0, y: first.bounds(for: .mediaBox).maxY, width: 1, height: 1), on: first)
    }

    private func load() {
        Task { @MainActor [weak self] in
            guard let id = self?.contractId else { return }
            do {
                let json = try await AdmAPI.call("GET", "contracts/\(id)/doc")
                guard let self else { return }
                let data = AdmContractPDF(json).render()
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let safeName = self.name.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|\n")).joined(separator: " ")
                let url = dir.appendingPathComponent("표준계약서_\(safeName).pdf")
                try data.write(to: url, options: .completeFileProtection)
                self.file = url
                self.pdfView.document = PDFDocument(data: data)
                if self.transitionCoordinator == nil { self.toTop() }
                self.spinner.stopAnimating()
                self.navigationItem.rightBarButtonItem?.isEnabled = true
                if self.shareWhenReady, self.viewIfLoaded?.window != nil, self.transitionCoordinator == nil { self.share() }
            } catch {
                self?.spinner.stopAnimating()
                self?.admHandle(error)
            }
        }
    }

    private func share() {
        guard let file, presentedViewController == nil else { return }
        shareWhenReady = false
        let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        sheet.popoverPresentationController?.barButtonItem = navigationItem.rightBarButtonItem
        present(sheet, animated: true)
    }
}

// MARK: - A4 문서 그리기(웹 ContractDocument 와 같은 모양 · 794px 폭 기준)

struct AdmContractPDF {
    private let doc: AdmJSON
    private let c: AdmJSON

    init(_ doc: AdmJSON) {
        self.doc = doc
        c = doc["contract"]
    }

    private static let page = CGSize(width: 595.28, height: 841.89)   // A4 pt
    private static let width: CGFloat = 794                           // 웹 문서 폭(px)
    private static let scale = page.width / width
    private static let side = width * 0.09
    private static let top = width * 0.08
    private static let bottom = page.height / scale - width * 0.08
    private static let inner = width - side * 2

    private static let ink = UIColor(admHex: 0x191F28)
    private static let soft = UIColor(admHex: 0x4E5968)
    private static let muted = UIColor(admHex: 0x8B95A1)
    private static let box = UIColor(admHex: 0xF4F5F7)
    private static let line = UIColor(admHex: 0xE5E8EB)

    /// 그릴 덩어리: 높이 + (x, y)에 그리기
    private struct Block {
        let height: CGFloat
        let draw: (CGFloat, CGFloat) -> Void
        static let empty = Block(height: 0) { _, _ in }
    }

    // 문서는 앱 글꼴(테마)과 상관없이 늘 기기 기본 글꼴
    private static func font(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont { UIFont.adm_systemFont(ofSize: size, weight: weight) }

    private static func attr(_ s: String, _ size: CGFloat, _ weight: UIFont.Weight = .regular, _ color: UIColor = soft, leading: CGFloat = 1.35, right: Bool = false) -> NSMutableAttributedString {
        let f = font(size, weight)
        let p = NSMutableParagraphStyle()
        p.minimumLineHeight = size * leading
        p.maximumLineHeight = size * leading
        p.lineBreakStrategy = .hangulWordPriority
        p.alignment = right ? .right : .left
        return NSMutableAttributedString(string: s, attributes: [.font: f, .foregroundColor: color, .paragraphStyle: p, .baselineOffset: (size * leading - f.lineHeight) / 2])
    }

    /// 회색 이름 + 값 한 줄
    private static func pair(_ k: String, _ v: String, _ size: CGFloat = 12.5) -> NSMutableAttributedString {
        let s = attr("\(k)  ", size, .regular, muted)
        s.append(attr(v, size))
        return s
    }

    private static func text(_ s: NSAttributedString, _ w: CGFloat) -> Block {
        let h = ceil(s.boundingRect(with: CGSize(width: w, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height)
        return Block(height: h) { x, y in s.draw(with: CGRect(x: x, y: y, width: w, height: h + 2), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil) }
    }

    private static func stack(_ blocks: [Block], gap: CGFloat = 0) -> Block {
        let shown = blocks.filter { $0.height > 0 }
        let h = shown.reduce(0) { $0 + $1.height } + gap * CGFloat(max(shown.count - 1, 0))
        return Block(height: h) { x, y in
            var y = y
            for b in shown {
                b.draw(x, y)
                y += b.height + gap
            }
        }
    }

    private static func columns(_ parts: [(x: CGFloat, block: Block)]) -> Block {
        Block(height: parts.map(\.block.height).max() ?? 0) { x, y in parts.forEach { $0.block.draw(x + $0.x, y) } }
    }

    private static func card(_ content: Block) -> Block {
        Block(height: content.height + 40) { x, y in
            box.setFill()
            UIBezierPath(roundedRect: CGRect(x: x, y: y, width: inner, height: content.height + 40), cornerRadius: 16).fill()
            content.draw(x + 24, y + 20)
        }
    }

    /// 위에 줄 긋고 여백 20
    private static func ruled(_ content: Block) -> Block {
        Block(height: content.height + 21) { x, y in
            line.setFill()
            UIRectFill(CGRect(x: x, y: y, width: inner, height: 1))
            content.draw(x, y + 21)
        }
    }

    private static func heading(_ ko: String, _ en: String, size: CGFloat, sub: CGFloat) -> Block {
        stack([text(attr(ko, size, .bold, ink), inner), text(attr(en, sub, .regular, muted), inner)], gap: 2)
    }

    /// 장 제목(아래 검은 줄)
    private static func chapter(_ ko: String, _ en: String) -> Block {
        let t = stack([text(attr(ko, 15, .bold, ink), inner), text(attr(en.uppercased(), 10.5, .medium, muted), inner)])
        return Block(height: t.height + 19) { x, y in
            t.draw(x, y)
            ink.setFill()
            UIRectFill(CGRect(x: x, y: y + t.height + 6, width: inner, height: 1))
        }
    }

    private static func party(_ rows: [(String, String?)], _ w: CGFloat) -> Block {
        stack(rows.map { k, v in
            columns([(0, text(attr(k, 12.5, .regular, muted), 72)), (76, text(attr(v ?? " ", 12.5, .regular, ink), w - 76))])
        }, gap: 6)
    }

    private var provider: [(String, String?)] {
        let p = doc["provider"]
        return [("상호", p["company"].text), ("주소", p["address"].text), ("업태", p["bizType"].text), ("종목", p["bizItem"].text), ("사업자번호", p["bizNo"].text), ("대표전화", p["phone"].text), ("대표자", "\(p["ceo"].str)(인)")]
    }

    private func amounts(_ w: CGFloat) -> Block {
        let dev = AdmTheme.won(c["dev_amount"].int)
        // 큰 금액도 한 줄에(‘원’이 아랫줄로 떨어지지 않게 폭에 맞춰 줄인다)
        var size: CGFloat = 30
        while size > 14, Self.attr(dev, size, .bold).size().width > w - 2 { size -= 1 }
        return Self.stack([
            Self.text(Self.attr("Total", 13, .bold, Self.ink), w),
            Self.text(Self.attr(dev, size, .bold, Self.ink, leading: 1.3), w),
            Block(height: 4) { _, _ in },
            Self.text(Self.pair("개발비", dev), w),
            Self.text(Self.pair("부가세", AdmTheme.won(c["vat"].int)), w),
            Self.text(Self.pair("Vat포함", AdmTheme.won(c["total"].int)), w),
        ], gap: 2)
    }

    /// 보증금 · 구분 · 대금지급 · 지체상금율(2×2)
    private func info(_ w: CGFloat) -> Block {
        func one(_ k: String, _ key: String) -> Block { Self.text(Self.pair(k, c[key].text ?? "N/A"), w / 2 - 12) }
        return Self.stack([
            Self.columns([(0, one("계약 보증금", "deposit")), (w / 2, one("보증금 구분", "deposit_type"))]),
            Self.columns([(0, one("대금지급", "payment_terms")), (w / 2, one("지체상금율", "penalty_rate"))]),
        ], gap: 6)
    }

    private func schedule(_ w: CGFloat) -> Block {
        let stages = doc["schedule"].array
        guard !stages.isEmpty else { return .empty }
        let s = Self.attr("대금 지급 일정  ", 12.5, .regular, Self.muted)
        for (i, x) in stages.enumerated() {
            if i > 0 { s.append(Self.attr(" · ", 12.5, .regular, Self.muted)) }
            s.append(Self.attr("\(x["label"].str)(\(x["percent"].trimmed)%) ", 12.5))
            s.append(Self.attr(AdmTheme.won(x["amount"].int), 12.5, .semibold, Self.ink))
        }
        return Self.text(s, w)
    }

    private var feeGuide: Block {
        Self.stack([
            Self.text(Self.attr("재경비 및 기술료 청구 안내", 12.5, .bold, Self.ink), Self.inner),
            Self.text(Self.attr(doc["fee_guide"].str, 11.5, leading: 1.625), Self.inner),
        ], gap: 6)
    }

    private static func wordmark(_ color: UIColor) -> Block {
        guard let mark = UIImage(named: "JLWordmark")?.withTintColor(color, renderingMode: .alwaysOriginal), mark.size.height > 0 else { return .empty }
        let size = CGSize(width: 22 * mark.size.width / mark.size.height, height: 22)
        // PDF 에 물들인 그림을 바로 그리면 네모로 칠해진다 → 또렷한 비트맵으로 한 번 그려서 넣는다
        let format = UIGraphicsImageRendererFormat()
        format.scale = 6
        let logo = UIGraphicsImageRenderer(size: size, format: format).image { _ in mark.draw(in: CGRect(origin: .zero, size: size)) }
        return Block(height: 22) { x, y in logo.draw(in: CGRect(origin: CGPoint(x: x, y: y), size: size)) }
    }

    func render() -> Data {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: "표준계약서 \(c["gap_company"].str)", kCGPDFContextCreator as String: "제이씨랩"]
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: Self.page), format: format)
        // 색은 문서용 고정값 — 다크 모드여도 흰 종이
        return renderer.pdfData { ctx in
            var y: CGFloat = 0
            func newPage() {
                ctx.beginPage()
                ctx.cgContext.scaleBy(x: Self.scale, y: Self.scale)
                y = Self.top
            }
            /// 자리가 모자라면 다음 장으로
            func put(_ b: Block, gap: CGFloat = 0) {
                guard b.height > 0 else { return }
                if y > Self.top {
                    if y + gap + b.height > Self.bottom { newPage() } else { y += gap }
                }
                b.draw(Self.side, y)
                y += b.height
            }
            /// 한 장보다 긴 글(특약)은 문단씩 나눠 잇는다
            func putLong(_ title: NSAttributedString, _ paragraphs: [NSAttributedString], gap: CGFloat) {
                let blocks = [Self.text(title, Self.inner)] + paragraphs.map { Self.text($0, Self.inner) }
                let whole = Self.stack(blocks, gap: 4)
                if whole.height <= Self.bottom - Self.top { return put(whole, gap: gap) }
                put(blocks[0], gap: gap)
                for p in paragraphs {
                    var rest = p
                    while rest.length > 0 {
                        let b = Self.text(rest, Self.inner)
                        if b.height <= Self.bottom - Self.top {
                            put(b, gap: 4)
                            break
                        }
                        // 문단 하나가 한 장보다 길다 → 들어가는 만큼 자른다
                        let room = CGSize(width: Self.inner, height: Self.bottom - y - 4)
                        var fit = CFRange()
                        CTFramesetterSuggestFrameSizeWithConstraints(CTFramesetterCreateWithAttributedString(rest), CFRange(), nil, room, &fit)
                        guard fit.length > 0 else {
                            newPage()
                            continue
                        }
                        // 낱말 중간이면 바로 앞 띄어쓰기까지만
                        let space = (rest.string as NSString).range(of: " ", options: .backwards, range: NSRange(location: 0, length: fit.length))
                        let cut = space.location == NSNotFound || space.location == 0 ? fit.length : space.location + 1
                        put(Self.text(rest.attributedSubstring(from: NSRange(location: 0, length: cut)), Self.inner), gap: 4)
                        rest = rest.attributedSubstring(from: NSRange(location: cut, length: rest.length - cut))
                    }
                }
            }

            // 표지
            newPage()
            Self.wordmark(UIColor(admHex: 0xC4CBD4)).draw(Self.width - Self.side - 99, y + 6)
            put(Self.heading("표준계약서", "standard contract", size: 28, sub: 14))
            put(amounts(Self.inner), gap: 36)
            let inBox = Self.inner - 48
            let name = Self.attr("계약명  ", 15, .bold, Self.soft)
            name.append(Self.attr(c["title"].str, 15, .bold, Self.ink))
            put(Self.card(Self.stack([
                Self.text(name, inBox),
                Block(height: 6) { _, _ in },
                info(inBox),
                Self.text(Self.pair("계약기간", c["period"].str), inBox),
                Self.text(Self.pair("사후오류보증", c["warranty"].str), inBox),
                Self.text(Self.pair("입금계좌", c["account"].str), inBox),
                schedule(inBox),
            ], gap: 6)), gap: 32)
            let half = (inBox - 32) / 2
            func titled(_ t: String, _ rows: [(String, String?)], _ w: CGFloat) -> Block {
                Self.stack([Self.text(Self.attr(t, 14, .bold, Self.ink), w), Self.party(rows, w)], gap: 12)
            }
            let gap: [(String, String?)] = [("상호", c["gap_company"].text), ("주소", c["gap_address"].text), ("사업자번호", c["gap_biz_no"].text), ("대표전화", c["gap_phone"].text), ("대표자", c["gap_ceo"].text)]
            put(Self.card(Self.columns([(0, titled("Provider info.(을)", provider, half)), (half + 32, titled("Recipient info.(갑)", gap, half))])), gap: 28)
            put(Self.ruled(feeGuide), gap: 32)
            put(Self.ruled(Self.text(Self.attr(doc["pledge"].str, 12, leading: 1.625), Self.inner)), gap: 24)
            let d = doc["date"]
            put(Self.text(Self.attr("\(d["y"].text ?? "        ")년   \(d["m"].text ?? "    ")월   \(d["d"].text ?? "    ")일", 15, .bold, Self.ink), Self.inner), gap: 28)

            // 계약명세서
            newPage()
            put(Self.heading("계약명세서", "Statement of contract", size: 22, sub: 13))
            let left = inBox - 230
            put(Self.card(Self.columns([
                (0, Self.stack([Self.text(Self.pair("대금지급", c["account"].str), left), info(left), schedule(left)], gap: 8)),
                (inBox - 206, amounts(206)),
            ])), gap: 24)
            for (i, p) in doc["statement"].array.enumerated() {
                put(Self.columns([(0, Self.text(Self.attr("\(i + 1).", 12, .bold, Self.muted, leading: 1.625), 20)), (22, Self.text(Self.attr(p.str, 12, leading: 1.625), Self.inner - 22))]), gap: i == 0 ? 28 : 12)
            }

            // 약관 6장
            newPage()
            for (i, ch) in doc["chapters"].array.enumerated() {
                let head = Self.chapter(ch["titleKo"].str, ch["titleEn"].str)
                let articles = ch["articles"].array.map { a -> (NSAttributedString, [NSAttributedString]) in
                    let title = Self.attr("\(a["no"].str) ", 12.5, .bold, Self.ink)
                    title.append(Self.attr("(\(a["title"].str))", 12.5, .semibold, Self.ink))
                    return (title, a["clauses"].array.map { Self.attr($0.str, 11.5, leading: 1.625) })
                }
                // 장 제목만 쪽 끝에 남지 않게 첫 조가 들어갈 자리까지 보고 앉힌다
                let first = articles.first.map { Self.stack(([$0.0] + $0.1).map { Self.text($0, Self.inner) }, gap: 4).height } ?? 0
                if y > Self.top, y + 32 + head.height + 12 + first > Self.bottom { newPage() }
                put(head, gap: i == 0 ? 0 : 32)
                for (title, clauses) in articles { putLong(title, clauses, gap: 12) }
            }

            // Man month
            newPage()
            put(Self.wordmark(Self.ink))
            let mmTitle = Self.text(Self.attr("Man month", 22, .bold, Self.ink), Self.inner - 14)
            put(Block(height: mmTitle.height) { x, y in
                Self.ink.setFill()
                UIRectFill(CGRect(x: x, y: y, width: 2, height: mmTitle.height))
                mmTitle.draw(x + 14, y)
            }, gap: 28)
            put(Self.columns([(0, amounts(200)), (240, titled("Provider info.(을)", provider, Self.inner - 240))]), gap: 28)
            put(Self.ruled(feeGuide), gap: 32)
            let tech = doc["tech_stack"].array
            if !tech.isEmpty {
                put(Self.ruled(Self.stack([Self.text(Self.attr("사용기술스택 및 서드파티", 12.5, .bold, Self.ink), Self.inner)]
                    + tech.enumerated().map { Self.text(Self.attr("\($0.offset + 1). \($0.element.str)", 12), Self.inner) }, gap: 3)), gap: 24)
            }
            let widths: [CGFloat] = [0.29, 0.14, 0.10, 0.17, 0.12, 0.18].map { $0 * Self.inner }
            func tableRow(_ cells: [NSAttributedString], pad: CGFloat, border: UIColor?) -> Block {
                var x: CGFloat = 0
                let parts = zip(cells, widths).map { s, w -> (x: CGFloat, block: Block) in
                    defer { x += w }
                    return (x, Self.text(s, w - (x + w > Self.inner - 1 ? 0 : 10)))
                }
                let row = Self.columns(parts)
                return Block(height: row.height + pad * 2) { x, y in
                    row.draw(x, y + pad)
                    if let border {
                        border.setFill()
                        UIRectFill(CGRect(x: x, y: y + row.height + pad * 2 - 1, width: Self.inner, height: 1))
                    }
                }
            }
            let heads = [("Role", "역할"), ("Project in all", "투여인원 수"), ("Grade", "등급"), ("Participation rate", "참여율"), ("Man month", "M/M"), ("Total labor costs", "총 인건비")]
            put(Self.ruled(tableRow(heads.enumerated().map { i, h in
                let s = Self.attr(h.0 + "\n", 11.5, .semibold, Self.ink, right: i == 5)
                s.append(Self.attr(h.1, 10, .medium, Self.muted, right: i == 5))
                return s
            }, pad: 4, border: Self.ink)), gap: 28)
            for r in doc["manmonth"]["rows"].array {
                put(tableRow([
                    Self.attr(r["role"].str, 11.5, .medium, Self.ink),
                    Self.attr(r["headcount"].trimmed, 11.5),
                    Self.attr(r["grade"].str, 11.5),
                    Self.attr(r["participation"].trimmed, 11.5),
                    Self.attr(mmText(r["mm"].double), 11.5),
                    Self.attr(AdmTheme.won(r["laborCost"].int), 11.5, .semibold, Self.ink, right: true),
                ], pad: 10, border: Self.line))
            }
            put(tableRow([
                Self.attr("합계", 11.5, .bold, Self.ink), Self.attr("", 11.5), Self.attr("", 11.5), Self.attr("", 11.5),
                Self.attr(mmText(doc["manmonth"]["total_mm"].double), 11.5, .bold, Self.ink),
                Self.attr(AdmTheme.won(doc["manmonth"]["total"].int), 11.5, .bold, Self.ink, right: true),
            ], pad: 10, border: nil))

            // 특약
            let terms = doc["terms"].array
            if !terms.isEmpty {
                newPage()
                put(Self.chapter("특약사항", "Special Terms"))
                for (i, t) in terms.enumerated() {
                    let title = Self.attr("특약 \(i + 1)" + (t["title"].text.map { " (\($0))" } ?? ""), 12.5, .bold, Self.ink)
                    putLong(title, t["body"].str.components(separatedBy: "\n").map { Self.attr($0.isEmpty ? " " : $0, 11.5, leading: 1.625) }, gap: 12)
                }
            }
        }
    }
}
