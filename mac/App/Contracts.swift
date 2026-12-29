import PDFKit
import SwiftUI

struct ContractsPage: View {
    @Environment(Desk.self) private var desk
    private let work = Work.shared
    @State private var scope: Scope = .all
    @State private var tab = "all"
    @State private var kind = "all"
    @State private var query = ""
    @State private var sort: (key: Column, up: Bool) = (.date, false)
    @State private var open: Int?

    enum Column: String { case name = "고객", kind = "종류", total = "금액", date = "계약일", state = "상태" }

    var body: some View {
        ZStack {
            if let id = open {
                ContractEditor(id: id) { withAnimation(.easeOut(duration: 0.2)) { open = nil } }.id(id).transition(.opacity)
            } else { list.transition(.opacity) }
        }
        .live(Work.tables) { await work.load() }
        .onAppear(perform: take)
        .onChange(of: desk.openContract) { take() }
        .onChange(of: desk.newTick) { create() }
        .onChange(of: open, initial: true) { desk.closer = open == nil ? nil : { NSApp.keyWindow?.makeFirstResponder(nil); withAnimation(.easeOut(duration: 0.2)) { open = nil } } }
    }

    private func take() {
        guard let id = desk.openContract else { return }
        open = id
        desk.openContract = nil
    }

    private var rows: [ContractRow] {
        var all = work.contracts.filter { c in
            let here = switch scope { case .all: true; case .loose: c.folder == nil; case .folder(let f): c.folder == f }
            return here && (tab == "all" || c.signed == (tab == "signed")) && (kind == "all" || c.kind.hasPrefix(kind == "app" ? "앱" : "홈페이지"))
        }
        let q = query.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty { all = all.filter { "\($0.name) \($0.title) \($0.kind)".localizedCaseInsensitiveContains(q) } }
        let up = all.sorted { a, b in
            switch sort.key {
            case .name: a.name.localizedStandardCompare(b.name) == .orderedAscending
            case .kind: a.kind < b.kind
            case .total: a.total < b.total
            case .date: (a.date, a.id) < (b.date, b.id)
            case .state: !a.signed && b.signed
            }
        }
        return sort.up ? up : up.reversed()
    }

    private var list: some View {
        let all = rows
        return Board(title: "계약서", tabs: [TabItem(id: "all", label: "전체"), TabItem(id: "draft", label: "작성 중"), TabItem(id: "signed", label: "체결")], tab: tab, pick: { tab = $0 }, railed: true) {
            Button("새 계약서", action: create).buttonStyle(MainButton())
        } rail: {
            RailGroup(title: "찾기") { SearchBox(placeholder: "고객 · 제목", text: $query) }
            FolderRail(kind: .contract, scope: $scope, add: { work.addFolder(.contract) { scope = .folder($0) } }) { id, to in work.moveContract(id, to: to) }
            RailGroup(title: "분야") {
                RailRow(label: "전체", count: work.contracts.count, on: kind == "all") { kind = "all" }
                RailRow(label: "홈페이지", count: work.contracts.count { $0.kind.hasPrefix("홈페이지") }, on: kind == "homepage") { kind = "homepage" }
                RailRow(label: "앱", count: work.contracts.count { $0.kind.hasPrefix("앱") }, on: kind == "app") { kind = "app" }
            }
        } main: {
            ListPane(count: all.count, empty: "계약서가 없어요", loading: !work.loaded) {
                Text("합계 \(AdmTheme.won(all.reduce(0) { $0 + $1.total }))").font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(C.muted)
            } head: {
                Cell { head(.name) }
                Cell(width: .pt(84)) { head(.state) }
                Cell(width: .pt(160), rank: 3) { head(.kind) }
                Cell(width: .pt(130), align: .trailing) { head(.total) }
                Cell(width: .pt(112), rank: 2, align: .trailing) { head(.date) }
            } rows: {
                ForEach(Array(all.enumerated()), id: \.element.id) { n, c in row(c, n) }
            }
        }
    }

