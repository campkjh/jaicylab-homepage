import SwiftUI

// 스케줄 — 달이 위아래로 이어지는 달력. 여러 날 일정은 띠. 오른쪽은 평소 타임라인, 누르면 그 자리에 일정·식단이 펼쳐진다.

struct Event: Identifiable, Equatable {
    let id: Int
    var title: String
    var start: String
    var end: String?
    var time: String?
    var category: Int?
    var color: String
    var body: String
    var by: String?
    var stamp: String
    /// 휴가 칸에 저장된 값 — nil = 서버가 제목·카테고리를 보고 저절로 · "이름,이름" = 직접 고름 · "none" = 휴가 아님
    var leave: String?
    /// 휴가 쓰는 사람들(서버가 정한 답)
    var who: [String]
    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0; title = j["title"].str; start = j["event_date"].str; end = j["end_date"].text; time = j["event_time"].text
        category = j["category_id"].int; color = j["color"].text ?? "gray"; body = j["body_html"].str; by = j["updated_by"].text; stamp = j["updated_at"].str; leave = j["leave_of"].text; who = j["leave_who"].array.map(\.str)
    }
}

struct Meal: Identifiable, Equatable {
    let id: Int
    var date: String
    var slot: String
    var title: String
    var memo: String
    var image: String?
    var kcal: Int?
    static let slots: [(key: String, label: String, tone: String)] = [("breakfast", "아침", "amber"), ("lunch", "점심", "green"), ("dinner", "저녁", "indigo"), ("snack", "간식", "pink")]
    var label: String { Self.slots.first { $0.key == slot }?.label ?? "" }
    var tone: String { Self.slots.first { $0.key == slot }?.tone ?? "gray" }
    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0; date = j["meal_date"].str; slot = j["slot"].str; title = j["title"].str; memo = j["memo"].str; image = j["image_url"].text; kcal = j["kcal"].int
    }
}

struct DayTask: Identifiable, Equatable { let id: Int, title: String, done: Bool, project: Int }

struct DayData: Equatable {
    var holiday: String?
    var events: [Event] = []
    var meals: [Meal] = []
    var tasks: [DayTask] = []
}

/// 한 해 휴가 — 한 사람이 12개, 쓴 날만큼 줄어든다(주말 · 공휴일은 안 센다)
struct Leave: Equatable {
    struct Use: Identifiable, Equatable { let id: Int, title: String, start: String, end: String?, days: Int }
    struct Person: Identifiable, Equatable { let name: String, color: String, total: Int, left: Int, uses: [Use]; var id: String { name } }
    let year: Int
    let people: [Person]
    init(_ j: AdmJSON) {
        year = j["year"].int ?? 0
        people = j["people"].array.map { p in
            Person(name: p["name"].str, color: p["color"].str, total: p["total"].int ?? 12, left: p["left"].int ?? 0,
                   uses: p["uses"].array.map { Use(id: $0["id"].int ?? 0, title: $0["title"].str, start: $0["start"].str, end: $0["end"].text, days: $0["days"].int ?? 0) })
        }
    }
}

@MainActor
@Observable
final class Months {
    static let shared = Months()
    static let tables = ["schedule_events", "meal_entries", "event_categories", "project_tasks"]
    var data: [String: [String: DayData]] = [:]
    var leaves: [Int: Leave] = [:]
    /// 올해 휴가
    var leave: Leave? { leaves[Int(Day.today.prefix(4)) ?? 0] }
    private var stale: Set<String> = []
    private var loading: Set<String> = []

    /// 그 달을 (없거나 낡았으면) 받는다
    func need(_ ym: String) async {
        guard data[ym] == nil || stale.contains(ym), !loading.contains(ym) else { return }
        loading.insert(ym)
        stale.remove(ym)
        defer { loading.remove(ym) }
        do {
            let month = try await API.call("GET", "schedule/month?ym=\(ym)")["month"], cells = month["cells"].array, off = Leave(month["leave"])
            let next = Dictionary(cells.map { c in
                (c["date"].str, DayData(holiday: c["holiday"].text, events: c["events"].array.map(Event.init), meals: c["meals"].array.map(Meal.init),
                                        tasks: c["tasks"].array.map { DayTask(id: $0["id"].int ?? 0, title: $0["title"].str, done: $0["done"].bool, project: $0["project_id"].int ?? 0) }))
            }, uniquingKeysWith: { a, _ in a })
            if off.year > 0, leaves[off.year] != off { withAnimation(.easeOut(duration: 0.25)) { leaves[off.year] = off } }
            if data[ym] != next { withAnimation(.easeOut(duration: 0.18)) { data[ym] = next } }
        } catch {
            stale.insert(ym)
            Desk.shared.handle(error, quiet: data[ym] != nil)
        }
    }

    /// 바뀌었다 — 보이는 달은 바로, 나머지는 볼 때
    func refresh(around ym: String) async {
        stale.formUnion(data.keys)
        await withTaskGroup(of: Void.self) { g in for n in -1...1 { let y = Day.shift(ym: ym, n); g.addTask { await self.need(y) } } }
    }

    /// 그 달 하나만 새로
    func refresh(_ ym: String) async { stale.insert(ym); await need(ym) }

    func day(_ d: String) -> DayData { data[String(d.prefix(7))]?[d] ?? DayData() }
    func forget() { data = [:]; stale = []; leaves = [:] }
}

enum Pane: Equatable {
    case day(String), event(Int, fresh: Bool), meal(Meal?, String), leave
}

struct SchedulePage: View {
    @Environment(Desk.self) private var desk
    private let months = Months.shared
    @State private var visible: String? = String(Day.today.prefix(7))
    @State private var pane: Pane?
    @State private var meta = AdmJSON(nil)
    @AppStorage("timelineWidth") private var width = 248.0
    @State private var grab: Double?

    /// 가린 종류(카테고리 번호 · 0 = 식단)
    @State private var off: Set<Int> = []

    private var categories: [(id: Int, name: String, color: String)] { meta["categories"].array.map { ($0["id"].int ?? 0, $0["name"].str, $0["color"].str) } }
    private var year: Int { Int((visible ?? Day.today).prefix(4)) ?? 0 }

