import SwiftUI

// 협업 — 아이폰 앱과 맥 프로그램(mac/)이 같이 쓰는 코드(자료 이름 · 달력 · 인수인계 글). UIKit · AppKit 을 쓰지 않는다.

enum CollabInfo {
    static let tables = ["partners", "collab_events", "collab_reports", "collab_handover", "clients"]
    static let screens: [(key: String, label: String)] = [("accounts", "계정 목록"), ("secrets", "비밀번호 · 메모"), ("calendar", "캘린더"), ("reports", "진행 보고"), ("handover", "인수인계")]
    /// 처음 만들 때 켜 두는 화면(비밀번호 · 메모만 꺼 둔다)
    static let first = ["accounts": true, "secrets": false, "calendar": true, "reports": true, "handover": true]
    static let url = "https://jaicylab.com/partner"

    static func screens(of p: AdmJSON) -> String { screens.filter { p["can"][$0.key].bool }.map(\.label).joined(separator: ", ") }
    static func folders(of p: AdmJSON) -> [Int] { p["clientIds"].array.compactMap(\.int) }
    /// 이 폴더의 진행 보고를 낼 수 있는 사람
    static func reporters(_ home: AdmJSON, _ folder: Int) -> [AdmJSON] {
        home["partners"].array.filter { $0["active"].bool && $0["can"]["reports"].bool && folders(of: $0).contains(folder) }
    }
    static func handed(id: String, password: String) -> String { "\(url)\n아이디: \(id)\n비밀번호: \(password)" }

    private static let seoul: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Seoul")!; return c }()
    /// 서버 시각(ISO) → 12월 30일 14:05
    static func when(_ iso: String?) -> String? {
        guard let iso else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        guard let d = f.date(from: iso) ?? plain.date(from: iso) else { return nil }
        let p = seoul.dateComponents([.month, .day, .hour, .minute], from: d)
        return "\(p.month!)월 \(p.day!)일 " + String(format: "%02d:%02d", p.hour!, p.minute!)
    }
    static func day(_ iso: String) -> String {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? "\(p[1])월 \(p[2])일" : iso
    }
    /// 보고 줄의 곁글
    static func note(_ r: AdmJSON) -> String {
        let t = r["status"].str != "requested" ? when(r["submittedAt"].text) : r["dueDate"].text.map { day($0) + "까지" } ?? when(r["requestedAt"].text).map { $0 + " 요청" }
        return [r["partnerName"].text, t].compactMap { $0 }.joined(separator: " · ")
    }
    /// 보고 내용(빈 칸은 빼고)
    static func parts(_ r: AdmJSON) -> [(title: String, text: String)] {
        [("요청", r["message"]), (r["kind"].str == "etc" ? "답" : "한 일", r["done"]), ("다음 할 일", r["next"]), ("막힌 점", r["issue"])].compactMap { t, v in v.text.map { (t, $0) } }
    }
}

/// 'YYYY-MM-DD' 글자 셈(시간대 없이)
enum CollabDay {
    private static let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    private static func date(_ s: String) -> Date {
        let p = s.split(separator: "-").compactMap { Int($0) }
        return cal.date(from: DateComponents(year: p.first ?? 2000, month: p.count > 1 ? p[1] : 1, day: p.count > 2 ? p[2] : 1)) ?? Date()
    }
    private static func text(_ d: Date) -> String {
        let p = cal.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", p.year!, p.month!, p.day!)
    }
    static func add(_ s: String, _ n: Int) -> String { text(cal.date(byAdding: .day, value: n, to: date(s))!) }
    static func shift(_ ym: String, _ n: Int) -> String { String(text(cal.date(byAdding: .month, value: n, to: date(ym + "-01"))!).prefix(7)) }
    static func title(_ ym: String) -> String { "\(ym.prefix(4))년 \(Int(ym.suffix(2)) ?? 0)월" }

    struct Strip: Identifiable { let e: AdmJSON, from: Int, to: Int, lane: Int; var id: Int { e["id"].int ?? 0 } }
    struct Week: Identifiable { let days: [String], strips: [Strip]; var id: String { days[0] }; var lanes: Int { (strips.map(\.lane).max() ?? -1) + 1 } }

    static func end(_ e: AdmJSON) -> String { e["endDate"].text ?? e["date"].str }
    static func on(_ day: String, _ events: [AdmJSON]) -> [AdmJSON] { events.filter { $0["date"].str <= day && end($0) >= day } }

