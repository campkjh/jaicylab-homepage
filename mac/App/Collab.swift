import AppKit
import SwiftUI

// 협업 — 밖에 전달하는 계정 · 폴더별 캘린더 · 진행 보고 · 인수인계(웹 components/admin/Collab.tsx 와 같은 길 /api/admin/collab)

private let root = "/api/admin/collab/"

extension CollabLook {
    @MainActor static var mac: CollabLook {
        CollabLook(ink: C.ink, soft: C.soft, muted: C.muted, line: C.line, fill: C.brandSoft, mark: C.press, red: C.red, blue: C.sat, font: { .system(size: $0, weight: $1) })
    }
}

struct CollabPage: View {
    enum Tab: String { case people, calendar, reports, handover }
    struct Given: Equatable { let id: String, password: String }

    @Environment(Desk.self) private var desk
    @State private var home = Feed(root + "home")
    @State private var tab = Tab.people
    @State private var folder = 0
    @State private var ym = String(Day.today.prefix(7))
    /// 지금 칸의 자료와 그것이 어느 칸 · 폴더 · 달 것인지
    @State private var data = AdmJSON(nil)
    @State private var shown = ""
    /// 열린 상세: 번호 · "new"(보고는 요청) · "new-날짜"
    @State private var open: String?
    @State private var given: Given?
    /// 고치는 중인 인수인계 글
    @State private var draft: String?
    @State private var busy = false

    private var people: [AdmJSON] { home.j["partners"].array }
    private var clients: [AdmJSON] { home.j["clients"].array }
    private var owner: Bool { home.j["me"]["owner"].bool }
    private var path: String {
        switch tab {
        case .people: ""
        case .calendar: "calendar?client=\(folder)&ym=\(ym)"
        case .reports: "reports?client=\(folder)"
        case .handover: "handover?client=\(folder)"
        }
    }
    private var ready: Bool { shown == path }

    var body: some View {
        Board(title: "협업", tabs: [("people", "전달한 계정"), ("calendar", "캘린더"), ("reports", "진행 보고"), ("handover", "인수인계")].map { TabItem(id: $0.0, label: $0.1) }, tab: tab.rawValue,
              pick: { t in leaveDraft { close(); tab = Tab(rawValue: t) ?? .people } }, railed: tab != .people, open: open, close: close) {
            buttons
        } rail: {
            RailGroup(title: "폴더") {
                ForEach(clients, id: \.id) { c in
                    RailRow(label: c["name"].str, mark: .init(icon: c["icon"].text), on: folder == c.id) { leaveDraft { close(); folder = c.id } }
                }
            }
        } main: {
            switch tab {
            case .people: peopleList
            case .calendar: calendar
            case .reports: reports
            case .handover: handover
            }
        } detail: { detail }
        .live(["partners", "clients"]) { await home.load() }
        .onChange(of: home.ready, initial: true) { if folder == 0 { folder = people.lazy.compactMap { CollabInfo.folders(of: $0).first }.first ?? clients.first?.id ?? 0 } }
        .task(id: "\(path) \(desk.stamp(["collab_events", "collab_reports", "collab_handover"]))") { await load() }
        .onChange(of: desk.newTick) { add() }
    }

    private func close() { NSApp.keyWindow?.makeFirstResponder(nil); open = nil; given = nil }

    private func load() async {
        let want = path
        guard tab != .people, folder > 0 else { return }
        do {
            let now = try await API.call("GET", root + want)
            guard want == path else { return }
            data = now
            shown = want
        } catch { desk.handle(error, quiet: ready) }
    }

    private func send(_ method: String, _ path: String, _ body: [String: Any]? = nil, done: String? = nil) {
        guard !busy else { return }
        busy = true
        Task {
            do {
                try await API.call(method, root + path, body)
                close()
                if let done { desk.say(done) }
                await load()
            } catch { desk.handle(error) }
            busy = false
        }
    }

    /// 고치던 인수인계 글이 있으면 물어보고 옮긴다
    private func leaveDraft(_ go: @escaping () -> Void) {
        guard let draft, draft != data["body"].str else { self.draft = nil; return go() }
        desk.confirm("고치던 글을 버릴까요?", yes: "버리기") { self.draft = nil; go() }
    }

    private func add() {
        switch tab {
        case .people: if owner { given = nil; open = "new" }
        case .calendar: if folder > 0 { open = "new-" + (ym == Day.today.prefix(7) ? Day.today : ym + "-01") }
        case .reports: if CollabInfo.reporters(home.j, folder).isEmpty { desk.say("이 폴더의 진행 보고를 낼 계정이 없어요", bad: true) } else { open = "new" }
        case .handover: break
        }
    }