    private func head(_ c: Column) -> some View {
        Button { withAnimation(.easeOut(duration: 0.2)) { sort = sort.key == c ? (c, !sort.up) : (c, c == .name || c == .kind) } } label: {
            HStack(spacing: 3) {
                Text(c.rawValue)
                if sort.key == c { Icon(sort.up ? "AdmArrowUp" : "AdmArrowDown", 14) }
            }
            .foregroundStyle(sort.key == c ? C.ink : C.muted).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func row(_ c: ContractRow, _ n: Int) -> some View {
        ListRow(order: n, action: { withAnimation(.easeOut(duration: 0.2)) { open = c.id } }) {
            Cell { TwoLine(title: c.name, sub: c.company != nil ? c.title : nil) }
            Cell(width: .pt(84)) { Chip(text: c.signed ? "체결" : "작성 중", tone: c.signed ? "blue" : "gray") }
            Cell(width: .pt(160), rank: 3) { Text(c.kind).cellText(.medium, C.soft) }
            Cell(width: .pt(130), align: .trailing) { Text(AdmTheme.won(c.total)).cellText(.semibold).monospacedDigit() }
            Cell(width: .pt(112), rank: 2, align: .trailing) { Text(Day.word(c.date)).cellText().monospacedDigit() }
        }
        .draggable("row:\(c.id)") { Text(c.name).font(.system(size: 13, weight: .medium)).padding(8) }
        .contextMenu {
            MenuItems(items: [
                Item(title: c.signed ? "체결 해제" : "체결로 표시", symbol: c.signed ? "arrow.uturn.backward" : "checkmark.seal") { work.sign(c, !c.signed) },
                work.moveMenu(c.folder) { work.moveContract(c.id, to: $0) },
                Item(title: "PDF로 저장…", symbol: "square.and.arrow.down") { ContractFile.save(c.id, name: c.name) },
                Item(title: "인쇄…", symbol: "printer") { ContractFile.print(c.id) },
                .divider,
                Item(title: "삭제", symbol: "trash", danger: true) { work.removeContract(c.id, c.name) },
            ])
        }
    }

    private func create() {
        guard open == nil else { return }
        var folder = 0
        if case .folder(let f) = scope { folder = f }
        desk.prompt("새 계약서", fields: [("고객 상호", "")], yes: "만들기") { v in
            work.send("POST", "contracts", ["folder_id": folder, "gap_company": v.first ?? ""]) { j in
                if let id = j["contract"]["id"].int { withAnimation(.easeOut(duration: 0.2)) { open = id } }
            }
        }
    }
}

// MARK: - PDF 저장 · 인쇄

@MainActor
enum ContractFile {
    static func render(_ id: Int) async throws -> Data { AdmContractPDF(try await API.call("GET", "contracts/\(id)/doc")).render() }

    static func save(_ id: Int, name: String) {
        Desk.shared.run {
            let data = try await render(id)
            let p = NSSavePanel()
            p.allowedContentTypes = [.pdf]
            p.nameFieldStringValue = "표준계약서_\(name.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|\n")).joined(separator: " ")).pdf"
            #if DEBUG
            if let path = Control.saved() { try data.write(to: URL(fileURLWithPath: path)); return Desk.shared.say("저장했어요") }
            #endif
            guard await p.begin() == .OK, let url = p.url else { return }
            try data.write(to: url)
            Desk.shared.say("저장했어요")
        }
    }

    static func print(_ id: Int) {
        Desk.shared.run {
            guard let doc = PDFDocument(data: try await render(id)) else { return }
            let info = NSPrintInfo.shared
            info.paperSize = NSSize(width: 595.28, height: 841.89)
            info.topMargin = 0; info.bottomMargin = 0; info.leftMargin = 0; info.rightMargin = 0
            doc.printOperation(for: info, scalingMode: .pageScaleToFit, autoRotate: false)?.run()
        }
    }
}