    var body: some View {
        Panel {
            GeometryReader { g in
                VStack(spacing: 0) {
                    head
                    HStack(spacing: 0) {
                        VStack(spacing: 0) { chips; calendar }
                        if let pane {
                            side(pane).frame(width: pane == .leave ? min(720, g.size.width * 0.7) : min(isEvent ? 520 : 440, g.size.width * 0.56)).background(C.sheet)
                                .overlay(alignment: .leading) { Rectangle().fill(C.line).frame(width: 1) }
                                .shadow(color: Themes.shared.now.shade, radius: 18, x: -6)
                                .transition(.move(edge: .trailing)).zIndex(2)
                        } else {
                            divider
                            TimelinePanel(meta: meta).frame(width: min(width, g.size.width * 0.4))
                        }
                    }
                }
            }
        }
        .animation(.glide, value: pane != nil)
        .animation(.glide, value: isEvent)
        .animation(.glide, value: pane == .leave)
        .onChange(of: pane, initial: true) { desk.closer = pane == nil ? nil : { NSApp.keyWindow?.makeFirstResponder(nil); pane = nil } }
        .onDisappear { desk.closer = nil }
        .onAppear {
            if let d = desk.openDay { visible = String(d.prefix(7)); pane = .day(d) }
            if desk.openLeave { pane = .leave }
            desk.openDay = nil
            desk.openLeave = false
        }
        .live(["event_categories", "timeline_statuses", "schedule_timelines"]) {
            do { meta = try await API.call("GET", "schedule/meta") } catch { desk.handle(error, quiet: meta.exists) }
        }
        .live(Months.tables) { await months.refresh(around: visible ?? String(Day.today.prefix(7))) }
        .onChange(of: desk.newTick) { create(Day.today, nil) }
    }

    private var isEvent: Bool { if case .event = pane { true } else { false } }

    private var head: some View {
        HeadBar {
            HStack(spacing: 12) {
                // 자리는 늘 '12월' 폭 — 달이 바뀌어도 화살표가 안 움직인다
                Text("2000년 12월").hidden().overlay(alignment: .leading) { Text(title).fixedSize().contentTransition(.numericText()).animation(.easeOut(duration: 0.2), value: visible) }
                    .font(.system(size: 20, weight: .bold)).monospacedDigit().foregroundStyle(C.ink).fixedSize()
                Cluster(spacing: 6) {
                    HStack(spacing: 6) {
                        IconButton(icon: "WebBack", help: "지난달", size: 18, box: 32, tint: C.soft, glass: true) { step(-1) }
                        IconButton(icon: "AdmChevron", help: "다음 달", size: 18, box: 32, tint: C.soft, glass: true) { step(1) }
                    }
                }
            }
        } trailing: {
            Button("오늘") { withAnimation(.easeInOut(duration: 0.35)) { visible = String(Day.today.prefix(7)) } }.buttonStyle(MainButton()).fixedSize()
            Button("식단") { pane = .meal(nil, Day.today) }.buttonStyle(MainButton()).fixedSize()
            Button("새 일정") { create(Day.today, nil) }.buttonStyle(MainButton()).fixedSize()
        }
    }

