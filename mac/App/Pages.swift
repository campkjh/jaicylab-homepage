import SwiftUI

// 대시보드 · 프로젝트 · 견적함 · 자주쓰는말 · 설정

/// 프로젝트 이름 밑에 적는 폴더 이름 — 이름이 같으면 두 번 적지 않는다
func folderName(_ p: AdmJSON) -> String? {
    guard let name = p["client_name"].text else { return "미지정" }
    return name == p["name"].str ? nil : name
}

/// 서버 답 하나를 들고 있는 화면 자료
@MainActor
@Observable
final class Feed {
    let path: String
    var j = AdmJSON(nil)
    private var busy = 0
    init(_ path: String) { self.path = path }
    var ready: Bool { j.exists }
    var sending: Bool { busy > 0 }

    func load() async {
        do {
            let now = try await API.call("GET", path)
            guard busy == 0 else { return }
            withAnimation(ready ? .easeOut(duration: 0.18) : nil) { j = now }
        } catch { Desk.shared.handle(error, quiet: ready) }
    }

    /// 보내고 다시 받는다
    func send(_ method: String, _ path: String, _ body: [String: Any]? = nil, then: (() -> Void)? = nil) {
        busy += 1
        Task {
            do { try await API.call(method, path, body); then?() } catch { Desk.shared.handle(error) }
            busy -= 1
            if busy == 0 { await load() }
        }
    }
}

struct Bar: View {
    let value: Int
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(C.press)
                Capsule().fill(C.brand).frame(width: g.size.width * CGFloat(min(100, max(0, value))) / 100)
            }
        }
        .frame(height: 6).animation(.easeOut(duration: 0.4), value: value)
    }
}

enum ProjectState {
    static let all: [(key: String, label: String)] = [("planning", "기획"), ("in_progress", "진행중"), ("review", "검수"), ("done", "완료"), ("paused", "보류")]
    static func chip(_ s: String) -> Chip {
        Chip(text: all.first { $0.key == s }?.label ?? s, tone: ["in_progress": "green", "review": "amber", "done": "blue"][s] ?? "gray")
    }
}

// MARK: - 대시보드

struct HomePage: View {
    @Environment(Desk.self) private var desk
    @State private var feed = Feed("dashboard")
    private let months = Months.shared
    private var week: [String] { let first = Day.add(Day.today, -Day.weekday(Day.today)); return (0..<7).map { Day.add(first, $0) } }

    var body: some View {
        Board(title: "대시보드") {} rail: {} main: {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    weekBar
                    if feed.ready {
                        numbers.padding(.top, 26)
                        HStack(alignment: .top, spacing: 36) {
                            tasks.frame(maxWidth: .infinity)
                            projects.frame(maxWidth: .infinity)
                        }
                        .padding(.top, 34)
                    } else { Loading() }
                }
                .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 32)
            }
        }
        .live(["projects", "project_tasks", "clients"]) { await feed.load() }
        .live(["schedule_events", "event_categories"]) { for ym in Set(week.map { String($0.prefix(7)) }) { await months.refresh(ym) } }
    }

    private var weekBar: some View {
        HStack(spacing: 0) {
            ForEach(Array(week.enumerated()), id: \.element) { i, d in
                let n = months.day(d).events.count, now = d == Day.today
                Button { desk.openDay = d; desk.page = .schedule } label: {
                    VStack(spacing: 5) {
                        Text(Day.names[i]).font(.system(size: 12.5, weight: .medium)).foregroundStyle(i == 0 ? C.red : i == 6 ? C.sat : C.muted)
                        Text("\(Int(d.suffix(2)) ?? 0)").font(.system(size: 18, weight: .semibold)).monospacedDigit().foregroundStyle(C.ink)
                        Text(n > 0 ? "\(n)건" : " ").font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(C.brandInk)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                .buttonStyle(RowStyle(on: now, radius: 12))
            }
        }
        .padding(.bottom, 16)
        .overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1) }
    }

    private var numbers: some View {
        let s = feed.j["stats"]
        var all: [(String, Int, String, Page)] = [
            ("진행 중 프로젝트", s["active_projects"].int ?? 0, "개", .projects), ("남은 할 일", s["open_tasks"].int ?? 0, "개", .projects),
            ("오늘까지 마감", s["due_tasks"].int ?? 0, "개", .projects), ("클라이언트", s["total_clients"].int ?? 0, "곳", .accounts),
        ]
        for p in months.leave?.people ?? [] { all.append(("\(p.name) 휴가", p.left, "/ \(p.total)", .schedule)) }
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .leading), count: 3), alignment: .leading, spacing: 8) {
            ForEach(all, id: \.0) { label, n, unit, page in
                Button { if page == .schedule { desk.openLeave = true }; desk.page = page } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(label).font(.system(size: 13, weight: .medium)).foregroundStyle(C.soft)
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text("\(n)").font(.system(size: 23, weight: .bold)).monospacedDigit().foregroundStyle(n < 0 ? C.danger : C.ink).contentTransition(.numericText())
                            Text(unit).font(.system(size: 14, weight: .semibold)).monospacedDigit().foregroundStyle(C.muted)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 10)
                }
                .buttonStyle(RowStyle(radius: 12))
            }
        }
        .padding(.horizontal, -12)
    }

    private func head(_ title: String, _ n: Int) -> some View {
        HStack(spacing: 6) {
            Text(title).foregroundStyle(C.ink)
            Text("\(n)").monospacedDigit().foregroundStyle(C.muted)
        }
        .font(.system(size: 16, weight: .semibold)).padding(.bottom, 8)
    }

    private var tasks: some View {
        let all = feed.j["tasks"].array
        return VStack(alignment: .leading, spacing: 0) {
            head("할 일", all.count)
            if all.isEmpty { Empty(text: "할 일이 없어요") }
            ForEach(Array(all.enumerated()), id: \.element.id) { n, t in
                HStack(spacing: 10) {
                    IconButton(icon: "AdmCircle", help: "완료", size: 19, box: 28, overTint: C.brand) { feed.send("POST", "tasks/\(t.id)/toggle") }
                    Button { desk.openProject = t["project_id"].int; desk.page = .projects } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t["title"].str).cellText()
                            Text(t["project_name"].str).font(.system(size: 12.5)).foregroundStyle(C.muted).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    due(t["due_date"].text)
                }
                .frame(height: 54).overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1).opacity(0.7) }
                .modifier(Rise(order: n))
            }
        }
    }

    @ViewBuilder private func due(_ d: String?) -> some View {
        if let d {
            let n = Day.diff(Day.today, d)
            Text(n < 0 ? "\(-n)일 지남" : n == 0 ? "오늘" : n == 1 ? "내일" : "\(n)일 남음").font(.system(size: 12.5, weight: .medium)).monospacedDigit()
                .foregroundStyle(n < 0 ? C.danger : n == 0 ? C.brandInk : n == 1 ? C.soft : C.muted).fixedSize()
        }
    }

    private var projects: some View {
        let all = feed.j["projects"].array
        return VStack(alignment: .leading, spacing: 0) {
            head("진행 중 프로젝트", all.count)
            if all.isEmpty { Empty(text: "진행 중인 프로젝트가 없어요") }
            ForEach(Array(all.enumerated()), id: \.element.id) { n, p in
                Button { desk.openProject = p.id; desk.page = .projects } label: {
                    HStack(spacing: 12) {
                        Avatar(name: p["name"].str, url: p["icon"].text)
                        TwoLine(title: p["name"].str, sub: folderName(p)).frame(maxWidth: .infinity, alignment: .leading)
                        ProjectState.chip(p["status"].str)
                        Bar(value: p["progress"].int ?? 0).frame(width: 116)
                        Text("\(p["progress"].int ?? 0)%").font(.system(size: 12.5, weight: .medium)).monospacedDigit().foregroundStyle(C.muted).frame(width: 36, alignment: .trailing)
                    }
                    .padding(.horizontal, 10).frame(height: 54)
                }
                .buttonStyle(RowStyle(radius: 12)).padding(.horizontal, -10)
                .overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1).opacity(0.7) }
                .modifier(Rise(order: n))
            }
        }
    }
}