// MARK: - 계약서 한 건: 왼쪽 칸 · 오른쪽 진짜 문서

@MainActor
@Observable
final class ContractModel {
    let id: Int
    var c = AdmJSON(nil)
    var pdf: PDFDocument?
    private var chain: Task<Void, Never>?
    private var inflight = 0
    private var drawing: Task<Void, Never>?

    init(id: Int) { self.id = id }

    func load(gone: () -> Void) async {
        do {
            let j = try await API.call("GET", "contracts/\(id)")
            guard inflight == 0 else { return }
            let before = c["updated_at"].text
            c = j["contract"]
            if pdf == nil || c["updated_at"].text != before { draw() }
        } catch let e as APIError where e.status == 404 { gone() } catch { Desk.shared.handle(error, quiet: c.exists) }
    }

    /// 순서대로 하나씩 저장 · 화면엔 먼저 반영
    func save(_ body: [String: Any]) {
        var now = c.raw as? [String: Any] ?? [:]
        now.merge(body) { _, n in n }
        c = AdmJSON(now)
        inflight += 1
        let before = chain
        chain = Task {
            await before?.value
            do {
                let j = try await API.call("PATCH", "contracts/\(id)", body)
                inflight -= 1
                if inflight == 0 { c = j["contract"]; draw() }
            } catch {
                inflight -= 1
                Desk.shared.handle(error)
                if inflight == 0, let j = try? await API.call("GET", "contracts/\(id)") { c = j["contract"] }
            }
            if inflight == 0 { await Work.shared.load() }
        }
    }

    private func draw() {
        drawing?.cancel()
        drawing = Task {
            guard let data = try? await ContractFile.render(id), !Task.isCancelled else { return }
            pdf = PDFDocument(data: data)
        }
    }

    /// 저장이 다 끝난 뒤에 할 일
    func settled(_ work: @escaping () -> Void) {
        NSApp.keyWindow?.makeFirstResponder(nil)
        let wait = chain
        Task { await wait?.value; await self.chain?.value; work() }
    }

    func rows(_ key: String) -> [[String: Any]] { c[key].array.compactMap { $0.raw as? [String: Any] } }
    func set(_ key: String, _ i: Int, _ field: String, _ value: Any) {
        var r = rows(key)
        guard r.indices.contains(i) else { return }
        r[i][field] = value
        save([key: r])
    }
    func add(_ key: String, _ row: [String: Any]) { save([key: rows(key) + [row]]) }
    func drop(_ key: String, _ i: Int) {
        var r = rows(key)
        guard r.indices.contains(i) else { return }
        r.remove(at: i)
        save([key: r])
    }
}

struct ContractEditor: View {
    let close: () -> Void
    @State private var m: ContractModel
    @Environment(Desk.self) private var desk
    private let work = Work.shared

    init(id: Int, close: @escaping () -> Void) {
        self.close = close
        _m = State(initialValue: ContractModel(id: id))
    }

    private var c: AdmJSON { m.c }
    private var name: String { c["gap_company"].text ?? c["title"].text ?? "계약서" }
    private var signed: Bool { c["status"].str == "signed" }