    /// 종류 가리기 + 남은 휴가
    private var chips: some View {
        HStack(spacing: 10) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(categories, id: \.id) { c in kind(c.id, c.name, c.color) }
                    kind(0, "식단", "green")
                }
            }
            .scrollIndicators(.never)
            Spacer(minLength: 0)
            if let l = months.leaves[year] {
                Button { pane = pane == .leave ? nil : .leave } label: {
                    HStack(spacing: 8) {
                        Text("휴가").foregroundStyle(C.muted)
                        ForEach(l.people) { p in Text("\(p.name) \(Text("\(p.left)").fontWeight(.bold).foregroundStyle(p.left < 0 ? C.danger : C.brandInk))").foregroundStyle(C.ink) }
                    }
                    .font(.system(size: 13, weight: .medium)).monospacedDigit().contentTransition(.numericText())
                }
                .buttonStyle(MainButton()).fixedSize()
            }
        }
        .padding(.leading, 22).padding(.trailing, 14).frame(height: 52)
    }

    private func kind(_ id: Int, _ name: String, _ tone: String) -> some View {
        let t = Tone.of(tone), hidden = off.contains(id)
        return Button { withAnimation(.easeOut(duration: 0.18)) { if hidden { off.remove(id) } else { off.insert(id) } } } label: {
            Text(name).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(t.text).padding(.horizontal, 11).frame(height: 28).background(t.fill, in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(.plain).opacity(hidden ? 0.32 : 1).accessibilityLabel("\(name) \(hidden ? "보이기" : "가리기")")
    }

    private var title: String {
        let p = (visible ?? "").split(separator: "-").compactMap { Int($0) }
        return p.count == 2 ? "\(p[0])년 \(p[1])월" : ""
    }

    private func step(_ n: Int) { withAnimation(.easeInOut(duration: 0.3)) { visible = Day.shift(ym: visible ?? String(Day.today.prefix(7)), n) } }

    private static let range = (-24...36).map { Day.shift(ym: String(Day.today.prefix(7)), $0) }

    private var calendar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(Day.names[i]).font(.system(size: 12.5, weight: .medium)).foregroundStyle(i == 0 ? C.red : i == 6 ? C.sat : C.muted).padding(.leading, 9).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(height: 30)
            Rectangle().fill(C.line).frame(height: 1)
            GeometryReader { g in
                // 한 달 = 한 화면. 넘기면 달마다 멈춘다
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Self.range, id: \.self) { ym in
                            MonthView(ym: ym, height: g.size.height, width: g.size.width, off: off, pane: $pane, create: create).id(ym)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollIndicators(.never)
                .scrollPosition(id: $visible, anchor: .top)
                .background(WheelSteps { step($0) })
                .id(Themes.shared.now.id) // 테마마다 판 높이가 달라 그 달에서 다시 세운다
            }
        }
    }

    private var divider: some View {
        Rectangle().fill(C.line).frame(width: 1).padding(.trailing, 4).contentShape(Rectangle())
            .onHover { $0 ? NSCursor.resizeLeftRight.push() : NSCursor.pop() }
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global).onChanged { v in
                let from = grab ?? width
                grab = from
                width = min(560, max(200, from - v.translation.width))
            }.onEnded { _ in grab = nil })
    }

    @ViewBuilder private func side(_ p: Pane) -> some View {
        Group {
            switch p {
            case .day(let d): DayPane(date: d, pane: $pane, create: create).id(d)
            case .event(let id, let fresh): EventPane(id: id, fresh: fresh, categories: categories, pane: $pane).id(id)
            case .meal(let m, let d): MealPane(meal: m, date: d, pane: $pane).id("\(m?.id ?? 0)-\(d)")
            case .leave: LeavePane(year: year, pane: $pane, take: takeLeave).id("leave")
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// 휴가 쓰기 — 오늘(다른 해를 보고 있으면 그 해 첫 평일)로 그 사람 휴가 일정을 만들고 바로 연다
    private func takeLeave(_ name: String, _ year: Int) {
        desk.run {
            let day = Day.today.hasPrefix("\(year)") ? Day.today : Day.firstWorkday(year)
            let j = try await API.call("POST", "events", ["event_date": day, "title": "\(name) 휴가", "leave_of": name])
            guard let id = j["event"]["id"].int else { return }
            pane = .event(id, fresh: false)
            desk.touch("schedule_events")
        }
    }

    private func create(_ from: String, _ to: String?) {
        desk.run {
            let j = try await API.call("POST", "events", ["event_date": from, "end_date": to ?? ""])
            guard let id = j["event"]["id"].int else { return }
            pane = .event(id, fresh: true)
            desk.touch("schedule_events")
        }
    }
}

// MARK: - 한 달

/// 한 주 안의 띠 한 조각(웹 src/lib/event-span.ts weekLanes 와 같은 자리 규칙)
private struct Band: Identifiable { let event: Event, lane: Int, from: Int, to: Int, head: Bool, tail: Bool; var id: Int { event.id } }

private enum Single: Identifiable {
    case event(Event), meal(Meal), task(DayTask)
    var id: String { switch self { case .event(let e): "e\(e.id)"; case .meal(let m): "m\(m.id)"; case .task(let t): "t\(t.id)" } }
}

private func lanes(_ dates: [String], _ days: [DayData]) -> (bands: [Band], singles: [(day: Int, lane: Int, item: Single)]) {
    var seen: [Int: Event] = [:]
    for d in days { for e in d.events where e.end != nil { seen[e.id] = e } }
    let list = seen.values.sorted { ($0.start, $1.end ?? "", $0.id) < ($1.start, $0.end ?? "", $1.id) }
    var taken: [[Bool]] = []
    func seat(_ a: Int, _ b: Int) -> Int {
        var l = 0
        while l < taken.count, taken[l][a...b].contains(true) { l += 1 }
        if l == taken.count { taken.append(Array(repeating: false, count: 7)) }
        for i in a...b { taken[l][i] = true }
        return l
    }
    let bands = list.map { e -> Band in
        let a = max(0, Day.diff(dates[0], e.start)), b = max(a, min(6, Day.diff(dates[0], e.end ?? e.start)))
        return Band(event: e, lane: seat(a, b), from: a, to: b, head: e.start >= dates[0], tail: (e.end ?? "") <= dates[6])
    }
    var singles: [(day: Int, lane: Int, item: Single)] = []
    for (i, d) in days.enumerated() {
        for s in d.events.filter({ $0.end == nil }).map(Single.event) + d.meals.map(Single.meal) + d.tasks.map(Single.task) { singles.append((i, seat(i, i), s)) }
    }
    return (bands, singles)
}

private struct MonthView: View {
    let ym: String
    let height: CGFloat
    let width: CGFloat
    let off: Set<Int>
    @Binding var pane: Pane?
    let create: (String, String?) -> Void
    private let months = Months.shared
    @State private var aimed: String?
    @State private var range: (String, String)?
    @State private var tapped: (date: String, at: Date)?

    var body: some View {
        let g = Day.grid(ym), cell = width / 7
        VStack(spacing: 0) {
            ForEach(0..<g.weeks, id: \.self) { w in week((0..<7).map { Day.add(g.start, w * 7 + $0) }, cell) }
        }
        .coordinateSpace(name: ym)
        .onDrop(of: [.plainText], delegate: DayDrop(aim: { p in let d = p.map { at($0, cell) }; if aimed != d { aimed = d } }, drop: { t, p in _ = move(t, at(p, cell)) }))
        .frame(width: width, height: height, alignment: .topLeading)
        .task(id: ym) { await months.need(ym) }
    }

    /// 5주든 6주든 한 화면을 꽉 채운다
    private var row: CGFloat { height / CGFloat(Day.grid(ym).weeks) }

    /// 가린 종류를 뺀 하루
    private func shown(_ d: DayData) -> DayData {
        guard !off.isEmpty else { return d }
        var x = d
        x.events.removeAll { off.contains($0.category ?? -1) }
        if off.contains(0) { x.meals = [] }
        return x
    }

    private func week(_ dates: [String], _ cell: CGFloat) -> some View {
        let days = dates.map { shown(months.data[ym]?[$0] ?? DayData()) }
        let seats = lanes(dates, days)
        let room = max(1, Int((row - 31) / 24))
        // 날마다 넘치는 수 — 넘치는 날은 마지막 줄을 'n개 더'에 내준다
        let used = (0..<7).map { i in seats.bands.filter { $0.from <= i && i <= $0.to }.map(\.lane) + seats.singles.filter { $0.day == i }.map(\.lane) }
        let cut = used.map { ($0.max() ?? -1) >= room ? room - 1 : room }
        return ZStack(alignment: .topLeading) {
            HStack(spacing: 0) { ForEach(0..<7, id: \.self) { i in dayCell(dates[i], days[i], i, cell) } }
            ForEach(seats.bands) { b in
                // 띠가 걸친 날 하나라도 자리가 모자라면 그 줄은 'n개 더'로
                if b.lane < (b.from...b.to).map({ cut[$0] }).min()! { band(b, dates, cell) }
            }
            ForEach(seats.singles, id: \.item.id) { s in
                if s.lane < cut[s.day] { chip(s.item, dates[s.day]).frame(width: cell - 9, height: 22).offset(x: CGFloat(s.day) * cell + 4, y: 30 + CGFloat(s.lane) * 24) }
            }
            ForEach(0..<7, id: \.self) { i in
                let hidden = seats.singles.count { $0.day == i && $0.lane >= cut[i] } + seats.bands.count { b in b.from <= i && i <= b.to && b.lane >= (b.from...b.to).map { cut[$0] }.min()! }
                if hidden > 0 {
                    Button { pane = .day(dates[i]) } label: { Text("\(hidden)개 더").font(.system(size: 11.5, weight: .medium)).foregroundStyle(C.muted).padding(.horizontal, 6).frame(height: 20).contentShape(Rectangle()) }
                        .buttonStyle(.plain).offset(x: CGFloat(i) * cell + 4, y: 30 + CGFloat(room - 1) * 24)
                }
            }
        }
        .frame(width: cell * 7, height: row, alignment: .topLeading)
    }

    private func dayCell(_ date: String, _ d: DayData, _ i: Int, _ w: CGFloat) -> some View {
        let inMonth = date.hasPrefix(ym), today = date == Day.today
        let picked = range.map { $0.0 <= date && date <= $0.1 } ?? false
        return DayCell(date: date, holiday: inMonth ? d.holiday : nil, color: today ? C.onBrand : i == 0 || d.holiday != nil ? C.red : i == 6 ? C.sat : C.ink, today: today, dim: !inMonth, aimed: aimed == date || picked, on: pane == .day(date)) { create(date, nil) }
            .frame(width: w, height: row)
            // 누르면 그날 · 두 번 누르면 새 일정 · 끌면 시작일~종료일 띠로 새 일정
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(ym)).onChanged { v in
                guard range != nil || hypot(v.translation.width, v.translation.height) > 8 else { return }
                let to = at(v.location, w)
                range = date <= to ? (date, to) : (to, date)
            }.onEnded { _ in
                if let r = range { range = nil; return create(r.0, r.1 == r.0 ? nil : r.1) }
                if let t = tapped, t.date == date, Date().timeIntervalSince(t.at) < NSEvent.doubleClickInterval { tapped = nil; return create(date, nil) }
                tapped = (date, Date())
                pane = .day(date)
            })
            .contextMenu { Button("일정 추가") { create(date, nil) }; Button("식단 추가") { pane = .meal(nil, date) } }
    }

    private func at(_ p: CGPoint, _ w: CGFloat) -> String {
        let g = Day.grid(ym)
        let r = min(g.weeks - 1, max(0, Int(p.y / row))), c = min(6, max(0, Int(p.x / w)))
        return Day.add(g.start, r * 7 + c)
    }

    /// 끌어 놓기: event:번호:잡은날:시작일 · meal:번호:날짜
    private func move(_ text: String, _ date: String) -> Bool {
        let p = text.split(separator: ":").map(String.init)
        guard p.count >= 3, let id = Int(p[1]), p[2] != date else { return false }
        let to = p[0] == "event" && p.count == 4 ? Day.add(p[3], Day.diff(p[2], date)) : date
        guard ["event", "meal"].contains(p[0]) else { return false }
        Desk.shared.run {
            try await API.call("POST", "\(p[0])s/\(id)/move", ["date": to])
            Desk.shared.touch("schedule_events")
        }
        return true
    }

    @ViewBuilder private func band(_ b: Band, _ dates: [String], _ cell: CGFloat) -> some View {
        let days = b.to - b.from + 1
        let left: CGFloat = b.head ? 4 : 1, right: CGFloat = b.tail ? 5 : 0
        let w = CGFloat(days) * cell - left - right
        let grabbed = GrabX()
        ChipFace(tone: b.event.color, on: isOpen(b.event), shape: UnevenRoundedRectangle(topLeadingRadius: b.head ? 7 : 0, bottomLeadingRadius: b.head ? 7 : 0, bottomTrailingRadius: b.tail ? 7 : 0, topTrailingRadius: b.tail ? 7 : 0, style: .continuous)) {
            Text(b.event.title).lineLimit(1)
            if b.head, let t = b.event.time { Text(t).monospacedDigit().opacity(0.7) }
            Spacer(minLength: 0)
        }
        .frame(width: w, height: 22)
        .onContinuousHover { if case .active(let p) = $0 { grabbed.x = p.x } }
        .onTapGesture { pane = .event(b.event.id, fresh: false) }
        .draggable("event:\(b.event.id):\(dates[min(b.to, b.from + max(0, Int((grabbed.x + left) / cell)))]):\(b.event.start)") { lift(b.event.title, b.event.color) }
        .contextMenu { eventMenu(b.event) }
        .help("\(b.event.title) · \(Day.short(b.event.start)) – \(Day.short(b.event.end ?? b.event.start))")
        .offset(x: CGFloat(b.from) * cell + left, y: 30 + CGFloat(b.lane) * 24)
    }

    private func isOpen(_ e: Event) -> Bool { if case .event(let id, _) = pane { id == e.id } else { false } }

    @ViewBuilder private func chip(_ s: Single, _ date: String) -> some View {
        let r = rr(7)
        switch s {
        case .event(let e):
            ChipFace(tone: e.color, on: isOpen(e), shape: r) {
                // 좁으면 시간을 뺀다
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) { Text(e.title).lineLimit(1); Spacer(minLength: 0); if let t = e.time { Text(t).monospacedDigit().opacity(0.7).fixedSize() } }
                    HStack(spacing: 0) { Text(e.title).lineLimit(1); Spacer(minLength: 0) }
                }
            }
            .onTapGesture { pane = .event(e.id, fresh: false) }
            .draggable("event:\(e.id):\(e.start):\(e.start)") { lift(e.title, e.color) }
            .contextMenu { eventMenu(e) }
        case .meal(let m):
            ChipFace(tone: m.tone, on: pane == .meal(m, m.date), shape: r) {
                if m.image != nil { Picture(url: m.image).frame(width: 14, height: 14).clipShape(RoundedRectangle(cornerRadius: 3)) }
                Text(m.title).lineLimit(1)
                Spacer(minLength: 0)
                Text(m.label).opacity(0.7).fixedSize()
            }
            .onTapGesture { pane = .meal(m, m.date) }
            .draggable("meal:\(m.id):\(m.date)") { lift(m.title, m.tone) }
            .contextMenu { Button("삭제", role: .destructive) { MealPane.remove(m) } }
        case .task(let t):
            HStack(spacing: 5) {
                Icon(t.done ? "AdmCheckCircle" : "AdmCircle", 11).foregroundStyle(t.done ? C.brand : C.muted)
                Text(t.title).strikethrough(t.done).opacity(t.done ? 0.6 : 1).lineLimit(1)
                Spacer(minLength: 0)
            }
            .font(.system(size: 12, weight: .medium)).foregroundStyle(C.soft).padding(.horizontal, 6).frame(maxHeight: .infinity).background(C.band, in: r).overlay(r.strokeBorder(C.box)).contentShape(r)
            .onTapGesture { Desk.shared.openProject = t.project; Desk.shared.page = .projects }
        }
    }

    private func lift(_ t: String, _ tone: String) -> some View {
        Text(t).font(.system(size: 12, weight: .medium)).foregroundStyle(Tone.of(tone).text).padding(.horizontal, 10).frame(height: 26).background(Tone.of(tone).fill, in: rr(8)).background(C.sheet, in: rr(8))
    }

    @ViewBuilder private func eventMenu(_ e: Event) -> some View {
        Button("열기") { pane = .event(e.id, fresh: false) }
        Divider()
        Button("삭제", role: .destructive) { EventModel.remove(e.id, e.title) { if isOpen(e) { pane = nil } } }
    }
}