    /// 그 달의 주들 — 여러 날 일정은 한 띠로, 겹치면 아래 줄로
    static func weeks(_ ym: String, _ events: [AdmJSON]) -> [Week] {
        let first = ym + "-01"
        var start = add(first, 1 - cal.component(.weekday, from: date(first)))
        var out: [Week] = []
        while out.isEmpty || start.hasPrefix(ym) {
            let days = (0..<7).map { add(start, $0) }
            var full: [Int] = []
            let strips = events.filter { $0["date"].str <= days[6] && end($0) >= days[0] }
                .sorted { ($0["date"].str, end($1), $0["id"].int ?? 0) < ($1["date"].str, end($0), $1["id"].int ?? 0) }
                .map { e -> Strip in
                    let from = days.firstIndex(of: e["date"].str) ?? 0, to = days.firstIndex(of: end(e)) ?? 6
                    let lane = full.firstIndex { $0 < from } ?? full.count
                    if lane == full.count { full.append(to) } else { full[lane] = to }
                    return Strip(e: e, from: from, to: to, lane: lane)
                }
            out.append(Week(days: days, strips: strips))
            start = add(start, 7)
        }
        return out
    }
}

/// 협업 화면 색 · 글꼴(아이폰 · 맥이 자기 것을 넣는다)
struct CollabLook {
    var ink: Color, soft: Color, muted: Color, line: Color, fill: Color, mark: Color, red: Color, blue: Color
    var font: (CGFloat, Font.Weight) -> Font
    /// 달력 띠 높이 · 글 크기 · 한 주의 낮은 높이
    var strip: CGFloat = 22, small: CGFloat = 12.5, week: CGFloat = 96
}