    var body: some View {
        Panel {
            VStack(spacing: 0) {
                HeadBar {
                    HStack(spacing: 10) {
                        IconButton(icon: "WebBack", help: "목록", size: 18, box: 32, tint: C.soft, glass: true, action: close)
                        Text(c.exists ? name : " ").font(.system(size: 20, weight: .bold)).foregroundStyle(C.ink).lineLimit(1)
                        if c.exists { Chip(text: signed ? "체결" : "작성 중", tone: signed ? "blue" : "gray") }
                    }
                } trailing: {
                    IconButton(icon: "AdmBin", help: "계약서 삭제", size: 15, box: 32, tint: C.soft, overTint: C.red, glass: true) { work.removeContract(m.id, name, then: close) }
                    Button("인쇄") { m.settled { ContractFile.print(m.id) } }.buttonStyle(MainButton()).fixedSize()
                    Button("PDF 저장") { m.settled { ContractFile.save(m.id, name: name) } }.buttonStyle(MainButton()).fixedSize()
                    Button(signed ? "체결 해제" : "체결로 표시") { m.save(["status": signed ? "draft" : "signed"]) }.buttonStyle(MainButton()).fixedSize()
                }
                if c.exists {
                    HStack(spacing: 0) {
                        ScrollView { form.padding(.horizontal, 22).padding(.top, 2).padding(.bottom, 40) }.frame(width: 400)
                        Rectangle().fill(C.line).frame(width: 1)
                        PDFPane(doc: m.pdf, theme: Themes.shared.now)
                    }
                } else { Loading().frame(maxHeight: .infinity) }
            }
        }
        .live(["contracts"]) { await m.load(gone: close) }
    }

    // MARK: 칸

    private var form: some View {
        VStack(spacing: 0) {
            box("계약 유형") {
                pair {
                    select("분야", "kind", [("homepage", "홈페이지 개발"), ("app", "앱 개발")])
                    select("계약 종류", "contract_type", [("new", "신규개발"), ("addon", "추가개발"), ("maintenance", "유지보수"), ("small", "소규모개발")])
                }
                pair {
                    Labeled(label: "폴더") {
                        SelectBox(options: [("0", "폴더 없음")] + work.folders.map { ("\($0.id)", $0.name) }, current: "\(c["folder_id"].int ?? 0)") { m.save(["folder_id": Int($0) ?? 0]) }
                    }
                    select("대금 방식", "payment_type", [("lump", "일시금"), ("installment", "중도금·잔금")])
                }
                if c["payment_type"].str == "installment" { stages }
            }
            box("고객 (갑)") {
                Labeled(label: "고객 불러오기") {
                    SelectBox(options: [("0", "직접 입력")] + work.clients.map { ("\($0.id)", $0.name) }, current: "\(c["client_id"].int ?? 0)") { m.save(["client_id": Int($0) ?? 0]) }
                }
                pair { field("상호", "gap_company"); field("대표자", "gap_ceo") }
                field("주소", "gap_address")
                pair { field("사업자번호", "gap_biz_no"); field("대표전화", "gap_phone") }
            }
            box("계약 · 금액") {
                field("계약명", "title")
                pair {
                    Labeled(label: "개발비(공급가)") { AutoField(value: "\(c["dev_amount"].int ?? 0)", placeholder: "0", number: true, align: .trailing) { m.save(["dev_amount": Int($0) ?? 0]) } }
                    Labeled(label: "계약일") { DateBox(value: c["contract_date"].text, placeholder: "고르기", compact: false) { m.save(["contract_date": $0 ?? ""]) } }
                }
                sums([("공급가", c["dev_amount"].int, false), ("부가세", c["vat"].int, false), ("합계", c["total"].int, true)])
            }
            box("투입 인력", add: { m.add("roles", ["role": "", "grade": "중급", "headcount": 1, "participation": 100, "weight": 0]) }) {
                pair {
                    Labeled(label: "맨먼스 단가") { AutoField(value: "\(c["manmonth_rate"].int ?? 0)", placeholder: "0", number: true, align: .trailing) { m.save(["manmonth_rate": Int($0) ?? 0]) } }
                    Labeled(label: "총 맨먼스") { Text(mmText(c["total_mm"].double)).font(.system(size: 14, weight: .semibold)).monospacedDigit().foregroundStyle(C.ink).frame(height: 44) }
                }
                ForEach(c["roles"].array.indices, id: \.self) { role($0) }
                if !c["roles"].array.isEmpty { total(c["roles"].array.map { $0["weight"].double }, "비중 합계") }
            }
            box("기술스택", add: { desk.prompt("기술 추가", fields: [("예: Next.js", "")], yes: "추가") { v in if let t = v.first, !t.isEmpty { m.save(["tech_stack": c["tech_stack"].array.map(\.str) + [t]]) } } }) {
                let tech = c["tech_stack"].array.map(\.str)
                ForEach(tech.indices, id: \.self) { i in
                    HStack(spacing: 6) {
                        AutoField(value: tech[i]) { v in var t = tech; t[i] = v; m.save(["tech_stack": t.filter { !$0.isEmpty }]) }
                        IconButton(icon: "AdmX", help: "빼기", size: 12, box: 32) { var t = tech; t.remove(at: i); m.save(["tech_stack": t]) }
                    }
                }
            }
            box("계약 조건") {
                pair { field("계약 보증금", "deposit"); field("보증금 구분", "deposit_type") }
                pair { field("대금지급", "payment_terms"); field("지체상금율", "penalty_rate") }
                field("계약기간", "period")
                field("사후오류보증", "warranty")
                field("입금계좌", "account")
            }
            box("특약", add: { m.add("special_terms", ["title": "", "body": ""]) }) {
                ForEach(c["special_terms"].array.indices, id: \.self) { i in
                    let t = c["special_terms"].array[i]
                    VStack(spacing: 8) {
                        HStack(spacing: 6) {
                            AutoField(value: t["title"].str, placeholder: "특약 \(i + 1) 제목") { m.set("special_terms", i, "title", $0) }
                            IconButton(icon: "AdmX", help: "빼기", size: 12, box: 32) { m.drop("special_terms", i) }
                        }
                        AutoText(value: t["body"].str, placeholder: "내용") { m.set("special_terms", i, "body", $0) }
                    }
                    .modifier(Split(first: i == 0))
                }
            }
        }
    }