// MARK: - 프로젝트

struct ProjectsPage: View {
    @Environment(Desk.self) private var desk
    @State private var feed = Feed("projects")
    @State private var tab = "all"
    @State private var client = "all"
    @State private var query = ""
    /// 열린 상세: 번호 · "new"
    @State private var open: String?
    @State private var jump: Int?

    private var clients: [(key: String, label: String)] { [("0", "미지정")] + feed.j["clients"].array.map { ("\($0.id)", $0["name"].str) } }

    var body: some View {
        let all = feed.j["projects"].array, q = query.trimmingCharacters(in: .whitespaces)
        let rows = all.filter { p in
            (tab == "all" || p["status"].str == tab) && (client == "all" || "\(p["client_id"].int ?? 0)" == client)
                && (q.isEmpty || "\(p["name"].str) \(p["client_name"].str)".localizedCaseInsensitiveContains(q))
        }
        Board(title: "프로젝트", tabs: [TabItem(id: "all", label: "전체")] + ProjectState.all.map { TabItem(id: $0.key, label: $0.label) }, tab: tab, pick: { tab = $0 }, open: open, close: close) {
            Button("새 프로젝트") { open = "new" }.buttonStyle(MainButton())
        } rail: {
            RailGroup(title: "찾기") { SearchBox(placeholder: "이름 · 클라이언트", text: $query) }
            let used = clients.filter { c in all.contains { "\($0["client_id"].int ?? 0)" == c.key } }
            RailGroup(title: "클라이언트") {
                RailRow(label: "전체", count: all.count, on: client == "all") { client = "all" }
                ForEach(used.filter { $0.key != "0" } + used.filter { $0.key == "0" }, id: \.key) { c in
                    RailRow(label: c.label, mark: c.key == "0" ? nil : .init(icon: feed.j["clients"].array.first { "\($0.id)" == c.key }?["icon"].text), count: all.count { "\($0["client_id"].int ?? 0)" == c.key }, on: client == c.key) { client = c.key }
                }
            }
        } main: {
            ListPane(count: rows.count, empty: "프로젝트가 없어요", loading: !feed.ready, jump: jump) {} head: {
                Cell { Text("프로젝트") }
                Cell(width: .pt(84)) { Text("상태") }
                Cell(width: .part(0.24), rank: 2) { Text("진척도") }
                Cell(width: .pt(72), rank: 3, align: .trailing) { Text("할 일") }
                Cell(width: .pt(104), rank: 4, align: .trailing) { Text("마감") }
            } rows: {
                ForEach(Array(rows.enumerated()), id: \.element.id) { n, p in row(p, n) }
            }
        } detail: {
            if open == "new" {
                NewProject(clients: clients, close: close) { id in Task { await feed.load(); open = "\(id)" } }
            } else if let p = all.first(where: { "\($0.id)" == open }) {
                ProjectDetail(p: p, clients: clients, feed: feed, close: close)
            }
        }
        .live(["projects", "project_tasks", "project_notes", "clients"]) { await feed.load() }
        .onChange(of: feed.ready, initial: true) { take() }
        .onChange(of: desk.openProject) { take() }
        .onChange(of: desk.newTick) { open = "new" }
    }

    private func close() { NSApp.keyWindow?.makeFirstResponder(nil); open = nil }
    private func take() {
        guard feed.ready, let id = desk.openProject else { return }
        desk.openProject = nil
        open = "\(id)"
        jump = id
    }

    private func row(_ p: AdmJSON, _ n: Int) -> some View {
        let left = p["tasks"].array.count { !$0["done"].bool }
        return ListRow(on: open == "\(p.id)", order: n, action: { open = open == "\(p.id)" ? nil : "\(p.id)" }) {
            Cell {
                HStack(spacing: 0) {
                    RowAvatar(name: p["name"].str, icon: p["icon"].text)
                    TwoLine(title: p["name"].str, sub: folderName(p))
                }
            }
            Cell(width: .pt(84)) { ProjectState.chip(p["status"].str) }
            Cell(width: .part(0.24), rank: 2) {
                HStack(spacing: 10) {
                    Bar(value: p["progress"].int ?? 0)
                    Text("\(p["progress"].int ?? 0)%").font(.system(size: 12.5, weight: .medium)).monospacedDigit().foregroundStyle(C.muted).frame(width: 36, alignment: .trailing)
                }
            }
            Cell(width: .pt(72), rank: 3, align: .trailing) { Text("\(left)").cellText(.medium, left == 0 ? C.muted : nil).monospacedDigit() }
            Cell(width: .pt(104), rank: 4, align: .trailing) { Text(p["due_date"].text.map(Day.word) ?? "—").cellText(.medium, p["due_date"].text == nil ? C.muted : nil).monospacedDigit() }
        }
        .id(p.id)
        .contextMenu { Button("삭제", role: .destructive) { ProjectDetail.remove(p, feed) { if open == "\(p.id)" { open = nil } } } }
    }
}