    @ViewBuilder private var buttons: some View {
        switch tab {
        case .people: if owner { Button("계정 만들기", action: add).buttonStyle(MainButton()) }
        case .calendar: Button("일정 추가", action: add).buttonStyle(MainButton())
        case .reports: Button("보고 요청", action: add).buttonStyle(MainButton())
        case .handover:
            if let text = draft {
                Button("취소") { leaveDraft {} }.buttonStyle(MainButton())
                Button("저장") { save(text) }.buttonStyle(MainButton()).disabled(busy)
            } else if ready {
                if data["body"].text != nil { Button("파일 받기", action: file).buttonStyle(MainButton()) }
                Button("고치기") { draft = data["body"].str }.buttonStyle(MainButton())
            }
        }
    }

    // MARK: 전달한 계정

    private var peopleList: some View {
        ListPane(count: people.count, empty: "전달한 계정이 없어요", loading: !home.ready) {} head: {
            Cell { Text("이름") }
            Cell { Text("볼 수 있는 폴더") }
            Cell(rank: 3) { Text("화면") }
            Cell(width: .pt(150), rank: 2) { Text("마지막 접속") }
        } rows: {
            ForEach(Array(people.enumerated()), id: \.element.id) { n, p in
                let ids = CollabInfo.folders(of: p)
                ListRow(on: open == "\(p.id)", order: n, action: { guard owner else { return }; given = nil; open = open == "\(p.id)" ? nil : "\(p.id)" }) {
                    Cell { TwoLine(title: p["name"].str, sub: p["loginId"].str) }
                    Cell { Text(clients.filter { ids.contains($0.id) }.map { $0["name"].str }.joined(separator: " · ")).cellText() }
                    Cell(rank: 3) { Text(CollabInfo.screens(of: p)).font(.system(size: 12.5)).foregroundStyle(C.muted).lineLimit(2) }
                    Cell(width: .pt(150), rank: 2) { Text(p["active"].bool ? CollabInfo.when(p["lastLoginAt"].text) ?? "아직 없음" : "꺼 둠").cellText(.medium, C.soft).monospacedDigit() }
                }
            }
        }
    }

    // MARK: 캘린더