    private var stages: some View {
        VStack(spacing: 8) {
            ForEach(c["payment_schedule"].array.indices, id: \.self) { i in
                let s = c["payment_schedule"].array[i]
                HStack(spacing: 6) {
                    AutoField(value: s["label"].str, placeholder: "단계") { m.set("payment_schedule", i, "label", $0) }.frame(width: 104)
                    percent(s["percent"].trimmed) { m.set("payment_schedule", i, "percent", $0) }.frame(width: 72)
                    Text(AdmTheme.won(c["schedule_amounts"].array[safe: i]?.int)).font(.system(size: 13)).monospacedDigit().foregroundStyle(C.ink).lineLimit(1).frame(maxWidth: .infinity, alignment: .trailing)
                    IconButton(icon: "AdmX", help: "빼기", size: 12, box: 32) { m.drop("payment_schedule", i) }
                }
            }
            HStack {
                Button("단계 추가") { m.add("payment_schedule", ["label": "", "percent": 0]) }.buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(C.brandInk)
                Spacer()
                total(c["payment_schedule"].array.map { $0["percent"].double }, "합계")
            }
        }
    }

    private func role(_ i: Int) -> some View {
        let r = c["roles"].array[i], cost = c["role_costs"].array[safe: i]
        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                AutoField(value: r["role"].str, placeholder: "역할") { m.set("roles", i, "role", $0) }
                AutoField(value: r["grade"].str, placeholder: "등급") { m.set("roles", i, "grade", $0) }.frame(width: 84)
                IconButton(icon: "AdmX", help: "빼기", size: 12, box: 32) { m.drop("roles", i) }
            }
            HStack(spacing: 6) {
                percent(r["headcount"].trimmed, unit: "명") { m.set("roles", i, "headcount", $0) }.help("인원")
                percent(r["participation"].trimmed, unit: "% 참여") { m.set("roles", i, "participation", $0) }.help("참여율")
                percent(r["weight"].trimmed, unit: "% 비중") { m.set("roles", i, "weight", $0) }.help("비중")
            }
            if let cost {
                Text("\(mmText(cost["mm"].double)) · \(AdmTheme.won(cost["cost"].int))").font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(C.soft).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .modifier(Split(first: i == 0))
    }