private struct NewProject: View {
    let clients: [(key: String, label: String)]
    let close: () -> Void
    let made: (Int) -> Void
    @State private var name = ""
    @State private var icon: String?
    @State private var client = "0"
    @State private var state = "planning"
    @State private var start: String?
    @State private var due: String?
    @State private var note = ""
    @State private var busy = false
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        DetailPane(title: "새 프로젝트", close: close) {} content: {
            MarkField(name: trimmed, icon: icon, pick: { icon = $0 }) { Labeled(label: "이름") { Input(placeholder: "", text: $name, submit: add) } }
            HStack(spacing: 8) {
                Labeled(label: "클라이언트") { SelectBox(options: clients.map { $0.key == "0" ? ("0", "같은 이름으로 만들기") : $0 }, current: client) { client = $0 } }
                Labeled(label: "상태") { SelectBox(options: ProjectState.all, current: state) { state = $0 } }
            }
            HStack(spacing: 8) {
                Labeled(label: "시작일") { DateBox(value: start, placeholder: "없음") { start = $0 } }
                Labeled(label: "마감일") { DateBox(value: due, placeholder: "없음", from: start) { due = $0 } }
            }
            Labeled(label: "설명") { Area(text: $note, lines: 4...10) }
        } foot: { FootButton(label: "추가", disabled: trimmed.isEmpty || busy, action: add) }
    }
    private func add() {
        guard !trimmed.isEmpty, !busy else { return }
        busy = true
        Desk.shared.run({
            // 클라이언트를 안 고르면 서버가 같은 이름의 계정 폴더를 만들어 잇는다
            let body: [String: Any] = ["name": trimmed, "icon": icon ?? "", "client_id": Int(client) ?? 0, "status": state, "description": note, "start_date": start ?? "", "due_date": due ?? ""]
            made(try await API.call("POST", "projects", body)["id"].int ?? 0)
        }, failed: { busy = false })
    }
}

private struct ProjectDetail: View {
    let p: AdmJSON
    let clients: [(key: String, label: String)]
    let feed: Feed
    let close: () -> Void
    @State private var task = ""
    @State private var due: String?
    @State private var note = ""
    @State private var slide: Double?

    private var tasks: [AdmJSON] { p["tasks"].array }

    /// 서버는 모든 칸을 한꺼번에 받는다 — 바꾼 칸만 얹어 보낸다
    private func save(_ key: String, _ value: Any) {
        // 지금 화면 자료에서 읽는다(이어서 다른 칸을 고쳐도 방금 값이 빠지지 않게)
        var root = feed.j.raw as? [String: Any] ?? [:]
        guard var all = root["projects"] as? [[String: Any]], let i = all.firstIndex(where: { AdmJSON($0)["id"].int == p.id }) else { return }
        all[i][key] = value
        if key == "client_id", let id = value as? Int { all[i]["client_name"] = id == 0 ? NSNull() : clients.first { $0.key == "\(id)" }?.label as Any }
        root["projects"] = all
        feed.j = AdmJSON(root)
        let n = AdmJSON(all[i])
        feed.send("PATCH", "projects/\(p.id)", ["name": n["name"].str, "client_id": n["client_id"].int ?? 0, "status": n["status"].str, "progress": n["progress"].int ?? 0, "description": n["description"].str, "start_date": n["start_date"].str, "due_date": n["due_date"].str])
    }

    static func remove(_ p: AdmJSON, _ feed: Feed, then: @escaping () -> Void) {
        Desk.shared.confirm("프로젝트를 지울까요?", "\(p["name"].str) · 할 일과 메모도 같이 지워져요.") { then(); feed.send("DELETE", "projects/\(p.id)") }
    }

    var body: some View {
        DetailPane(title: "프로젝트", state: feed.sending ? "저장 중" : nil, close: close) {
            IconButton(icon: "AdmBin", help: "프로젝트 삭제", size: 15, box: 32, tint: C.soft, overTint: C.red, glass: true) { Self.remove(p, feed, then: close) }
        } content: {
            MarkField(name: p["name"].str, icon: p["icon"].text, pick: { feed.send("PATCH", "projects/\(p.id)", ["icon": $0 ?? ""]) }) {
                Labeled(label: "이름") { AutoField(value: p["name"].str) { if !$0.isEmpty { save("name", $0) } } }
            }
            HStack(spacing: 8) {
                Labeled(label: "클라이언트") { SelectBox(options: clients, current: "\(p["client_id"].int ?? 0)") { save("client_id", Int($0) ?? 0) } }
                Labeled(label: "상태") { SelectBox(options: ProjectState.all, current: p["status"].str) { save("status", $0) } }
            }
            HStack(spacing: 8) {
                Labeled(label: "시작일") { DateBox(value: p["start_date"].text, placeholder: "없음") { save("start_date", $0 ?? "") } }
                Labeled(label: "마감일") { DateBox(value: p["due_date"].text, placeholder: "없음") { save("due_date", $0 ?? "") } }
            }
            Labeled(label: "진척도") {
                HStack(spacing: 12) {
                    Slider(value: Binding(get: { slide ?? Double(p["progress"].int ?? 0) }, set: { slide = ($0 / 5).rounded() * 5 }), in: 0...100)
                        // 멈추면 저장(끌기 · 누르기 · 화살표 키 모두)
                        .task(id: slide) {
                            guard let v = slide, (try? await Task.sleep(for: .milliseconds(450))) != nil else { return }
                            if Int(v) == p["progress"].int { slide = nil } else { save("progress", Int(v)) }
                        }
                        .onChange(of: p["progress"].int) { slide = nil }
                    Text("\(Int(slide ?? Double(p["progress"].int ?? 0)))%").font(.system(size: 14, weight: .semibold)).monospacedDigit().foregroundStyle(C.ink).frame(width: 44, alignment: .trailing)
                }
                .frame(height: 28)
            }
            Labeled(label: "설명") { AutoText(value: p["description"].str, minHeight: 84) { save("description", $0) } }
            DetailSection(title: "할 일", count: tasks.count { !$0["done"].bool }) {
                HStack(spacing: 8) {
                    Input(placeholder: "할 일", text: $task, submit: addTask)
                    DateBox(value: due, placeholder: "마감일", compact: true) { due = $0 }.frame(width: 96)
                    Button("추가", action: addTask).buttonStyle(MainButton(height: 44)).disabled(task.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                VStack(spacing: 0) {
                    ForEach(tasks, id: \.id) { t in
                        TaskLine(t: t, toggle: { feed.send("POST", "tasks/\(t.id)/toggle") }, remove: { feed.send("DELETE", "tasks/\(t.id)") })
                    }
                }
            }
            DetailSection(title: "메모", count: p["notes"].array.count) {
                Area(text: $note, placeholder: "메모")
                if !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button("추가", action: addNote).buttonStyle(MainButton()).keyboardShortcut(.return, modifiers: .command).frame(maxWidth: .infinity, alignment: .trailing)
                }
                ForEach(p["notes"].array, id: \.id) { n in NoteCard(n: n) { feed.send("DELETE", "notes/\(n.id)") } }
            }
        } foot: { EmptyView() }
    }

    private func addTask() {
        let t = task.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        feed.send("POST", "projects/\(p.id)/tasks", ["title": t, "due_date": due ?? ""])
        task = ""
        due = nil
    }

    private func addNote() {
        let t = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        feed.send("POST", "projects/\(p.id)/notes", ["body": t])
        note = ""
    }
}

private struct TaskLine: View {
    let t: AdmJSON
    let toggle: () -> Void, remove: () -> Void
    @State private var over = false
    var body: some View {
        let done = t["done"].bool
        HStack(spacing: 6) {
            IconButton(icon: done ? "AdmCheckCircle" : "AdmCircle", help: done ? "완료 취소" : "완료", size: 19, box: 28, tint: done ? C.brand : C.muted, overTint: C.brand, action: toggle)
            Text(t["title"].str).font(.system(size: 14, weight: .medium)).strikethrough(done).foregroundStyle(done ? C.muted : C.ink).lineLimit(1)
            Spacer(minLength: 4)
            if let d = t["due_date"].text { Text(Day.word(d)).font(.system(size: 12.5, weight: .medium)).monospacedDigit().foregroundStyle(!done && d < Day.today ? C.danger : C.muted) }
            if over { IconButton(icon: "AdmBin", help: "삭제", size: 14, box: 26, overTint: C.red, action: remove) }
        }
        .padding(.leading, -4).frame(height: 44).contentShape(Rectangle()).onHover { over = $0 }
        .overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1).opacity(0.7) }
    }
}