    private var calendar: some View {
        ScrollView {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    IconButton(icon: "WebBack", help: "지난달", size: 18, box: 32, tint: C.soft, glass: true) { ym = Day.shift(ym: ym, -1) }
                    Text(CollabDay.title(ym)).font(.system(size: 16, weight: .semibold)).monospacedDigit().foregroundStyle(C.ink).frame(minWidth: 104)
                    IconButton(icon: "AdmChevron", help: "다음 달", size: 18, box: 32, tint: C.soft, glass: true) { ym = Day.shift(ym: ym, 1) }
                    Spacer()
                    Button("오늘") { ym = String(Day.today.prefix(7)) }.buttonStyle(MainButton())
                }
                .frame(height: 44)
                CollabMonth(ym: ym, today: Day.today, events: ready ? data["events"].array : [], look: .mac, day: { open = "new-" + $0 }, event: { open = "\($0.id)" })
            }
            .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 32)
        }
    }

    // MARK: 진행 보고

    private var reports: some View {
        let rows = ready ? data["reports"].array : []
        return ListPane(count: rows.count, empty: "진행 보고가 없어요", loading: !ready && folder > 0) {} head: {
            Cell { Text("보고") }
            Cell(width: .pt(190)) { Text("진행") }
            Cell(rank: 2) { Text("한 일") }
        } rows: {
            ForEach(Array(rows.enumerated()), id: \.element.id) { n, r in
                ListRow(on: open == "\(r.id)", order: n, action: { open = open == "\(r.id)" ? nil : "\(r.id)" }) {
                    Cell { TwoLine(title: r["title"].str, sub: CollabInfo.note(r)) }
                    Cell(width: .pt(190)) { state(r) }
                    Cell(rank: 2) { Text(r["done"].text ?? r["message"].str).font(.system(size: 12.5)).foregroundStyle(C.muted).lineLimit(2) }
                }
                .contextMenu { Button("삭제", role: .destructive) { remove("이 보고를 지울까요?", "reports/\(r.id)") } }
            }
        }
    }

    @ViewBuilder private func state(_ r: AdmJSON) -> some View {
        if r["status"].str == "requested" { Chip(text: "기다리는 중", tone: "amber") } else if let n = r["progress"].int {
            HStack(spacing: 10) {
                Bar(value: n)
                Text("\(n)%").font(.system(size: 12.5, weight: .medium)).monospacedDigit().foregroundStyle(C.muted).frame(width: 36, alignment: .trailing)
            }
        } else { Chip(text: "답 옴", tone: "green") }
    }

    private func remove(_ ask: String, _ path: String) { desk.confirm(ask) { send("DELETE", path) } }

    // MARK: 인수인계

    @ViewBuilder private var handover: some View {
        if draft != nil {
            TextEditor(text: Binding(get: { draft ?? "" }, set: { draft = $0 })).font(.system(size: 14)).lineSpacing(5).foregroundStyle(C.ink).scrollContentBackground(.hidden)
                .padding(14).background(rr(14).fill(C.fill)).padding(24).accessibilityLabel("인수인계 글")
        } else if !ready { Loading() } else if let text = data["body"].text {
            GeometryReader { g in
                let room = min(820, g.size.width - 48)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if let t = CollabInfo.when(data["updatedAt"].text) { Text("\(t) 고침").font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(C.muted) }
                        ForEach(Array(CollabText.blocks(text).enumerated()), id: \.offset) { CollabBlock(block: $0.element, room: room, look: .mac) }
                    }
                    .textSelection(.enabled).frame(width: room, alignment: .leading).padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 48)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .id(folder)
            }
        } else { Empty(text: "인수인계 글이 없어요").frame(maxHeight: .infinity, alignment: .top) }
    }

    private func save(_ text: String) {
        busy = true
        desk.run({
            try await API.call("PUT", root + "handover", ["client": folder, "body": text])
            await load()
            draft = nil
            busy = false
            desk.say("저장했어요")
        }, failed: { busy = false })
    }

    private func file() {
        let text = data["body"].str, name = "\(clients.first { $0.id == folder }?["name"].str ?? "") 인수인계.md"
        desk.run {
            #if DEBUG
            if let path = Control.saved() { try Data(text.utf8).write(to: URL(fileURLWithPath: path)); return desk.say("저장했어요") }
            #endif
            let p = NSSavePanel()
            p.nameFieldStringValue = name.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|\n")).joined(separator: " ")
            guard await p.begin() == .OK, let url = p.url else { return }
            try Data(text.utf8).write(to: url)
            desk.say("저장했어요")
        }
    }

    // MARK: 상세

    @ViewBuilder private var detail: some View {
        let id = open ?? ""
        switch tab {
        case .people:
            if id == "new" || people.contains(where: { "\($0.id)" == id }) {
                PartnerForm(it: people.first { "\($0.id)" == id }, clients: clients, given: $given, close: close) { next in
                    await home.load()
                    open = next.map { "\($0)" }
                }
            }
        case .calendar:
            if id.hasPrefix("new-") { EventForm(it: nil, day: String(id.dropFirst(4)), busy: busy, close: close, save: save, remove: {}) } else if let e = data["events"].array.first(where: { "\($0.id)" == id }) {
                EventForm(it: e, day: e["date"].str, busy: busy, close: close, save: save) { remove("이 일정을 지울까요?", "calendar/\(e.id)") }
            }
        case .reports:
            if id == "new" {
                AskForm(people: CollabInfo.reporters(home.j, folder), busy: busy, close: close) { send("POST", "reports", $0.merging(["client": folder]) { a, _ in a }, done: "요청했어요") }
            } else if let r = data["reports"].array.first(where: { "\($0.id)" == id }) { report(r) }
        case .handover: EmptyView()
        }
    }

    private func save(_ id: Int?, _ body: [String: Any]) { send(id == nil ? "POST" : "PATCH", id.map { "calendar/\($0)" } ?? "calendar", body.merging(["client": folder]) { a, _ in a }) }

    private func report(_ r: AdmJSON) -> some View {
        DetailPane(title: r["partnerName"].str, state: CollabInfo.when(r["submittedAt"].text), close: close) {
            IconButton(icon: "AdmBin", help: "삭제", size: 15, box: 32, tint: C.soft, glass: true) { remove("이 보고를 지울까요?", "reports/\(r.id)") }
        } content: {
            Text(r["title"].str).font(.system(size: 20, weight: .bold)).foregroundStyle(C.ink).fixedSize(horizontal: false, vertical: true)
            state(r)
            ForEach(CollabInfo.parts(r), id: \.title) { p in
                DetailSection(title: p.title) { Text(p.text).font(.system(size: 14)).foregroundStyle(C.ink).lineSpacing(5).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
            }
        } foot: {}
    }
}