private final class GrabX { var x: CGFloat = 0 }

/// 달력 위로 일정·식단을 끌어 올 때 — 어느 날 위인지 계속 보여 준다
private struct DayDrop: DropDelegate {
    let aim: (CGPoint?) -> Void
    let drop: (String, CGPoint) -> Void
    func dropUpdated(info: DropInfo) -> DropProposal? { aim(info.location); return DropProposal(operation: .move) }
    func dropExited(info: DropInfo) { aim(nil) }
    func performDrop(info: DropInfo) -> Bool {
        aim(nil)
        guard let p = info.itemProviders(for: [.plainText]).first else { return false }
        let at = info.location
        _ = p.loadObject(ofClass: NSString.self) { t, _ in if let t = t as? String { DispatchQueue.main.async { drop(t, at) } } }
        return true
    }
}

private struct ChipFace<S: Shape, V: View>: View {
    let tone: String
    let on: Bool
    let shape: S
    @ViewBuilder var content: V
    @State private var over = false
    var body: some View {
        let t = Tone.of(tone)
        HStack(spacing: 5) { content }
            .font(.system(size: 12, weight: .medium)).foregroundStyle(t.text).padding(.horizontal, 7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background { ZStack { shape.fill(C.band); shape.fill(t.fill); shape.fill(t.dot.opacity(on ? 0.3 : over ? 0.14 : 0.04)) } }
            .contentShape(shape).onHover { over = $0 }.animation(.easeOut(duration: 0.12), value: over)
    }
}

private struct DayCell: View {
    let date: String
    let holiday: String?
    let color: Color
    let today: Bool, dim: Bool, aimed: Bool, on: Bool
    let add: () -> Void
    @State private var over = false
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                Text("\(Int(date.suffix(2)) ?? 0)").font(.system(size: 12.5, weight: today ? .bold : .medium)).monospacedDigit().foregroundStyle(color)
                    .frame(minWidth: 22, minHeight: 22).background(Circle().fill(today ? C.brand : .clear))
                if let holiday { ViewThatFits(in: .horizontal) { Text(holiday).font(.system(size: 11, weight: .medium)).foregroundStyle(C.red).lineLimit(1); Color.clear.frame(width: 0, height: 0) }.help(holiday) }
                Spacer(minLength: 0)
                if over { IconButton(icon: "AdmPlus", help: "일정 추가", size: 12, box: 22, action: add) }
            }
            .opacity(dim ? 0.4 : 1).frame(height: 22).padding(.horizontal, 5).padding(.top, 5)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(on || aimed ? C.on : over ? C.hover : .clear)
        .overlay(alignment: .trailing) { if Day.weekday(date) < 6 { Rectangle().fill(C.line).frame(width: 1) } }
        .overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1) }
        .overlay { if aimed { Rectangle().strokeBorder(C.brand, lineWidth: 1.5) } }
        .contentShape(Rectangle()).onHover { over = $0 }
    }
}