private struct NoteCard: View {
    let n: AdmJSON
    let remove: () -> Void
    @State private var over = false
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(n["created_at"].str).font(.system(size: 12)).monospacedDigit().foregroundStyle(C.muted)
                Spacer()
                if over { IconButton(icon: "AdmBin", help: "삭제", size: 13, box: 24, overTint: C.red, action: remove) }
            }
            .frame(height: 24)
            Text(n["body"].str).font(.system(size: 13.5)).lineSpacing(4).foregroundStyle(C.ink).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14).padding(.top, 7).padding(.bottom, 13).background(C.fill, in: rr(12)).onHover { over = $0 }
    }
}

// MARK: - 견적함

struct QuotesPage: View {
    @Environment(Desk.self) private var desk
    @State private var feed = Feed("quotes")
    @State private var tab = "all"
    @State private var step = "all"
    @State private var query = ""
    @State private var open: Int?
    static let states: [(key: String, label: String, tone: String)] = [("new", "신규", "sky"), ("contacted", "연락함", "amber"), ("done", "완료", "green")]
    static let steps: [(key: String, label: String, tone: String)] = [("inquiry", "견적 문의", "gray"), ("requested", "개발 의뢰", "indigo"), ("done", "개발 완료", "green")]
    static func name(_ q: AdmJSON) -> String { q["title"].text ?? q["clinic_name"].text ?? q["contact_name"].text ?? "견적 요청 \(q.id)" }

    var body: some View {
        let all = feed.j["quotes"].array, q = query.trimmingCharacters(in: .whitespaces)
        let rows = all.filter { r in
            (tab == "all" || r["status"].str == tab) && (step == "all" || r["req_status"].str == step)
                && (q.isEmpty || ["title", "clinic_name", "contact_name", "phone", "email", "memo"].map { r[$0].str }.joined(separator: " ").localizedCaseInsensitiveContains(q))
        }
        Board(title: "견적함", tabs: [TabItem(id: "all", label: "전체")] + Self.states.map { s in TabItem(id: s.key, label: s.label, count: s.key == "new" ? all.count { $0["status"].str == "new" } : nil) }, tab: tab, pick: { tab = $0 }, open: open.map(String.init), close: { open = nil }) {} rail: {
            RailGroup(title: "찾기") { SearchBox(placeholder: "이름 · 전화 · 메모", text: $query) }
            RailGroup(title: "단계") {
                RailRow(label: "전체", count: all.count, on: step == "all") { step = "all" }
                ForEach(Self.steps, id: \.key) { s in RailRow(label: s.label, count: all.count { $0["req_status"].str == s.key }, on: step == s.key) { step = s.key } }
            }
        } main: {
            ListPane(count: rows.count, empty: "견적 요청이 없어요", loading: !feed.ready) {} head: {
                Cell { Text("이름") }
                Cell(width: .pt(84)) { Text("상태") }
                Cell(width: .pt(100), rank: 3) { Text("단계") }
                Cell(width: .pt(130), align: .trailing) { Text("합계") }
                Cell(width: .pt(104), rank: 2, align: .trailing) { Text("접수") }
            } rows: {
                ForEach(Array(rows.enumerated()), id: \.element.id) { n, r in row(r, n) }
            }
        } detail: {
            if let r = all.first(where: { $0.id == open }) { QuoteDetail(q: r, canPreview: feed.j["canPreview"].bool, feed: feed) { open = nil } }
        }
        .live(["medinity_quotes"]) { await feed.load() }
    }

    private func row(_ r: AdmJSON, _ n: Int) -> some View {
        let sub = [r["contact_name"], r["phone"], r["email"]].compactMap(\.text).joined(separator: " · ")
        return ListRow(on: open == r.id, order: n, action: { open = open == r.id ? nil : r.id }) {
            Cell { TwoLine(title: Self.name(r), sub: sub.isEmpty ? nil : sub) }
            Cell(width: .pt(84)) { if let s = Self.states.first(where: { $0.key == r["status"].str }) { Chip(text: s.label, tone: s.tone) } }
            Cell(width: .pt(100), rank: 3) { if let s = Self.steps.first(where: { $0.key == r["req_status"].str }) { Chip(text: s.label, tone: s.tone) } }
            Cell(width: .pt(130), align: .trailing) { Text(AdmTheme.won(r["total"].int)).cellText(.semibold).monospacedDigit() }
            Cell(width: .pt(104), rank: 2, align: .trailing) { Text(Day.word(String(r["created_at"].str.prefix(10)))).cellText().monospacedDigit() }
        }
        .contextMenu {
            ForEach(Self.states, id: \.key) { s in Button(s.label) { feed.send("PATCH", "quotes/\(r.id)", ["status": s.key]) } }
            Divider()
            if let p = r["phone"].text { Button("전화번호 복사") { desk.copy(p, "전화번호") } }
        }
    }
}