/// 계정 만들기 · 고치기(정훈만)
private struct PartnerForm: View {
    let it: AdmJSON?
    let clients: [AdmJSON]
    @Binding var given: CollabPage.Given?
    let close: () -> Void
    /// 다시 받고 이 번호를 연다(nil = 닫기)
    let done: (Int?) async -> Void
    @State private var name: String
    @State private var login: String
    @State private var ids: Set<Int>
    @State private var can: [String: Bool]
    @State private var active: Bool
    @State private var busy = false
    private let desk = Desk.shared

    init(it: AdmJSON?, clients: [AdmJSON], given: Binding<CollabPage.Given?>, close: @escaping () -> Void, done: @escaping (Int?) async -> Void) {
        self.it = it
        self.clients = clients
        _given = given
        self.close = close
        self.done = done
        _name = State(initialValue: it?["name"].str ?? "")
        _login = State(initialValue: it?["loginId"].str ?? "")
        _ids = State(initialValue: Set(it.map(CollabInfo.folders) ?? []))
        _can = State(initialValue: it?["can"].object.mapValues(\.bool) ?? CollabInfo.first)
        _active = State(initialValue: it?["active"].bool ?? true)
    }

    var body: some View {
        DetailPane(title: it?["name"].str ?? "계정 만들기", close: close) {
            if it != nil { IconButton(icon: "AdmBin", help: "삭제", size: 15, box: 32, tint: C.soft, glass: true, action: remove) }
        } content: {
            if let given {
                VStack(alignment: .leading, spacing: 10) {
                    Text(CollabInfo.handed(id: given.id, password: given.password)).font(.system(size: 14, weight: .medium)).foregroundStyle(C.ink).lineSpacing(5).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(14).background(rr(14).fill(C.brandSoft))
                    HStack(spacing: 10) {
                        Button("전달할 내용 복사") { desk.copy(CollabInfo.handed(id: given.id, password: given.password), "전달할 내용", secret: true) }.buttonStyle(MainButton())
                        Text("비밀번호는 지금만 보여요").font(.system(size: 12.5)).foregroundStyle(C.muted)
                    }
                }
            }
            Labeled(label: "이름") { Input(placeholder: "", text: $name) }
            Labeled(label: "아이디") {
                if it == nil { Input(placeholder: "영문 · 숫자 4~20자", text: $login) } else { Text(login).font(.system(size: 14, weight: .medium)).foregroundStyle(C.ink).textSelection(.enabled).padding(.horizontal, 14).frame(height: 30) }
            }
            DetailSection(title: "볼 수 있는 폴더") {
                Cluster(spacing: 4) {
                    VStack(spacing: 6) {
                        ForEach(clients, id: \.id) { c in RailRow(label: c["name"].str, mark: .init(icon: c["icon"].text), on: ids.contains(c.id)) { ids.formSymmetricDifference([c.id]) } }
                    }
                }
            }
            DetailSection(title: "볼 수 있는 화면") {
                Cluster(spacing: 4) {
                    VStack(spacing: 6) {
                        ForEach(CollabInfo.screens.filter { $0.key != "secrets" || can["accounts"] == true }, id: \.key) { s in
                            RailRow(label: s.label, on: can[s.key] == true) { can[s.key] = can[s.key] != true; if s.key == "accounts" { can["secrets"] = false } }
                        }
                    }
                }
            }
            if it != nil {
                DetailSection(title: "계정") {
                    HStack(spacing: 8) {
                        Button("새 비밀번호", action: fresh).buttonStyle(MainButton()).disabled(busy)
                        SelectBox(options: [("on", "켜 둠"), ("off", "꺼 둠")], current: active ? "on" : "off", height: 32, size: 13.5) { active = $0 == "on" }.frame(width: 110)
                    }
                }
            }
        } foot: { FootButton(label: it == nil ? "만들기" : "저장", disabled: busy || name.trimmingCharacters(in: .whitespaces).isEmpty || login.isEmpty || ids.isEmpty, action: save) }
    }

    private func work(_ job: @escaping () async throws -> Void) {
        guard !busy else { return }
        busy = true
        Task {
            do { try await job() } catch { desk.handle(error) }
            busy = false
        }
    }

    private func save() {
        let body: [String: Any] = ["loginId": login.trimmingCharacters(in: .whitespaces), "name": name, "clientIds": Array(ids), "can": can, "active": active]
        work {
            if let it {
                try await API.call("PATCH", root + "partners/\(it.id)", body)
                desk.say("저장했어요")
                await done(it.id)
            } else {
                let r = try await API.call("POST", root + "partners", body)
                given = .init(id: r["partner"]["loginId"].str, password: r["password"].str)
                await done(r["partner"]["id"].int)
            }
        }
    }