// MARK: - 오른쪽 칸: 하루

private struct DayPane: View {
    let date: String
    @Binding var pane: Pane?
    let create: (String, String?) -> Void
    private let months = Months.shared
    var body: some View {
        let d = months.day(date)
        DetailPane(title: Day.long(date), state: d.holiday, close: { pane = nil }) {} content: {
            VStack(spacing: 0) {
                if d.events.isEmpty && d.meals.isEmpty && d.tasks.isEmpty { Empty(text: "일정이 없어요") }
                ForEach(d.events) { e in
                    row(e.title, e.color, [e.end.map { "\(Day.short(e.start)) – \(Day.short($0))" }, e.time].compactMap { $0 }.joined(separator: " · ")) { pane = .event(e.id, fresh: false) }
                }
                ForEach(d.meals) { m in row(m.title, m.tone, [m.label, m.kcal.map { "\($0)kcal" }].compactMap { $0 }.joined(separator: " · "), image: m.image) { pane = .meal(m, m.date) } }
                ForEach(d.tasks) { t in row(t.title, "gray", "할 일") { Desk.shared.openProject = t.project; Desk.shared.page = .projects } }
            }
        } foot: {
            FootButton(label: "식단") { pane = .meal(nil, date) }
            FootButton(label: "일정 추가") { create(date, nil) }
        }
    }

    private func row(_ title: String, _ tone: String, _ sub: String, image: String? = nil, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            HStack(spacing: 12) {
                Capsule().fill(Tone.of(tone).dot).frame(width: 4, height: 32)
                TwoLine(title: title, sub: sub.isEmpty ? nil : sub).monospacedDigit()
                Spacer(minLength: 0)
                if image != nil { Picture(url: image).frame(width: 40, height: 40).clipShape(rr(10)) }
            }
            .padding(.horizontal, 8).frame(height: 62)
        }
        .buttonStyle(RowStyle(radius: 12)).padding(.horizontal, -8)
        .overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1).opacity(0.7) }
    }
}

// MARK: - 일정 한 건(치면 저장)

@MainActor
@Observable
final class EventModel {
    let id: Int
    var e: Event?
    var gone = false
    var savedAt: Date?
    /// 서버에 못 닿아 아직 안 보내진 것이 있다
    var failed = false
    private var tries = 0
    let box = BodyBox()
    private var metaDirty = false
    private var bodyDirty = false
    private var wait: Task<Void, Never>?
    private var bodyWait: Task<Void, Never>?
    private var chain: Task<Void, Never>?

    init(id: Int) { self.id = id }

    /// 다른 사람이 고친 건 내가 치고 있지 않을 때만 받아들인다
    func load() async {
        do {
            let now = Event(try await API.call("GET", "events/\(id)")["event"])
            guard !metaDirty, !bodyDirty, now != e else { return }
            let body = e?.body
            e = now
            if let body, body != now.body { box.load(now.body) }
        } catch let x as APIError where x.status == 404 { gone = true } catch { Desk.shared.handle(error, quiet: e != nil) }
    }

    func set(_ edit: (inout Event) -> Void) {
        guard var x = e else { return }
        edit(&x)
        if let end = x.end, end <= x.start { x.end = nil }
        guard x != e else { return }
        e = x
        metaDirty = true
        wait?.cancel()
        wait = Task { try? await Task.sleep(for: .milliseconds(600)); if !Task.isCancelled { flushMeta() } }
    }

    func bodyEdited() {
        bodyDirty = true
        bodyWait?.cancel()
        bodyWait = Task { try? await Task.sleep(for: .milliseconds(1000)); if !Task.isCancelled { flushBody() } }
    }

    /// 서버에 못 닿으면 고친 내용을 지키며 3초마다 다시 보내고, 서버가 거절하면 서버 값으로 되돌린다
    private func send(_ work: @escaping () async throws -> Void, again: @escaping () -> Void) {
        let before = chain
        chain = Task {
            await before?.value
            do {
                try await work()
                savedAt = Date(); failed = false; tries = 0
                Desk.shared.touch("schedule_events")
            } catch let x as APIError where (400..<500).contains(x.status) {
                Desk.shared.handle(x)
                await load()
            } catch {
                if !failed { Desk.shared.handle(error) }
                failed = true; tries += 1
                again()
                if tries < 40 { Task { try? await Task.sleep(for: .seconds(3)); flush() } }
            }
        }
    }