    /// 되풀이되는 칸 사이 선(카드로 감싸지 않는다)
    private struct Split: ViewModifier {
        let first: Bool
        func body(content: Content) -> some View { content.padding(.top, first ? 0 : 12).overlay(alignment: .top) { if !first { Rectangle().fill(C.line).frame(height: 1) } } }
    }

    private func percent(_ v: String, unit: String = "%", _ save: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 0) {
            AutoField(value: v, placeholder: "0", look: .bare, align: .trailing) { save(Double($0) ?? 0) }
            Text(unit).font(.system(size: 12)).foregroundStyle(C.muted).fixedSize().padding(.trailing, 9)
        }
        .look(.box, focused: false, over: false)
    }

    @ViewBuilder private func total(_ parts: [Double], _ label: String) -> some View {
        let sum = parts.reduce(0, +), ok = abs(sum - 100) < 0.01
        Text("\(label) \(String(format: "%g", sum))%" + (ok ? "" : " · 100%로 맞춰 주세요")).font(.system(size: 12)).monospacedDigit().foregroundStyle(ok ? C.muted : C.danger).frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func sums(_ rows: [(String, Int?, Bool)]) -> some View {
        VStack(spacing: 5) {
            ForEach(rows, id: \.0) { r in
                HStack {
                    Text(r.0).foregroundStyle(C.soft)
                    Spacer()
                    Text(AdmTheme.won(r.1)).fontWeight(.semibold).monospacedDigit().foregroundStyle(r.2 ? C.brandInk : C.ink)
                }
                .font(.system(size: 13))
            }
        }
        .padding(14).background(C.fill, in: rr(12))
    }

    private func field(_ label: String, _ key: String) -> some View {
        Labeled(label: label) { AutoField(value: c[key].str) { m.save([key: $0]) } }
    }

    private func select(_ label: String, _ key: String, _ options: [(key: String, label: String)]) -> some View {
        Labeled(label: label) { SelectBox(options: options, current: c[key].str) { m.save([key: $0]) } }
    }

    private func pair<V: View>(@ViewBuilder _ v: () -> V) -> some View { HStack(alignment: .top, spacing: 8) { v() } }

    private func box<V: View>(_ title: String, add: (() -> Void)? = nil, @ViewBuilder _ content: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(C.ink)
                Spacer()
                if let add { IconButton(icon: "AdmPlus", help: "추가", size: 14, box: 28, tint: C.soft, glass: true, action: add) }
            }
            .frame(height: 28)
            content()
        }
        .padding(.vertical, 18).overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1) }
    }
}

/// 문서 — 새로 그려도 보던 자리를 지킨다
struct PDFPane: NSViewRepresentable {
    let doc: PDFDocument?
    let theme: Palette

    func makeNSView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.pageBreakMargins = NSEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
        v.setAccessibilityLabel("계약서 문서")
        return v
    }

    func updateNSView(_ v: PDFView, context: Context) {
        v.backgroundColor = theme.kind == .plain ? NSColor(admHex: 0xF4F4F6) : theme.dark ? NSColor.black.withAlphaComponent(0.18) : theme.nsInk.withAlphaComponent(0.05)
        guard let doc, v.document !== doc else { return }
        let first = v.document == nil
        let scroll = v.subviews.compactMap { $0 as? NSScrollView }.first
        let at = scroll?.contentView.bounds.origin
        v.document = doc
        if first {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                v.autoScales = true
                v.layoutDocumentView()
                if let p = doc.page(at: 0) { v.go(to: PDFDestination(page: p, at: NSPoint(x: 0, y: p.bounds(for: v.displayBox).maxY + 10))) }
            }
        } else if let scroll, let at {
            v.layoutDocumentView()
            scroll.contentView.scroll(to: at)
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }
}