private struct QuoteDetail: View {
    let q: AdmJSON
    let canPreview: Bool
    let feed: Feed
    let close: () -> Void
    @Environment(Desk.self) private var desk
    private static let dev = [("googleId", "구글 아이디"), ("googlePw", "구글 비번"), ("naverId", "네이버 아이디"), ("naverPw", "네이버 비번"), ("cardNumber", "카드번호"), ("cardExpiry", "유효기간"), ("cardCvc", "CVC"), ("bizNumber", "사업자번호"), ("address", "주소"), ("ceo", "대표자")]

    var body: some View {
        DetailPane(title: "접수 \(q.id)", state: feed.sending ? "저장 중" : nil, close: close) {
            IconButton(icon: "AdmBin", help: "견적 요청 삭제", size: 15, box: 32, tint: C.soft, overTint: C.red, glass: true) {
                desk.confirm("견적 요청을 지울까요?", QuotesPage.name(q)) { close(); feed.send("DELETE", "quotes/\(q.id)") }
            }
        } content: {
            VStack(alignment: .leading, spacing: 4) {
                Text(QuotesPage.name(q)).font(.system(size: 19, weight: .bold)).foregroundStyle(C.ink)
                Text(q["created_at"].str.replacingOccurrences(of: "T", with: " ").prefix(16)).font(.system(size: 13)).monospacedDigit().foregroundStyle(C.muted)
            }
            Cluster(spacing: 4) {
                HStack(spacing: 6) {
                    ForEach(QuotesPage.states, id: \.key) { s in RailRow(label: s.label, on: q["status"].str == s.key) { feed.send("PATCH", "quotes/\(q.id)", ["status": s.key]) } }
                }
            }
            VStack(spacing: 2) {
                if let v = q["contact_name"].text { InfoRow(name: "담당자", value: v) }
                if let v = q["phone"].text { InfoRow(name: "전화", value: v) }
                if let v = q["email"].text { InfoRow(name: "이메일", value: v) }
                if let v = q["reference_url"].text { InfoRow(name: "레퍼런스", value: v) { openLink(v) } }
                InfoRow(name: "공급가", value: AdmTheme.won(q["subtotal"].int))
                InfoRow(name: "합계", value: AdmTheme.won(q["total"].int))
            }
            if let m = q["memo"].text { Text(m).font(.system(size: 13.5)).lineSpacing(4).foregroundStyle(C.ink).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(14).background(C.fill, in: rr(12)) }
            let picks = q["selections"].array
            if !picks.isEmpty {
                DetailSection(title: "고른 항목", count: picks.count) {
                    VStack(spacing: 0) {
                        ForEach(Array(picks.enumerated()), id: \.offset) { _, s in
                            HStack { Text(s["label"].str).foregroundStyle(C.ink); Spacer(); Text(s["price"].int == 0 ? "포함" : AdmTheme.won(s["price"].int)).monospacedDigit().foregroundStyle(C.soft) }
                                .font(.system(size: 14, weight: .medium)).lineLimit(1).frame(height: 40).overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1).opacity(0.7) }
                        }
                    }
                }
            }
            let dev = Self.dev.filter { q["dev"][$0.0].text != nil }
            if !dev.isEmpty { DetailSection(title: "개발 의뢰") { VStack(spacing: 2) { ForEach(dev, id: \.0) { k, label in InfoRow(name: label, value: q["dev"][k].str) } } } }
        } foot: {
            FootButton(label: canPreview ? "홈페이지 미리보기" : "닫기") { if canPreview { NSWorkspace.shared.open(Site.url("/medinity/site/\(q.id)")) } else { close() } }
        }
    }
}

// MARK: - 자주쓰는말

struct PhrasesPage: View {
    @Environment(Desk.self) private var desk
    @State private var feed = Feed("phrases")
    @State private var tab = "phrases"
    @State private var query = ""
    /// 문구 번호 · new · 카톡 카드는 t번호
    @State private var open: String?
    @State private var tray = Tray()
    @State private var aimed = false
    @State private var bar: CGFloat = 44

