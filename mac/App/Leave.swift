import Charts
import SwiftUI

// 휴가 — 한 사람 1년 12개. 남은 수와 쉰 날 분석(웹 components/admin/LeavePanel.tsx 와 같은 차례).

struct LeavePane: View {
    @State var year: Int
    @Binding var pane: Pane?
    let take: (String, Int) -> Void
    @State private var j = AdmJSON(nil)
    @State private var room: CGFloat = 0

    private var people: [AdmJSON] { j["people"].array }
    /// 있는 줄 수(길게 쉰 때 · 마지막 · 다음) — 나란히 놓은 두 칸의 막대가 같은 높이에서 시작하게
    private static func notes(_ p: AdmJSON) -> Int { ["longest", "last", "next"].count { p[$0].exists } }
    private func top(_ key: String) -> Int { max(1, people.flatMap { $0[key].array.map { $0.int ?? 0 } }.max() ?? 1) }

    var body: some View {
        let years = j["years"].array.compactMap(\.int)
        DetailPane(title: "휴가", close: { pane = nil }) {
            if years.count > 1 {
                MenuButton(items: { years.map { y in Item(title: "\(y)년", on: y == year) { year = y } } }) {
                    HStack(spacing: 4) { Text("\(String(year))년").font(.system(size: 13.5, weight: .semibold)).monospacedDigit(); Icon("AdmArrowDown", 16) }
                        .foregroundStyle(C.ink).padding(.leading, 13).padding(.trailing, 8).frame(height: 32).glass(Capsule())
                }
                .fixedSize().accessibilityLabel("해 고르기")
            }
        } content: {
            if !j.exists { Loading() } else {
                // 두 사람을 나란히 · 좁으면 위아래
                let months = top("months"), days = top("weekdays"), notes = people.map(Self.notes).max() ?? 0
                let used = people.contains { $0["months"].array.contains { ($0.int ?? 0) > 0 } }
                let grid = room >= 560 ? AnyLayout(HStackLayout(alignment: .top, spacing: 32)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 28))
                grid { ForEach(people, id: \.["name"].str) { p in Person(p: p, months: months, days: days, used: used, gap: room >= 560 ? CGFloat(notes - Self.notes(p)) * 42 : 0, open: { pane = .event($0, fresh: false) }) { take(p["name"].str, year) }.frame(maxWidth: .infinity, alignment: .top) } }
                let both = j["together"].array.map(\.str)
                if !both.isEmpty {
                    DetailSection(title: "같이 쉰 날", count: both.count) {
                        Text(both.map { "\(Day.month($0)) (\(Day.names[Day.weekday($0)]))" }.joined(separator: ", ")).font(.system(size: 13.5)).lineSpacing(5).monospacedDigit().foregroundStyle(C.soft)
                    }
                }
                let kinds = j["kinds"].array.map { ($0["name"].str, $0["count"].int ?? 0) }
                if !kinds.isEmpty { DetailSection(title: "일정 종류", count: kinds.reduce(0) { $0 + $1.1 }) { Kinds(rows: kinds) } }
            }
        } foot: { EmptyView() }
        .onGeometryChange(for: CGFloat.self) { $0.size.width - 40 } action: { room = $0 }
        .live(["schedule_events", "event_categories"]) { await load() }
        .onChange(of: year) { Task { await load() } }
    }

    private func load() async {
        let want = year
        do {
            let now = try await API.call("GET", "schedule/report?year=\(want)")["report"]
            if want == year { withAnimation(j.exists ? .easeOut(duration: 0.3) : nil) { j = now } }
        } catch { Desk.shared.handle(error, quiet: j.exists) }
    }

    // MARK: 한 사람

    private struct Person: View {
        let p: AdmJSON
        let months: Int, days: Int
        /// 그 해에 한 사람이라도 썼는가(아무도 안 썼으면 빈 그래프를 그리지 않는다)
        let used: Bool
        let gap: CGFloat
        let open: (Int) -> Void
        let take: () -> Void

        var body: some View {
            let left = p["left"].int ?? 0, total = p["total"].int ?? 12, color = Tone.of(p["color"].str).dot
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(p["name"].str).font(.system(size: 15, weight: .semibold)).foregroundStyle(C.ink)
                    Spacer()
                    Text("\(left)").font(.system(size: 22, weight: .semibold)).foregroundStyle(left < 0 ? C.danger : C.ink).contentTransition(.numericText())
                    Text("/ \(total)").font(.system(size: 14, weight: .medium)).foregroundStyle(C.muted)
                }
                .monospacedDigit()
                HStack(spacing: 3) { ForEach(0..<max(1, total), id: \.self) { i in Capsule().fill(i < left ? color : C.press).frame(height: 8) } }
                    .padding(.top, 8).padding(.bottom, 14).accessibilityHidden(true)

                let r = p["rested"], rest = r["total"].int ?? 0, worked = p["worked"].int ?? 0
                if rest + worked > 0 {
                    line("쉰 날", "\(rest)일", "휴가 \(r["leave"].trimmed) · 주말 \(r["weekend"].trimmed) · 공휴일 \(r["holiday"].trimmed)")
                    line("일한 날", "\(worked)일")
                }
                if p["longest"].exists {
                    let a = p["longest"]["start"].str, b = p["longest"]["end"].str
                    line("가장 길게 쉰 때", "\(p["longest"]["days"].int ?? 0)일", a == b ? Day.month(a) : "\(Day.month(a)) – \(Day.month(b))")
                }
                if p["last"].exists { let n = p["last"]["days"].int ?? 0; line("마지막 휴가", n == 0 ? "오늘" : "\(n)일 전", Day.month(p["last"]["date"].str)) }
                if p["next"].exists { line("다음 휴가", "\(p["next"]["days"].int ?? 0)일 뒤", Day.month(p["next"]["date"].str)) }

                Color.clear.frame(height: gap)
                if used {
                    Columns(title: "월별", labels: (1...12).map(String.init), unit: "월", values: p["months"].array.map { $0.int ?? 0 }, top: months, color: color)
                    Columns(title: "요일별", labels: ["월", "화", "수", "목", "금"], unit: "요일", values: p["weekdays"].array.map { $0.int ?? 0 }, top: days, color: color)
                }

                let uses = p["uses"].array
                if !uses.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(uses, id: \.id) { u in
                            let a = u["start"].str, b = u["end"].text ?? a
                            Button { open(u.id) } label: {
                                HStack(spacing: 8) {
                                    Text(u["title"].str).foregroundStyle(C.ink)
                                    Spacer(minLength: 0)
                                    Text(a == b ? Day.month(a) : "\(Day.month(a)) – \(Day.month(b))").foregroundStyle(C.muted).layoutPriority(1)
                                    Text("\(u["days"].trimmed)개").foregroundStyle(C.ink).frame(minWidth: 28, alignment: .trailing).layoutPriority(1)
                                }
                                .font(.system(size: 13.5, weight: .medium)).monospacedDigit().lineLimit(1).padding(.horizontal, 8).frame(height: 38)
                            }
                            .buttonStyle(RowStyle(radius: 12)).padding(.horizontal, -8)
                        }
                    }
                    .padding(.top, 8).overlay(alignment: .top) { Rectangle().fill(C.line).frame(height: 1) }.padding(.top, 16)
                }
                Button("휴가 쓰기", action: take).buttonStyle(MainButton()).padding(.top, 12)
            }
        }

        private func line(_ label: String, _ value: String, _ note: String? = nil) -> some View {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(label).font(.system(size: 13.5)).foregroundStyle(C.soft)
                    if let note { Text(note).font(.system(size: 12)).foregroundStyle(C.muted) }
                }
                Spacer(minLength: 4)
                Text(value).font(.system(size: 14, weight: .semibold)).foregroundStyle(C.ink)
            }
            .monospacedDigit().lineLimit(1).frame(height: note == nil ? 26 : 42, alignment: .topLeading)
        }
    }
}