    private func flushMeta() {
        wait?.cancel()
        guard metaDirty, let x = e else { return }
        metaDirty = false
        let body: [String: Any] = ["title": x.title, "event_date": x.start, "end_date": x.end ?? "", "event_time": x.time ?? "", "category_id": x.category ?? 0, "leave_of": x.leave ?? ""]
        send({ try await API.call("PATCH", "events/\(self.id)", body) }, again: { self.metaDirty = true })
    }

    private func flushBody() {
        bodyWait?.cancel()
        guard bodyDirty else { return }
        bodyDirty = false
        let html = box.html
        e?.body = html
        send({ try await API.call("PUT", "events/\(self.id)/body", ["html": html]) }, again: { self.bodyDirty = true })
    }

    func flush() { flushMeta(); flushBody() }

    static func remove(_ id: Int, _ title: String, then: @escaping () -> Void) {
        Desk.shared.confirm("일정을 지울까요?", title) {
            Desk.shared.run {
                try await API.call("DELETE", "events/\(id)")
                then()
                Desk.shared.touch("schedule_events")
            }
        }
    }
}

private struct EventPane: View {
    let fresh: Bool
    let categories: [(id: Int, name: String, color: String)]
    @Binding var pane: Pane?
    @State private var m: EventModel
    @State private var title = ""
    @FocusState private var naming: Bool

    init(id: Int, fresh: Bool, categories: [(id: Int, name: String, color: String)], pane: Binding<Pane?>) {
        self.fresh = fresh
        self.categories = categories
        _pane = pane
        _m = State(initialValue: EventModel(id: id))
    }

    var body: some View {
        DetailPane(title: "일정", state: m.failed ? "저장 안 됨" : m.savedAt != nil ? "저장됨" : m.e?.by, close: { pane = nil }) {
            IconButton(icon: "AdmBin", help: "일정 삭제", size: 15, box: 32, tint: C.soft, overTint: C.red, glass: true) { EventModel.remove(m.id, m.e?.title ?? "") { pane = nil } }
        } content: {
            if let e = m.e {
                VStack(alignment: .leading, spacing: 0) {
                    TextField("", text: $title, prompt: Text("제목").foregroundStyle(C.muted.opacity(0.6)), axis: .vertical)
                        .textFieldStyle(.plain).font(.system(size: 24, weight: .bold)).foregroundStyle(C.ink).focused($naming)
                        .onChange(of: title) { if naming { let t = title.replacingOccurrences(of: "\n", with: ""); if t != title { title = t; naming = false }; m.set { $0.title = t } } }
                        .onChange(of: e.title) { if !naming { title = e.title } }
                        .padding(.bottom, 14)
                    prop("AdmCalendarCheck", "시작일") { DateBox(value: e.start, clearable: false) { d in if let d { m.set { x in if let end = x.end { x.end = Day.add(d, Day.diff(x.start, end)) }; x.start = d } } } }
                    prop("AdmFlag", "종료일") { DateBox(value: e.end, placeholder: "없음", from: e.start) { d in m.set { $0.end = d } } }
                    prop("AdmClock", "시간") { TimeBox(value: e.time) { t in m.set { $0.time = t } } }
                    prop("AdmTag", "카테고리") {
                        SelectBox(options: [("0", "없음")] + categories.map { ("\($0.id)", $0.name) }, current: "\(e.category ?? 0)") { k in
                            m.set { x in x.category = Int(k).flatMap { $0 == 0 ? nil : $0 }; x.color = categories.first { "\($0.id)" == k }?.color ?? "gray" }
                        }
                    }
                    if !people.isEmpty {
                        prop("AdmUserCheck", "휴가") {
                            Cluster(spacing: 4) {
                                HStack(spacing: 6) {
                                    ForEach(people) { p in RailRow(label: p.name, on: e.who.contains(p.name)) { leave(p, e) }.fixedSize() }
                                }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    Rectangle().fill(C.line).frame(height: 1).padding(.vertical, 14)
                    BodyBar(box: m.box).padding(.leading, -6).padding(.bottom, 12)
                    BodyEditor(box: m.box, html: e.body, theme: Themes.shared.now.id) { m.bodyEdited() }.frame(height: m.box.height)
                }
                .onAppear {
                    title = e.title
                    if fresh { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { naming = true; DispatchQueue.main.async { NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil) } } }
                }
            } else { Loading() }
        } foot: { EmptyView() }
        .live(["schedule_events"]) { await m.load() }
        .onChange(of: m.gone) { pane = nil }
        .onDisappear { m.flush() }
    }

    private var people: [Leave.Person] { (Months.shared.leaves[Int(m.e?.start.prefix(4) ?? "") ?? 0] ?? Months.shared.leave)?.people ?? [] }

    /// 휴가로 쓰기 · 다시 누르면 해제(여러 명 됨). 제목을 아직 안 고쳤으면 '이름 휴가'로 맞춘다
    private func leave(_ p: Leave.Person, _ e: Event) {
        func name(_ who: [String]) -> String { who.joined(separator: " · ") + " 휴가" }
        let picked = people.filter { ($0.name == p.name) != e.who.contains($0.name) }, who = picked.map(\.name)
        let mine = !who.isEmpty && (e.title.isEmpty || e.title == "새 일정" || e.title == name(e.who))
        m.set { x in
            x.who = who
            x.leave = who.isEmpty ? "none" : who.joined(separator: ",")
            x.color = picked.count == 1 ? picked[0].color : categories.first { $0.id == x.category }?.color ?? "gray"
            if mine { x.title = name(who) }
        }
        if mine { title = name(who) }
    }

    private func prop<V: View>(_ icon: String, _ label: String, @ViewBuilder _ v: () -> V) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) { Icon(icon, 15); Text(label).font(.system(size: 13.5)) }.foregroundStyle(C.muted).frame(width: 96, alignment: .leading)
            v()
        }
        .padding(.vertical, 4)
    }
}

// MARK: - 식단

private struct MealPane: View {
    let meal: Meal?
    @Binding var pane: Pane?
    @State private var date: String
    @State private var slot: String
    @State private var title: String
    @State private var kcal: String
    @State private var memo: String
    @State private var image: String?
    @State private var busy = false
    @Environment(Desk.self) private var desk

