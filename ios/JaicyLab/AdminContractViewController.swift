import PDFKit
import UIKit

// 계약서 한 건(전부 네이티브) — 칸마다 바로 저장 · 투입 인력 · 특약 · A4 문서(PDF).
// 금액·비중 계산과 약관 문구는 서버가 내려준다(GET contracts/:id · contracts/:id/doc) — 웹 계약서와 같은 값.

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
        cell.choose(value)
        return cell
    }

    /// 계산된 값(고칠 수 없음)
    private func fixedCell(_ indexPath: IndexPath, _ name: String, _ value: String, strong: Bool = false) -> UITableViewCell {
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: "field", for: indexPath)) as! AdmFieldCell
        cell.setup(name, kind: .fixed)
        cell.selectionStyle = .none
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