    var body: some View {
        let q = query.trimmingCharacters(in: .whitespaces), all = feed.j["phrases"].array, talks = feed.j["talks"].array
        let rows = all.filter { q.isEmpty || "\($0["label"].str) \($0["body"].str)".localizedCaseInsensitiveContains(q) }
        let met = talks.filter { t in q.isEmpty || ["name", "who", "summary", "todo"].contains { t[$0].str.localizedCaseInsensitiveContains(q) } }
        Board(title: "자주쓰는말", tabs: [TabItem(id: "phrases", label: "문구"), TabItem(id: "talks", label: "카톡")], tab: tab, pick: go, railed: false, open: open, close: close) {
            Button("새 문구") { go("phrases"); open = "new" }.buttonStyle(MainButton())
        } rail: {} main: {
            ZStack(alignment: .bottom) {
                Group {
                    if tab == "talks" {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack { CountText(count: met.count); Spacer(minLength: 8); search }.frame(height: 44)
                                if !feed.ready { Loading() } else if met.isEmpty { Empty(text: "정리한 대화가 없어요") } else {
                                    TalkCards(talks: met, now: talk, pick: { id in open = open == "t\(id)" ? nil : "t\(id)" }, remove: removeTalk)
                                }
                            }
                            .padding(.horizontal, 24).padding(.top, 14).padding(.bottom, bar + 86)
                        }
                    } else { list(rows) }
                }
                .mask { VStack(spacing: 0) { Rectangle(); LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 52); Color.clear.frame(height: bar + 6) } }
                AskBar(hint: "카톡 대화를 붙여 넣거나 내보낸 파일을 넣으세요", tray: tray, send: read).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in withAnimation(.easeOut(duration: 0.2)) { bar = h } }
                    .padding(.horizontal, 24).padding(.bottom, 18)
            }
        } detail: {
            if open == "new" { NewPhrase(feed: feed, close: close) } else if let p = all.first(where: { "\($0.id)" == open }) { detail(p) } else if let t = talks.first(where: { $0.id == talk }) {
                TalkDetail(t: t, feed: feed, close: close) { removeTalk(t) }
            }
        }
        .onDrop(of: [.image, .fileURL], isTargeted: $aimed) { tray.take($0) }
        .overlay { if aimed { rr(20).strokeBorder(C.brand, lineWidth: 2).padding(.vertical, 1).allowsHitTesting(false) } }
        .live(["quick_phrases", "talk_notes"]) { await feed.load() }
        .onChange(of: desk.newTick) { go("phrases"); open = "new" }
    }

    private var talk: Int? { open.flatMap { $0.hasPrefix("t") ? Int($0.dropFirst()) : nil } }
    private var search: some View { SearchBox(placeholder: "찾기", text: $query).frame(width: 260) }
    private func go(_ id: String) { if tab != id { open = nil }; tab = id }

    private func list(_ rows: [AdmJSON]) -> some View {
        ListPane(count: rows.count, empty: "문구가 없어요", loading: !feed.ready, bottom: bar + 86) { search } head: {
            Cell(width: .part(0.24)) { Text("제목") }
            Cell { Text("내용") }
            Cell(width: .pt(84), align: .trailing) { Text("") }
        } rows: {
            ForEach(Array(rows.enumerated()), id: \.element.id) { n, p in
                ListRow(on: open == "\(p.id)", order: n, action: { open = open == "\(p.id)" ? nil : "\(p.id)" }) {
                    Cell(width: .part(0.24)) { Text(p["label"].text ?? "제목 없음").cellText(.semibold, p["label"].text == nil ? C.muted : nil) }
                    Cell { Text(p["body"].str.trimmingCharacters(in: .whitespacesAndNewlines)).font(.system(size: 13.5)).lineSpacing(2).foregroundStyle(C.soft).lineLimit(2) }
                    Cell(width: .pt(84), align: .trailing) { CopyLink { desk.copy(p["body"].text, "문구") } }
                }
                .contextMenu { Button("복사") { desk.copy(p["body"].text, "문구") }; Button("삭제", role: .destructive) { remove(p) } }
            }
        }
    }

    /// 대화를 보내 카드로 — 같은 방이면 있던 카드에 이어 쓴다
    private func read(_ body: [String: Any]) async throws {
        let j = try await API.call("POST", "talks", body, wait: 90)
        await feed.load()
        query = ""
        tab = "talks"
        open = "t\(j.id)"
        let before = j["before"], name = j["name"].str
        desk.say(before.exists ? "\(name) 카드에 이어 썼어요" : "\(name) 대화를 정리했어요") {
            if before.exists { feed.send("PATCH", "talks/\(j.id)", ["name": before["name"].str, "who": before["who"].str, "summary": before["summary"].str, "todo": before["todo"].str]) } else { open = nil; feed.send("DELETE", "talks/\(j.id)") }
        }
    }
    private func removeTalk(_ t: AdmJSON) { desk.confirm("카드를 지울까요?", "\(t["name"].str) · 되돌릴 수 없어요.") { if talk == t.id { open = nil }; feed.send("DELETE", "talks/\(t.id)") } }

    private func close() { NSApp.keyWindow?.makeFirstResponder(nil); open = nil }
    private func remove(_ p: AdmJSON) { desk.confirm("문구를 지울까요?", p["label"].text) { if open == "\(p.id)" { open = nil }; feed.send("DELETE", "phrases/\(p.id)") } }

    private func detail(_ p: AdmJSON) -> some View {
        func save(_ key: String, _ v: String) {
            let now = feed.j["phrases"].array.first { $0.id == p.id } ?? p
            feed.send("PATCH", "phrases/\(p.id)", ["label": now["label"].str, "body": now["body"].str].merging([key: v]) { _, n in n })
        }
        return DetailPane(title: "문구", state: feed.sending ? "저장 중" : nil, close: close) {
            IconButton(icon: "AdmBin", help: "문구 삭제", size: 15, box: 32, tint: C.soft, overTint: C.red, glass: true) { remove(p) }
        } content: {
            Labeled(label: "제목") { AutoField(value: p["label"].str) { save("label", $0) } }
            Labeled(label: "내용") { AutoText(value: p["body"].str, minHeight: 320) { save("body", $0) } }
        } foot: { FootButton(label: "복사") { desk.copy(p["body"].text, "문구") } }
    }
}

/// 표 안 복사 — 유리를 되풀이하지 않고 옅은 바탕만
private struct CopyLink: View {
    let action: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: action) { Text("복사").font(.system(size: 13, weight: .semibold)).foregroundStyle(C.ink).padding(.horizontal, 12).frame(height: 30).background(over ? C.press : .clear, in: Capsule()).contentShape(Capsule()) }
            .buttonStyle(.plain).onHover { over = $0 }
    }
}

private struct NewPhrase: View {
    let feed: Feed
    let close: () -> Void
    @State private var label = ""
    @State private var text = ""
    var body: some View {
        DetailPane(title: "새 문구", close: close) {} content: {
            Labeled(label: "제목") { Input(placeholder: "", text: $label) }
            Labeled(label: "내용") { Area(text: $text, lines: 14...30) }
        } foot: {
            FootButton(label: "추가", disabled: text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                feed.send("POST", "phrases", ["label": label.trimmingCharacters(in: .whitespaces), "body": text])
                close()
            }
        }
    }
}

// MARK: - 설정

struct SettingsPage: View {
    @Environment(Desk.self) private var desk
    @State private var feed = Feed("settings")
    @State private var members = Feed("/api/admin/members")
    @State private var access = Feed("settings/access")
    @State private var uploading = false
    @AppStorage("settingsTab") private var tab = "profile"

    private var tabs: [TabItem] {
        let all = members.j["members"].array
        return [TabItem(id: "profile", label: "프로필"), TabItem(id: "theme", label: "테마")]
            + (members.j["canApprove"].bool && !all.isEmpty ? [TabItem(id: "team", label: "팀원 승인", count: all.count { $0["status"].str == "pending" })] : [])
            + [TabItem(id: "categories", label: "일정 카테고리"), TabItem(id: "statuses", label: "타임라인 태그"), TabItem(id: "kinds", label: "계정 종류")]
            + (access.ready ? [TabItem(id: "access", label: "접속 기록")] : [])
    }