    init(meal: Meal?, date: String, pane: Binding<Pane?>) {
        self.meal = meal
        _pane = pane
        _date = State(initialValue: meal?.date ?? date)
        let h = Calendar.current.component(.hour, from: Date())
        _slot = State(initialValue: meal?.slot ?? (h < 10 ? "breakfast" : h < 15 ? "lunch" : h < 21 ? "dinner" : "snack"))
        _title = State(initialValue: meal?.title ?? "")
        _kcal = State(initialValue: meal?.kcal.map(String.init) ?? "")
        _memo = State(initialValue: meal?.memo ?? "")
        _image = State(initialValue: meal?.image)
    }

    var body: some View {
        DetailPane(title: meal == nil ? "새 식단" : "식단", close: { pane = nil }) {
            if let meal { IconButton(icon: "AdmBin", help: "식단 삭제", size: 15, box: 32, tint: C.soft, overTint: C.red, glass: true) { Self.remove(meal) { pane = nil } } }
        } content: {
            Button(action: choose) {
                ZStack {
                    if image != nil { Picture(url: image) } else { VStack(spacing: 8) { Icon("AdmCamera", 22); Text("사진").font(.system(size: 13, weight: .medium)) }.foregroundStyle(C.muted) }
                    if busy { ProgressView().controlSize(.small) }
                }
                .frame(maxWidth: .infinity).frame(height: image == nil ? 120 : 240).background(C.fill).clipShape(rr(12)).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .overlay(alignment: .topTrailing) { if image != nil { IconButton(icon: "AdmX", help: "사진 빼기", size: 12, box: 30, tint: C.ink, glass: true) { image = nil }.padding(10) } }
            .dropDestination(for: URL.self) { urls, _ in if let i = urls.first.flatMap({ NSImage(contentsOf: $0) }) { upload(i); return true }; return false }
            Cluster(spacing: 4) { HStack(spacing: 6) { ForEach(Meal.slots, id: \.key) { s in RailRow(label: s.label, on: slot == s.key) { slot = s.key } } } }
            Labeled(label: "메뉴") { Input(placeholder: "", text: $title, submit: save) }
            HStack(spacing: 8) {
                Labeled(label: "날짜") { DateBox(value: date, clearable: false) { if let d = $0 { date = d } } }
                Labeled(label: "kcal") { Input(placeholder: "", text: $kcal, submit: save) }.frame(width: 120)
            }
            Labeled(label: "메모") { Area(text: $memo, lines: 4...10) }
        } foot: { FootButton(label: meal == nil ? "추가" : "저장", disabled: busy || title.trimmingCharacters(in: .whitespaces).isEmpty, action: save) }
    }

    private func choose() { choosePicture(upload) }
    private func upload(_ i: NSImage) {
        busy = true
        desk.run({ image = try await API.upload(i, folder: "meal"); busy = false }, failed: { busy = false })
    }

    private func save() {
        let t = title.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, !busy else { return }
        NSApp.keyWindow?.makeFirstResponder(nil)
        busy = true
        DispatchQueue.main.async {
            let body: [String: Any] = ["meal_date": date, "slot": slot, "title": t, "memo": memo, "image_url": image ?? "", "kcal": Int(kcal.filter(\.isNumber)) ?? 0]
            desk.run({
                if let meal { try await API.call("PATCH", "meals/\(meal.id)", body) } else { try await API.call("POST", "meals", body) }
                desk.touch("meal_entries")
                pane = nil
            }, failed: { busy = false })
        }
    }

    static func remove(_ m: Meal, then: @escaping () -> Void = {}) {
        Desk.shared.confirm("식단을 지울까요?", m.title) {
            Desk.shared.run { try await API.call("DELETE", "meals/\(m.id)"); then(); Desk.shared.touch("meal_entries") }
        }
    }
}

// MARK: - 타임라인

private struct TimelinePanel: View {
    let meta: AdmJSON
    @State private var list: [AdmJSON]?
    @State private var adding = false
    @State private var title = ""
    @State private var who: String?
    @State private var state: String?
    @State private var archive: [AdmJSON]?
    @Environment(Desk.self) private var desk
    @FocusState private var typing: Bool