/// 한 달 달력. 날을 누르면 day, 띠를 누르면 event(없으면 띠도 날로)
struct CollabMonth: View {
    let ym: String, today: String
    var chosen: String?
    let events: [AdmJSON]
    let look: CollabLook
    let day: (String) -> Void
    var event: ((AdmJSON) -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(["일", "월", "화", "수", "목", "금", "토"][i]).font(look.font(12.5, .medium)).foregroundStyle(tone(i) ?? look.muted).frame(maxWidth: .infinity)
                }
            }
            .frame(height: 30)
            ForEach(CollabDay.weeks(ym, events)) { w in week(w) }
        }
    }

    private func tone(_ i: Int) -> Color? { i == 0 ? look.red : i == 6 ? look.blue : nil }

    private func week(_ w: CollabDay.Week) -> some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                ForEach(Array(w.days.enumerated()), id: \.element) { i, d in
                    Button { day(d) } label: {
                        Text("\(Int(d.suffix(2)) ?? 0)").font(look.font(13, d == today ? .bold : .medium)).monospacedDigit()
                            .foregroundStyle(d.hasPrefix(ym) ? tone(i) ?? look.ink : look.muted.opacity(0.55))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(d == today ? look.mark : .clear))
                            .overlay(Circle().strokeBorder(look.ink, lineWidth: 1.5).opacity(d == chosen ? 1 : 0))
                            .padding(.top, 4)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel(CollabInfo.day(d)).accessibilityAddTraits(d == chosen ? .isSelected : [])
                }
            }
            GeometryReader { g in
                ForEach(w.strips) { s in
                    let cell = g.size.width / 7
                    strip(s.e).frame(width: cell * CGFloat(s.to - s.from + 1) - 4, height: look.strip, alignment: .leading)
                        .offset(x: cell * CGFloat(s.from) + 2, y: 34 + CGFloat(s.lane) * (look.strip + 3))
                }
            }
            .allowsHitTesting(event != nil)
        }
        .frame(height: max(look.week, 42 + CGFloat(w.lanes) * (look.strip + 3)))
        .overlay(alignment: .top) { Rectangle().fill(look.line).frame(height: 1) }
    }

    private func strip(_ e: AdmJSON) -> some View {
        Button { event?(e) } label: {
            HStack(spacing: 4) {
                if event != nil, let t = e["time"].text { Text(t).monospacedDigit().foregroundStyle(look.muted) }
                Text(e["title"].str).foregroundStyle(look.ink)
                Spacer(minLength: 0)
            }
            .font(look.font(look.small, .medium)).lineLimit(1).padding(.horizontal, event == nil ? 4 : 7).frame(maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: look.strip * 0.3, style: .continuous).fill(look.fill)).clipped().contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 인수인계 글 — 아는 표시만 그린다(제목 · 목록 · 표 · 굵게 · 코드 · 웹 components/admin/Markdown.tsx 와 같게)

enum CollabText {
    enum Block { case head(Int, String), line, code(String), item(mark: String, deep: Bool, String), para(String), table([[String]]) }

    static func blocks(_ source: String) -> [Block] {
        let lines = source.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n")
        var out: [Block] = [], i = 0
        func cells(_ l: String) -> [String] {
            var t = l.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("|") { t.removeFirst() }
            if t.hasSuffix("|") { t.removeLast() }
            return t.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        }
        func has(_ s: String, _ r: String) -> Bool { s.range(of: r, options: .regularExpression) != nil }
        while i < lines.count {
            let l = lines[i], t = l.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { i += 1; continue }
            if l.hasPrefix("```") {
                var body: [String] = []
                i += 1
                while i < lines.count, !lines[i].hasPrefix("```") { body.append(lines[i]); i += 1 }
                out.append(.code(body.joined(separator: "\n")))
            } else if has(l, "^#{1,4}\\s+") {
                let n = l.prefix { $0 == "#" }.count
                out.append(.head(n, l.dropFirst(n).trimmingCharacters(in: .whitespaces)))
            } else if has(l, "^-{3,}\\s*$") {
                out.append(.line)
            } else if t.hasPrefix("|"), i + 1 < lines.count, has(lines[i + 1], "^\\s*\\|[\\s:|-]+\\|\\s*$") {
                var rows = [cells(l)]
                i += 2
                while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("|") { rows.append(cells(lines[i])); i += 1 }
                out.append(.table(rows))
                continue
            } else if let r = l.range(of: "^\\s*([-*]|\\d+\\.)\\s+", options: .regularExpression) {
                let m = l[r].trimmingCharacters(in: .whitespaces)
                out.append(.item(mark: m.first!.isNumber ? m : "•", deep: l.prefix { $0 == " " }.count > 1, String(l[r.upperBound...])))
            } else {
                out.append(.para(l.hasPrefix(">") ? l.dropFirst().trimmingCharacters(in: .whitespaces) : l))
            }
            i += 1
        }
        return out
    }

    /// 굵게 · 코드
    static func inline(_ s: String, _ size: CGFloat, _ look: CollabLook, weight: Font.Weight = .regular) -> AttributedString {
        var out = AttributedString(), rest = Substring(s)
        func add(_ t: Substring, _ font: Font, _ color: Color? = nil) {
            var a = AttributedString(String(t))
            a.font = font
            if let color { a.foregroundColor = color }
            out += a
        }
        while let r = rest.range(of: "\\*\\*[^*]+\\*\\*|`[^`]+`", options: .regularExpression) {
            add(rest[..<r.lowerBound], look.font(size, weight))
            if rest[r].hasPrefix("**") { add(rest[r].dropFirst(2).dropLast(2), look.font(size, .semibold), look.ink) } else { add(rest[r].dropFirst().dropLast(), .system(size: size - 1.5, design: .monospaced), look.ink) }
            rest = rest[r.upperBound...]
        }
        add(rest, look.font(size, weight))
        return out
    }

    /// 표 칸 폭 — 글 길이대로 잡고, 남으면 고루 넓힌다
    static func widths(_ rows: [[String]], _ room: CGFloat) -> [CGFloat] {
        let n = rows.map(\.count).max() ?? 0
        let want = (0..<n).map { c -> CGFloat in
            let w = rows.compactMap { $0[safe: c] }.map { $0.unicodeScalars.reduce(CGFloat(0)) { $0 + ($1.value > 0x2E7F ? 14 : 8) } }.max() ?? 0
            return min(max(w + 22, 54), max(190, room * 0.5))
        }
        let sum = want.reduce(0, +)
        return sum >= room || sum == 0 ? want : want.map { $0 * room / sum }
    }
}

struct CollabBlock: View {
    let block: CollabText.Block
    /// 글이 쓸 수 있는 폭
    let room: CGFloat
    let look: CollabLook

    var body: some View {
        switch block {
        case let .head(n, s):
            Text(CollabText.inline(s, n == 1 ? 23 : n == 2 ? 19 : 16, look, weight: n < 3 ? .bold : .semibold)).foregroundStyle(look.ink)
                .padding(.top, n == 1 ? 4 : n == 2 ? 26 : 14).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
        case .line: Rectangle().fill(look.line).frame(height: 1).padding(.vertical, 12)
        case .code(let s):
            ScrollView(.horizontal) { Text(s).font(.system(size: 13, design: .monospaced)).foregroundStyle(look.ink).lineSpacing(4).padding(14) }
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(look.fill))
        case let .item(mark, deep, s):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(mark).font(look.font(15, .regular)).monospacedDigit().foregroundStyle(look.muted).frame(minWidth: 16, alignment: .trailing)
                words(s)
            }
            .padding(.leading, deep ? 18 : 0)
        case .para(let s): words(s)
        case .table(let rows): table(rows)
        }
    }

    private func words(_ s: String) -> some View {
        Text(CollabText.inline(s, 15, look)).foregroundStyle(look.soft).lineSpacing(5).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
    }

    private func table(_ rows: [[String]]) -> some View {
        let w = CollabText.widths(rows, room)
        return ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows.indices, id: \.self) { r in
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(w.indices, id: \.self) { c in
                            Text(CollabText.inline(rows[r][safe: c] ?? "", r == 0 ? 12.5 : 14, look, weight: r == 0 || c == 0 ? .medium : .regular))
                                .foregroundStyle(r == 0 ? look.muted : c == 0 ? look.ink : look.soft).lineSpacing(3)
                                .padding(.horizontal, 8).padding(.vertical, 9).frame(width: w[c], alignment: .leading).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .overlay(alignment: .bottom) { Rectangle().fill(look.line).frame(height: 1) }
                }
            }
        }
        .scrollIndicators(.never).scrollDisabled(w.reduce(0, +) <= room + 1)
    }
}