    private func fresh() {
        guard let it else { return }
        desk.confirm("새 비밀번호를 만들까요?", "지금 비밀번호와 로그인은 바로 끊겨요.", yes: "만들기", danger: false) {
            work { given = .init(id: it["loginId"].str, password: try await API.call("POST", root + "partners/\(it.id)/password")["password"].str) }
        }
    }

    private func remove() {
        guard let it else { return }
        desk.confirm("\(it["name"].str) 계정을 지울까요?") { work { try await API.call("DELETE", root + "partners/\(it.id)"); close(); await done(nil) } }
    }
}

private struct EventForm: View {
    let it: AdmJSON?
    let busy: Bool
    let close: () -> Void
    let save: (Int?, [String: Any]) -> Void
    let remove: () -> Void
    @State private var title: String
    @State private var date: String
    @State private var end: String?
    @State private var time: String?
    @State private var memo: String

    init(it: AdmJSON?, day: String, busy: Bool, close: @escaping () -> Void, save: @escaping (Int?, [String: Any]) -> Void, remove: @escaping () -> Void) {
        self.it = it
        self.busy = busy
        self.close = close
        self.save = save
        self.remove = remove
        _title = State(initialValue: it?["title"].str ?? "")
        _date = State(initialValue: day)
        _end = State(initialValue: it?["endDate"].text)
        _time = State(initialValue: it?["time"].text)
        _memo = State(initialValue: it?["memo"].str ?? "")
    }

    private var empty: Bool { title.trimmingCharacters(in: .whitespaces).isEmpty }
    var body: some View {
        DetailPane(title: it == nil ? "새 일정" : "일정", state: it?["by"].text, close: close) {
            if it != nil { IconButton(icon: "AdmBin", help: "삭제", size: 15, box: 32, tint: C.soft, glass: true, action: remove) }
        } content: {
            Labeled(label: "제목") { Input(placeholder: "", text: $title, submit: go) }
            HStack(spacing: 8) {
                Labeled(label: "시작") { DateBox(value: date, clearable: false, compact: true) { if let d = $0 { date = d; if let e = end, e < d { end = nil } } } }
                Labeled(label: "끝") { DateBox(value: end, placeholder: "없음", from: date, compact: true) { end = $0 } }
                Labeled(label: "시간") { TimeBox(value: time) { time = $0 } }
            }
            Labeled(label: "메모") { Area(text: $memo, lines: 5...14) }
        } foot: { FootButton(label: it == nil ? "추가" : "저장", disabled: busy || empty, action: go) }
    }
    private func go() { if !busy, !empty { save(it?.id, ["title": title, "date": date, "endDate": end ?? "", "time": time ?? "", "memo": memo]) } }
}

/// 보고 요청
private struct AskForm: View {
    let people: [AdmJSON]
    let busy: Bool
    let close: () -> Void
    let save: ([String: Any]) -> Void
    @State private var who = ""
    @State private var kind = "weekly"
    @State private var week = Day.today
    @State private var title = ""
    @State private var due: String?
    @State private var message = ""

    private var to: String { who.isEmpty ? "\(people.first?.id ?? 0)" : who }
    var body: some View {
        DetailPane(title: "보고 요청", close: close) {} content: {
            Labeled(label: "받는 사람") { SelectBox(options: people.map { ("\($0.id)", $0["name"].str) }, current: to) { who = $0 } }
            Labeled(label: "종류") { SelectBox(options: [("weekly", "주간 진행 보고"), ("etc", "다른 요청")], current: kind) { kind = $0 } }
            if kind == "weekly" { Labeled(label: "보고할 주") { DateBox(value: week, clearable: false) { if let d = $0 { week = d } } } } else { Labeled(label: "제목") { Input(placeholder: "", text: $title) } }
            Labeled(label: "언제까지") { DateBox(value: due, placeholder: "없음") { due = $0 } }
            Labeled(label: "전할 말") { Area(text: $message, lines: 4...12) }
        } foot: {
            FootButton(label: "요청하기", disabled: busy || (kind == "etc" && title.trimmingCharacters(in: .whitespaces).isEmpty)) {
                save(["partnerId": Int(to) ?? 0, "kind": kind, "weekStart": week, "title": kind == "etc" ? title : "", "dueDate": due ?? "", "message": message])
            }
        }
    }
}