    private var rows: [AdmJSON] { list ?? meta["timelines"].array }
    private var admins: [String] { meta["admins"].array.map(\.str) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("타임라인").font(.system(size: 14, weight: .semibold)).foregroundStyle(C.ink)
                Spacer()
                IconButton(icon: adding ? "AdmX" : "AdmPlus", help: "할 일 추가", size: 14, box: 30, tint: C.soft, glass: true) { withAnimation(.easeOut(duration: 0.18)) { adding.toggle() }; if adding { DispatchQueue.main.async { typing = true } } }
            }
            .padding(.bottom, 8)
            if adding { form.padding(.bottom, 10).transition(.opacity.combined(with: .offset(y: -6))) }
            ScrollView {
                VStack(spacing: 0) {
                    if rows.isEmpty, meta.exists, !adding { Text("할 일이 없어요").font(.system(size: 14)).foregroundStyle(C.muted).frame(maxWidth: .infinity).padding(.vertical, 40) }
                    ForEach(rows, id: \.id) { TimelineRow(t: $0, tags: tags($0), send: send) }
                    past.padding(.top, 10)
                }
            }
            .scrollIndicators(.never)
        }
        .padding(.leading, 14).padding(.trailing, 18).padding(.top, 14)
        .onChange(of: meta["timelines"].array.map(\.id)) { list = nil }
        .onChange(of: desk.stamp(["schedule_timelines"])) { list = nil; if archive != nil { openArchive() } }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("", text: $title, prompt: Text("할 일").foregroundStyle(C.muted)).textFieldStyle(.plain).font(.system(size: 14)).foregroundStyle(C.ink).focused($typing).onSubmit(add)
                .padding(.horizontal, 14).frame(height: 44).look(.box, focused: typing, over: false)
            pills(admins.map { ($0, $0, color($0)) }, who) { who = who == $0 ? nil : $0 }
            pills(meta["statuses"].array.map { ($0["key"].str, $0["label"].str, $0["color"].str) }, state) { state = state == $0 ? nil : $0 }
            Button(action: add) { Text("추가").frame(maxWidth: .infinity) }.buttonStyle(MainButton(height: 44)).disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.bottom, 14).overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1) }
    }

    private func color(_ name: String) -> String {
        let all = ["purple", "blue", "green", "amber", "red"]
        return admins.firstIndex(of: name).map { all[$0 % all.count] } ?? "gray"
    }

    private func pills(_ items: [(key: String, label: String, tone: String)], _ on: String?, _ tap: @escaping (String) -> Void) -> some View {
        Flow(spacing: 5) {
            ForEach(items, id: \.key) { i in
                Button { tap(i.key) } label: {
                    Text(i.label).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(on == i.key ? Tone.of(i.tone).text : C.muted).padding(.horizontal, 10).frame(height: 28)
                        .background(on == i.key ? Tone.of(i.tone).fill : C.fill, in: Capsule()).contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func tags(_ t: AdmJSON) -> [Item] {
        let id = t["id"].int ?? 0
        return [
            Item(title: "담당자", children: admins.map { n in Item(title: n, on: t["assignee"].str == n) { send("PATCH", "timelines/\(id)", ["assignee": n]) } } + [.divider, Item(title: "없음", on: t["assignee"].isNull) { send("PATCH", "timelines/\(id)", ["assignee": ""]) }]),
            .divider,
        ] + meta["statuses"].array.map { s in Item(title: s["label"].str, on: t["status"].str == s["key"].str) { send("PATCH", "timelines/\(id)", ["status": s["key"].str]) } }
            + [Item(title: "상태 없음", on: t["status"].isNull) { send("PATCH", "timelines/\(id)", ["status": ""]) }]
    }

    private func send(_ method: String, _ path: String, _ body: [String: Any]?) {
        desk.run {
            let j = try await API.call(method, path, body)
            withAnimation(.easeOut(duration: 0.2)) { list = j["timelines"].array }
        }
    }

    private func add() {
        let t = title.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        // 들어간 다음에 비운다(끊겼으면 적은 글이 남게)
        desk.run {
            let j = try await API.call("POST", "timelines", ["title": t, "assignee": who ?? "", "status": state ?? ""])
            withAnimation(.easeOut(duration: 0.2)) { list = j["timelines"].array; adding = false }
            title = ""
            state = nil
        }
    }

    private var past: some View {
        VStack(alignment: .leading, spacing: 2) {
            Button { if archive == nil { openArchive() } else { withAnimation(.easeOut(duration: 0.18)) { archive = nil } } } label: {
                HStack(spacing: 5) {
                    Icon("AdmChevron", 15).rotationEffect(.degrees(archive == nil ? 0 : 90))
                    Text("지난 기록").font(.system(size: 12))
                    if let archive { Text("\(archive.count)").font(.system(size: 12)).monospacedDigit() }
                    Spacer()
                }
                .foregroundStyle(C.muted).padding(.horizontal, 4).frame(height: 26)
            }
            .buttonStyle(RowStyle(radius: 12))
            ForEach(archive ?? [], id: \.id) { t in
                HStack(spacing: 6) {
                    Text(Day.short(t["done_at"].str)).monospacedDigit().foregroundStyle(C.muted)
                    Text(t["title"].str).foregroundStyle(C.soft).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(t["assignee"].str).foregroundStyle(C.muted)
                }
                .font(.system(size: 12)).padding(.horizontal, 4).frame(height: 24)
            }
        }
    }

    private func openArchive() {
        desk.run { let j = try await API.call("GET", "timelines?archived=1"); withAnimation(.easeOut(duration: 0.18)) { archive = j["timelines"].array } }
    }
}

private struct TimelineRow: View {
    let t: AdmJSON
    let tags: [Item]
    let send: (String, String, [String: Any]?) -> Void
    @State private var over = false
    var body: some View {
        let id = t["id"].int ?? 0, done = t["status_is_done"].bool
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 2) {
                AutoField(value: t["title"].str, look: .bare, height: 28) { if !$0.isEmpty { send("PATCH", "timelines/\(id)", ["title": $0]) } }.padding(.leading, -6)
                if over || done { IconButton(icon: done ? "AdmCheckCircle" : "AdmCircle", help: done ? "완료 취소" : "완료", size: 17, box: 28, tint: done ? C.brand : C.muted, overTint: C.brand) { send("POST", "timelines/\(id)/toggle", nil) } }
                if over { IconButton(icon: "AdmBin", help: "삭제", size: 14, box: 28, overTint: C.red) { Desk.shared.confirm("할 일을 지울까요?", t["title"].str) { send("DELETE", "timelines/\(id)", nil) } } }
            }
            MenuButton(items: { tags }) {
                HStack(spacing: 5) {
                    if let a = t["assignee"].text { Chip(text: a, tone: t["color"].str) }
                    if let s = t["status_label"].text { Chip(text: s, tone: t["status_color"].str) }
                    if t["assignee"].isNull, t["status_label"].isNull { Text("태그").font(.system(size: 12, weight: .semibold)).foregroundStyle(C.muted).padding(.horizontal, 7).frame(height: 22).background(C.fill, in: rr(7)) }
                }
            }
        }
        .padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1).opacity(0.7) }
        .opacity(done ? 0.55 : 1)
        .onHover { over = $0 }
        .contextMenu { MenuItems(items: tags) }
    }
}

extension AdmJSON { var id: Int { self["id"].int ?? 0 } }

/// 넘치면 다음 줄로
struct Flow: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(proposal.width ?? .infinity, subviews).size }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (s, p) in zip(subviews, place(b.width, subviews).points) { s.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: .unspecified) }
    }
    private func place(_ w: CGFloat, _ subviews: Subviews) -> (size: CGSize, points: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, h: CGFloat = 0, wide: CGFloat = 0, out: [CGPoint] = []
        for s in subviews {
            let z = s.sizeThatFits(.unspecified)
            if x > 0, x + z.width > w { x = 0; y += h + spacing; h = 0 }
            out.append(CGPoint(x: x, y: y))
            x += z.width + spacing
            h = max(h, z.height)
            wide = max(wide, x - spacing)
        }
        return (CGSize(width: wide, height: y + h), out)
    }
}

/// 휠 마우스: 한 칸 굴리면 한 달. (트랙패드는 손가락을 따라가다 달마다 멈추는 기본 동작 그대로)
struct WheelSteps: NSViewRepresentable {
    let step: (Int) -> Void
    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ v: Catcher, context: Context) { v.step = step }

    final class Catcher: NSView {
        var step: (Int) -> Void = { _ in }
        private var monitor: Any?
        private var last = Date.distantPast

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = window == nil ? nil : NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
                MainActor.assumeIsolated {
                    // 손가락으로 미는 트랙패드(phase 있음)는 스크롤이 맡는다
                    guard let self, e.window === self.window, e.phase.isEmpty, e.momentumPhase.isEmpty else { return e }
                    return self.take(e.scrollingDeltaY, at: e.locationInWindow) ? nil : e
                }
            }
        }

        func take(_ dy: CGFloat, at p: NSPoint) -> Bool {
            guard dy != 0, bounds.contains(convert(p, from: nil)) else { return false }
            if Date.now.timeIntervalSince(last) > 0.3 { last = .now; step(dy > 0 ? -1 : 1) }
            return true
        }
    }
}