    var body: some View {
        Board(title: "설정", tabs: tabs, tab: tab, pick: { tab = $0 }) {} rail: {} main: {
            ScrollView {
                Group {
                    if !feed.ready, tab != "theme" { Loading() } else {
                        switch tab {
                        case "theme": ThemePicker()
                        case "team": team
                        case "categories": TagList(path: "settings/categories", key: "name", rows: feed.j["categories"].array, feed: feed, colors: true)
                        case "statuses": TagList(path: "settings/statuses", key: "label", rows: feed.j["statuses"].array, feed: feed, colors: true, done: true)
                        case "kinds": TagList(path: "settings/account-categories", key: "label", rows: feed.j["accountCategories"].array, feed: feed)
                        case "access": log
                        default: profile
                        }
                    }
                }
                .id(tab).transition(.opacity)
                .frame(maxWidth: 960, alignment: .topLeading).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 32)
            }
            .animation(.easeOut(duration: 0.18), value: tab)
        }
        .live(["event_categories", "timeline_statuses", "account_categories", "admin_profiles"]) {
            await feed.load()
            if feed.j["owner"].bool { await access.load() }
        }
        .live(["admin_members"]) { await members.load() }
    }

    // 프로필
    private var profile: some View {
        let p = feed.j["profile"]
        return VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 18) {
                Button { choosePicture(photo) } label: {
                    Avatar(name: p["name"].str, url: p["avatar_url"].text, size: 76).overlay { if uploading { ProgressView().controlSize(.small) } }.contentShape(Circle())
                }
                .buttonStyle(.plain)
                .dropDestination(for: URL.self) { urls, _ in if let i = urls.first.flatMap({ NSImage(contentsOf: $0) }) { photo(i); return true }; return false }
                VStack(alignment: .leading, spacing: 10) {
                    Text(p["name"].str).font(.system(size: 19, weight: .bold)).foregroundStyle(C.ink)
                    Cluster {
                        HStack(spacing: 8) {
                            Button("사진 바꾸기") { choosePicture(photo) }.buttonStyle(MainButton()).disabled(uploading)
                            if p["avatar_url"].text != nil { Button("사진 지우기") { avatar(nil) }.buttonStyle(MainButton()).disabled(uploading) }
                        }
                    }
                }
            }
            Labeled(label: "직급") { AutoField(value: p["position"].str) { v in feed.send("PATCH", "settings/profile", ["position": v]) { desk.position = v.isEmpty ? nil : v } } }.frame(width: 320)
            Text("제이씨랩 \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")").font(.system(size: 12.5)).monospacedDigit().foregroundStyle(C.muted)
        }
    }

    private func photo(_ i: NSImage) {
        uploading = true
        desk.run({
            let url = try await API.upload(i, folder: "avatar")
            uploading = false
            avatar(url)
        }, failed: { uploading = false })
    }

    private func avatar(_ url: String?) { feed.send("PATCH", "settings/profile", ["avatar_url": url ?? ""]) { desk.avatar = url } }

    // 팀원
    private var team: some View {
        VStack(spacing: 0) {
            ForEach(Array(members.j["members"].array.enumerated()), id: \.element.id) { n, m in
                let state = m["status"].str
                HStack(spacing: 8) {
                    Avatar(name: m["name"].str).padding(.trailing, 4)
                    TwoLine(title: m["name"].str, sub: [["password": "아이디", "apple": "Apple", "kakao": "카카오"][m["provider"].str], m["loginId"].text, m["createdAt"].text.map { "신청 \(Clock.full($0))" }].compactMap { $0 }.joined(separator: " · "))
                    Chip(text: state == "pending" ? "승인 대기" : state == "approved" ? "승인됨" : "거절됨", tone: state == "pending" ? "amber" : state == "approved" ? "green" : "gray").padding(.leading, 8)
                    Spacer()
                    if state != "approved" { Button("승인") { decide(m, "approve") }.buttonStyle(MainButton()) }
                    if state == "pending" { Button("거절") { decide(m, "reject") }.buttonStyle(MainButton()) }
                    if state == "approved" { Button("승인 취소") { desk.confirm("승인을 취소할까요?", "\(m["name"].str) · 바로 로그아웃돼요.", yes: "승인 취소") { decide(m, "reject") } }.buttonStyle(MainButton()) }
                    IconButton(icon: "AdmBin", help: "삭제", box: 32, overTint: C.red) { desk.confirm("팀원을 지울까요?", "\(m["name"].str) · 바로 로그아웃돼요.") { decide(m, "remove") } }
                }
                .frame(height: 62).overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1).opacity(0.7) }
                .modifier(Rise(order: n))
            }
        }
    }

    private func decide(_ m: AdmJSON, _ action: String) { members.send("POST", "/api/admin/members/\(m.id)", ["action": action]) }

    // 접속 기록(대표만)
    private var log: some View {
        let people = access.j["summary"].array, days = access.j["days"].array
        return VStack(alignment: .leading, spacing: 34) {
            VStack(spacing: 0) {
                line(["이름", "오늘", "7일", "30일", "마지막"], head: true)
                ForEach(people, id: \.["name"].str) { u in
                    line([u["name"].str, Clock.span(u["today_sec"].int ?? 0), Clock.span(u["week_sec"].int ?? 0), Clock.span(u["month_sec"].int ?? 0), u["last_at"].text.map(Clock.full) ?? "—"])
                }
            }
            if !days.isEmpty {
                VStack(spacing: 0) {
                    line(["이름", "날짜", "접속 시간", "첫 접속", "마지막", "횟수"], head: true)
                    ForEach(Array(days.prefix(60).enumerated()), id: \.offset) { _, d in
                        line([d["name"].str, "\(Day.short(d["day"].str)) (\(Day.names[Day.weekday(d["day"].str)]))", Clock.span(d["seconds"].int ?? 0), Clock.time(d["first_at"].str), Clock.time(d["last_at"].str), "\(d["sessions"].int ?? 0)"])
                    }
                }
            }
        }
    }

    private func line(_ v: [String], head: Bool = false) -> some View {
        HStack(spacing: 8) {
            ForEach(Array(v.enumerated()), id: \.offset) { n, s in
                Text(s).foregroundStyle(head ? C.muted : n == 0 ? C.ink : C.soft).fontWeight(head ? .medium : n == 0 ? .semibold : .medium).frame(maxWidth: .infinity, alignment: n == 0 ? .leading : .trailing)
            }
        }
        .font(.system(size: head ? 12.5 : 14)).monospacedDigit().lineLimit(1).frame(height: head ? 40 : 48)
        .overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1).opacity(head ? 1 : 0.7) }
    }
}