/// 세로 막대 — 한 사람 색 하나, 0 이 아닌 막대 위에만 숫자. 두 사람의 높이 기준(top)은 같다
private struct Columns: View {
    let title: String, labels: [String], unit: String, values: [Int], top: Int, color: Color
    @State private var over: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).foregroundStyle(C.muted)
                Spacer()
                if let over, let i = labels.firstIndex(of: over), let v = values[safe: i] { Text("\(over)\(unit) \(v)개").fontWeight(.semibold).monospacedDigit().foregroundStyle(C.ink) }
            }
            .font(.system(size: 13))
            Chart(Array(zip(labels, values)), id: \.0) { l, v in
                BarMark(x: .value(unit, l), y: .value("휴가", v), width: .fixed(14))
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
                    .foregroundStyle(color).opacity(over == nil || over == l ? 1 : 0.4)
                    .annotation(position: .top, spacing: 2) { if v > 0 { Text("\(v)").font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(C.ink) } }
                    .accessibilityLabel("\(l)\(unit)").accessibilityValue("\(v)개")
            }
            .chartXScale(domain: labels)
            .chartYScale(domain: 0...(Double(top) * 1.3))
            .chartYAxis(.hidden)
            .chartXAxis { AxisMarks(values: labels) { v in AxisValueLabel(centered: true) { Text(v.as(String.self) ?? "").font(.system(size: 11)).monospacedDigit().foregroundStyle(C.muted) } } }
            .chartPlotStyle { $0.overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1) } }
            .chartXSelection(value: $over)
            .chartOverlay { chart in
                GeometryReader { g in
                    Color.clear.contentShape(Rectangle()).onContinuousHover { h in
                        if case .active(let p) = h, let f = chart.plotFrame { over = chart.value(atX: p.x - g[f].minX, as: String.self) } else { over = nil }
                    }
                }
            }
            .frame(height: 98)
        }
        .padding(.top, 14)
    }
}

/// 가로 막대 — 앱 강조색 하나 + 개수
private struct Kinds: View {
    let rows: [(String, Int)]
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) { ForEach(rows, id: \.0) { Text($0.0).font(.system(size: 13)).foregroundStyle(C.soft).lineLimit(1).frame(height: 28) } }.frame(width: 84, alignment: .leading).accessibilityHidden(true)
            Chart(rows, id: \.0) { name, n in
                BarMark(x: .value("개수", n), y: .value("종류", name), height: .fixed(12))
                    .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4))
                    .foregroundStyle(C.brand)
                    .annotation(position: .trailing, spacing: 8) { Text("\(n)").font(.system(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(C.ink) }
                    .accessibilityLabel(name).accessibilityValue("\(n)건")
            }
            .chartYScale(domain: rows.map(\.0))
            .chartXScale(domain: 0...(Double(rows.map(\.1).max() ?? 1) * 1.12))
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
        }
        .frame(height: CGFloat(rows.count) * 28)
    }
}