/// 테마 고르기 — 기본 · 계절 장면 · 그림
private struct ThemePicker: View {
    private let themes = Themes.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 34) {
            group("기본 · 계절 장면", Palette.all.filter { $0.kind != .picture }, 4, 1.6)
            group("그림", Palette.all.filter { $0.kind == .picture }, 5, 0.8)
        }
    }

    private func group(_ title: String, _ all: [Palette], _ cols: Int, _ ratio: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(C.ink)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: cols), spacing: 14) {
                ForEach(all) { t in card(t, ratio) }
            }
        }
    }

    private func card(_ t: Palette, _ ratio: CGFloat) -> some View {
        let on = themes.now == t
        return Button { withAnimation(.easeOut(duration: 0.3)) { themes.now = t } } label: {
            Color.clear.aspectRatio(ratio, contentMode: .fit)
                .overlay { Preview(t: t) }
                .overlay(alignment: t.kind == .picture ? .bottomLeading : .topLeading) {
                    HStack(spacing: 5) {
                        if on { Icon("AdmCheck", 12) }
                        Text(t.name)
                    }
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(C.hex(0x22262E)).padding(.horizontal, 11).frame(height: 28).background(.white.opacity(0.9), in: Capsule()).padding(10)
                }
                .clipShape(rr(20))
                .overlay(rr(20).strokeBorder(on ? C.brand : C.line, lineWidth: on ? 3 : 1))
                .contentShape(rr(20))
        }
        .buttonStyle(.plain).accessibilityLabel(t.name).accessibilityAddTraits(on ? .isSelected : [])
    }

    private struct Preview: View {
        let t: Palette
        var body: some View {
            GeometryReader { g in
                switch t.kind {
                case .plain:
                    C.hex(0xF1F1F4).overlay(alignment: .bottomTrailing) { rr(10).fill(.white).frame(width: g.size.width * 0.72, height: g.size.height * 0.66).padding([.bottom, .trailing], 10) }
                case .season:
                    ZStack(alignment: .bottom) {
                        t.canvas
                        LinearGradient(colors: t.glows.prefix(1).map(\.color) + [.clear], startPoint: .topTrailing, endPoint: .bottomLeading)
                        Scenery(theme: t.id, still: true).frame(height: 170).scaleEffect(0.6, anchor: .bottom).frame(height: g.size.height, alignment: .bottom)
                    }
                case .picture:
                    if let i = Themes.art("theme/\(t.id).jpg") { Image(nsImage: i).resizable().scaledToFill().frame(width: g.size.width, height: g.size.height).clipped() }
                }
            }
            .allowsHitTesting(false)
        }
    }
}

/// 이름 + 색 목록(카테고리 · 태그 · 종류)
private struct TagList: View {
    let path: String, key: String
    let rows: [AdmJSON]
    let feed: Feed
    var colors = false
    var done = false
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Input(placeholder: "이름", text: $name, submit: add).frame(width: 280)
                Button("추가", action: add).buttonStyle(MainButton(height: 44)).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.bottom, 14)
            ForEach(rows, id: \.id) { r in
                TagRow(r: r, key: key, colors: colors, done: done, first: r.id == rows.first?.id, last: r.id == rows.last?.id, save: { feed.send("PATCH", "\(path)/\(r.id)", $0) }, move: { feed.send("POST", "\(path)/\(r.id)/move", ["dir": $0]) }) {
                    let n = r["usage"].int ?? 0
                    Desk.shared.confirm("‘\(r[key].str)’ 지울까요?", n > 0 ? "쓰고 있는 \(n)건은 남고 미지정이 돼요." : nil) { feed.send("DELETE", "\(path)/\(r.id)") }
                }
            }
        }
    }

    private func add() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        feed.send("POST", path, [key: n, "color": Tone.choices[rows.count % Tone.choices.count].key])
        name = ""
    }
}

private struct TagRow: View {
    let r: AdmJSON
    let key: String
    let colors: Bool, done: Bool, first: Bool, last: Bool
    let save: ([String: Any]) -> Void
    let move: (String) -> Void
    let remove: () -> Void
    @State private var over = false

    private func body(_ edit: [String: Any]) -> [String: Any] {
        var b: [String: Any] = [key: r[key].str]
        if colors { b["color"] = r["color"].str }
        if done { b["is_done"] = r["is_done"].bool }
        return b.merging(edit) { _, n in n }
    }

    var body: some View {
        HStack(spacing: 10) {
            if colors {
                MenuButton(items: { Tone.choices.map { c in Item(title: c.label, swatch: Tone.of(c.key).dot, on: r["color"].str == c.key) { save(body(["color": c.key])) } } }) {
                    rr(8).fill(Tone.of(r["color"].str).dot).frame(width: 24, height: 24)
                }
                .help("색")
            }
            AutoField(value: r[key].str) { if !$0.isEmpty { save(body([key: $0])) } }.frame(width: 260)
            if done {
                Toggle("완료", isOn: Binding(get: { r["is_done"].bool }, set: { save(body(["is_done": $0])) })).toggleStyle(.switch).controlSize(.small).font(.system(size: 13, weight: .medium)).foregroundStyle(C.soft)
            }
            Spacer()
            Text("\(r["usage"].int ?? 0)건").font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(C.muted).padding(.trailing, 6)
            HStack(spacing: 2) {
                IconButton(icon: "AdmArrowUp", help: "위로", size: 18, box: 28) { move("up") }.disabled(first).opacity(first ? 0.3 : 1)
                IconButton(icon: "AdmArrowDown", help: "아래로", size: 18, box: 28) { move("down") }.disabled(last).opacity(last ? 0.3 : 1)
                IconButton(icon: "AdmBin", help: "삭제", size: 14, box: 28, overTint: C.red, action: remove)
            }
            .opacity(over ? 1 : 0.45)
        }
        .frame(height: 54).contentShape(Rectangle()).onHover { over = $0 }
        .overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1).opacity(0.7) }
    }
}

/// 서버 시각(ISO) → 서울 시간 글자
enum Clock {
    private static func parse(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s) ?? ISO8601DateFormatter().date(from: s)
    }
    private static func text(_ s: String, _ format: String) -> String {
        guard let d = parse(s) else { return s }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.timeZone = TimeZone(identifier: "Asia/Seoul")
        f.dateFormat = format
        return f.string(from: d)
    }
    static func full(_ s: String) -> String { text(s, "M.d HH:mm") }
    static func time(_ s: String) -> String { text(s, "HH:mm") }
    static func span(_ sec: Int) -> String {
        if sec < 60 { return sec <= 0 ? "0분" : "1분 미만" }
        let h = sec / 3600, m = Int((Double(sec % 3600) / 60).rounded())
        return h > 0 && m > 0 ? "\(h)시간 \(m)분" : h > 0 ? "\(h)시간" : "\(m)분"
    }
}
