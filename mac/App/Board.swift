import AppKit
import SwiftUI

// 프리티풀 PC 어드민 판(웹 components/admin/desk.tsx · admin.css .ad-*):
// 떠 있는 판 하나 = 머리 56(제목 · 밑줄 칸 · 단추) | 조절 칸 278 | 납작한 표 | 오른쪽에서 나오는 상세

struct TabItem: Identifiable, Equatable {
    let id: String, label: String
    var count: Int?
}

/// 떠 있는 판
struct Board<Trailing: View, Rail: View, Main: View, Detail: View>: View {
    let title: String
    var tabs: [TabItem] = []
    var tab = ""
    var pick: (String) -> Void = { _ in }
    /// 조절 칸이 있는 화면인가
    var railed = true
    /// 열린 상세(없으면 nil) — 바뀌면 안의 내용만 갈아 낀다
    var open: String?
    var detailWidth: CGFloat = 440
    var close: () -> Void = {}
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var rail: Rail
    @ViewBuilder var main: Main
    @ViewBuilder var detail: Detail
    @Environment(Desk.self) private var desk

    var body: some View {
        Panel {
            GeometryReader { g in
                VStack(spacing: 0) {
                    HeadBar {
                        Text(title).font(.system(size: 20, weight: .bold)).foregroundStyle(C.ink).lineLimit(1).fixedSize()
                        if !tabs.isEmpty { UnderTabs(tabs: tabs, tab: tab, pick: pick) }
                    } trailing: { trailing }
                    HStack(spacing: 0) {
                        // 좁은 창에서 상세가 열리면 조절 칸은 접는다(웹 1256 미만)
                        if railed, open == nil || g.size.width >= 1000 {
                            ScrollView { VStack(alignment: .leading, spacing: 34) { rail }.padding(.horizontal, 22).padding(.top, 24).padding(.bottom, 40) }
                                .scrollIndicators(.never).frame(width: 277)
                                .transition(.move(edge: .leading).combined(with: .opacity))
                            Rectangle().fill(C.line).frame(width: 1)
                        }
                        main.frame(maxWidth: .infinity, maxHeight: .infinity)
                        if let open {
                            detail.id(open).frame(width: min(detailWidth, g.size.width - 40)).background(C.sheet)
                                .overlay(alignment: .leading) { Rectangle().fill(C.line).frame(width: 1) }
                                .shadow(color: Themes.shared.now.shade, radius: 18, x: -6)
                                .transition(.move(edge: .trailing))
                                .zIndex(2)
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
            }
        }
        .animation(.glide, value: open != nil)
        .onChange(of: open, initial: true) { desk.closer = open == nil ? nil : close }
        .onDisappear { desk.closer = nil }
    }
}

extension Board where Detail == EmptyView {
    init(title: String, tabs: [TabItem] = [], tab: String = "", pick: @escaping (String) -> Void = { _ in }, railed: Bool = false,
         @ViewBuilder trailing: () -> Trailing, @ViewBuilder rail: () -> Rail, @ViewBuilder main: () -> Main) {
        self.init(title: title, tabs: tabs, tab: tab, pick: pick, railed: railed, open: nil, trailing: trailing, rail: rail, main: main) { EmptyView() }
    }
}

/// 판 바탕: 흰 판(기본) 또는 뒤가 비치는 재질(계절 · 그림)
struct Panel<V: View>: View {
    var radius: CGFloat = 20
    @ViewBuilder var content: V
    var body: some View {
        let t = Themes.shared.now
        content.frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { if t.kind == .plain { t.panel } else { ZStack { Rectangle().fill(.ultraThinMaterial); t.panel } } }
            .clipShape(rr(radius))
            .overlay(rr(radius).strokeBorder(t.frame).allowsHitTesting(false))
    }
}

struct HeadBar<Lead: View, Trailing: View>: View {
    @ViewBuilder var lead: Lead
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(spacing: 22) {
            lead
            Spacer(minLength: 8)
            Cluster { HStack(spacing: 8) { trailing } }
        }
        .padding(.leading, 22).padding(.trailing, 14).frame(height: 56)
        .overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1) }
    }
}

/// 머리 안 밑줄 칸 — 고른 칸으로 줄이 미끄러진다
struct UnderTabs: View {
    let tabs: [TabItem]
    let tab: String
    let pick: (String) -> Void
    @Namespace private var space
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 22) {
                ForEach(tabs) { t in
                    let on = t.id == tab
                    Button { pick(t.id) } label: {
                        HStack(spacing: 5) {
                            Text(t.label)
                            if let n = t.count, n > 0 { Text("\(n)").monospacedDigit().foregroundStyle(C.brandInk) }
                        }
                        .font(.system(size: 16, weight: on ? .semibold : .medium)).foregroundStyle(on ? C.ink : C.muted).lineLimit(1)
                        .frame(height: 56)
                        .overlay(alignment: .bottom) { if on { Rectangle().fill(C.ink).frame(height: 2).matchedGeometryEffect(id: "line", in: space) } }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollIndicators(.never)
        .animation(.timingCurve(0.22, 0.8, 0.2, 1, duration: 0.32), value: tab)
    }
}

// MARK: - 조절 칸

struct RailGroup<Side: View, V: View>: View {
    let title: String
    @ViewBuilder var side: Side
    @ViewBuilder var content: V
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 0) {
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(C.ink)
                Spacer(minLength: 4)
                side
            }
            Cluster(spacing: 4) { VStack(alignment: .leading, spacing: 6) { content } }
        }
    }
}

extension RailGroup where Side == EmptyView {
    init(title: String, @ViewBuilder content: () -> V) { self.init(title: title, side: { EmptyView() }, content: content) }
}

/// 고르기 줄(40 · 모서리 14 = 입력 칸과 같게) — 유리, 고르면 진한 테두리
struct RailRow: View {
    let label: String
    /// 폴더 · 클라이언트 줄의 동그라미
    var mark: Mark?
    struct Mark { let icon: String? }
    var count: Int?
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Icon("AdmCheck", 14).foregroundStyle(on ? C.ink : C.muted).opacity(on ? 1 : 0.45)
                if let mark { Avatar(name: label, url: mark.icon, size: 24) }
                Text(label).font(.system(size: 14, weight: on ? .semibold : .medium)).foregroundStyle(on ? C.ink : C.soft).lineLimit(1)
                Spacer(minLength: 4)
                if let count { Text("\(count)").font(.system(size: 12.5, weight: .medium)).monospacedDigit().foregroundStyle(C.muted) }
            }
            .padding(.horizontal, 14).frame(height: 40)
            .glass(rr(14))
            .overlay(rr(14).strokeBorder(C.dark, lineWidth: 1.5).opacity(on ? 1 : 0).allowsHitTesting(false))
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.16), value: on)
    }
}

/// 옅은 글 단추
struct TextButton: View {
    let label: String
    var size: CGFloat = 12.5
    let action: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: action) { Text(label).font(.system(size: size, weight: .medium)).foregroundStyle(over ? C.ink : C.muted).contentShape(Rectangle()) }
            .buttonStyle(.plain).onHover { over = $0 }
    }
}

// MARK: - 표

private struct RoomKey: EnvironmentKey { static let defaultValue: CGFloat = 1000 }
extension EnvironmentValues {
    /// 표가 쓸 수 있는 폭 — 좁으면 덜 중요한 칸부터 숨긴다
    var room: CGFloat { get { self[RoomKey.self] } set { self[RoomKey.self] = newValue } }
}

/// 표 한 장: 개수 줄 + 머리 + 줄들
struct ListPane<Tools: View, Head: View, Rows: View>: View {
    let count: Int
    /// 비었을 때 글(자료를 받기 전이면 nil)
    var empty: String?
    var loading = false
    var bottom: CGFloat = 32
    /// 여기로 굴러가라
    var jump: Int?
    /// 개수 앞말(있으면 '계정 12', 없으면 '12개')
    var noun: String?
    /// 표 위에 놓는 것
    var lead: AnyView?
    @ViewBuilder var tools: Tools
    @ViewBuilder var head: Head
    @ViewBuilder var rows: Rows

    var body: some View {
        GeometryReader { g in
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if let lead { lead }
                        HStack(spacing: 8) {
                            CountText(count: count, noun: noun)
                            Spacer(minLength: 8)
                            tools
                        }
                        .frame(height: 38)
                        if loading { Loading() } else if count == 0 { Empty(text: empty ?? "") } else {
                            HStack(spacing: 0) { head }
                                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(C.muted).frame(height: 40)
                                .overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1) }
                            // 줄이 적으면 표와 같은 순간에 그린다(늦게 채워지는 틈이 안 보이게)
                            if count <= 60 { VStack(spacing: 0) { rows } } else { LazyVStack(spacing: 0) { rows } }
                        }
                    }
                    .padding(.horizontal, 24).padding(.top, 14).padding(.bottom, bottom)
                    .environment(\.room, g.size.width - 48)
                }
                .onChange(of: jump) { if let jump { withAnimation(.glide) { reader.scrollTo(jump, anchor: .center) } } }
            }
        }
    }
}

struct CountText: View {
    let count: Int
    var noun: String?
    var body: some View {
        let n = Text("\(count)").fontWeight(.bold).foregroundStyle(C.ink)
        Group { if let noun { Text("\(noun) \(n)") } else { Text("\(n)개") } }.font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(C.muted)
    }
}

/// 표 칸 폭: 나머지 전부 · 고정 · 비율
enum CellWidth { case fill, pt(CGFloat), part(CGFloat) }

struct Cell<V: View>: View {
    var width: CellWidth = .fill
    /// 숨기는 차례: 4 = 880 이하 · 3 = 700 이하 · 2 = 540 이하에서 숨김
    var rank = 1
    var align: Alignment = .leading
    @ViewBuilder var content: V
    @Environment(\.room) private var room
    var body: some View {
        if rank == 1 || (rank == 2 && room > 540) || (rank == 3 && room > 700) || (rank == 4 && room > 880) {
            switch width {
            case .fill: content.frame(maxWidth: .infinity, alignment: align).padding(.horizontal, 10)
            case .pt(let w): content.frame(width: w - 20, alignment: align).padding(.horizontal, 10)
            case .part(let p): content.frame(width: max(40, room * p - 20), alignment: align).padding(.horizontal, 10)
            }
        }
    }
}

/// 표 안 동그라미 — 좁으면(540 이하) 숨긴다
struct RowAvatar: View {
    let name: String
    var icon: String?
    @Environment(\.room) private var room
    var body: some View { if room > 540 { Avatar(name: name, url: icon).padding(.trailing, 11) } }
}

/// 표 한 줄(62) — 누르면 상세
struct ListRow<V: View>: View {
    var on = false
    var fresh = false
    var order = 0
    var height: CGFloat = 62
    let action: () -> Void
    @ViewBuilder var cells: V
    @State private var over = false
    var body: some View {
        HStack(spacing: 0) { cells }
            .lineLimit(1).frame(height: height).frame(maxWidth: .infinity)
            .overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1).opacity(0.7) }
            .background(rr(12).fill(fresh ? C.brandSoft : on ? C.on : over ? C.hover : .clear).padding(.horizontal, -8))
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
            .onHover { over = $0 }
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
            .modifier(Rise(order: order))
    }
}

/// 처음 뜰 때 흐림 + 아래에서 8 위로, 30ms 차례로
struct Rise: ViewModifier {
    let order: Int
    @State private var shown = false
    func body(content: Content) -> some View {
        content.opacity(shown ? 1 : 0).offset(y: shown ? 0 : 8).blur(radius: shown ? 0 : 3)
            .onAppear {
                guard !shown else { return }
                if order > 16 || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { shown = true } else { withAnimation(.glide.delay(Double(order) * 0.03)) { shown = true } }
            }
    }
}

/// 표 안 글 두 줄: 굵은 이름 + 옅은 곁글
struct TwoLine: View {
    let title: String
    var sub: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(C.ink)
            if let sub { Text(sub).font(.system(size: 12.5)).foregroundStyle(C.muted) }
        }
        .lineLimit(1)
    }
}

extension View {
    func cellText(_ weight: Font.Weight = .medium, _ color: Color? = nil) -> some View { font(.system(size: 14, weight: weight)).foregroundStyle(color ?? C.ink).lineLimit(1) }
}

// MARK: - 상세

/// 오른쪽 상세: 머리 52 + 내용 + 아래 단추
struct DetailPane<Tools: View, V: View, Foot: View>: View {
    let title: String
    var state: String?
    let close: () -> Void
    @ViewBuilder var tools: Tools
    @ViewBuilder var content: V
    @ViewBuilder var foot: Foot
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(C.ink).lineLimit(1)
                if let state { Text(state).font(.system(size: 12)).foregroundStyle(C.muted).lineLimit(1) }
                Spacer(minLength: 4)
                Cluster { HStack(spacing: 8) { tools; IconButton(icon: "AdmX", help: "닫기", size: 13, box: 32, tint: C.soft, glass: true, action: close) } }
            }
            .padding(.leading, 20).padding(.trailing, 14).frame(height: 56)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) { content }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 32)
            }
            .scrollIndicators(.automatic)
            if Foot.self != EmptyView.self {
                Cluster { HStack(spacing: 8) { foot } }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 16)
                    .overlay(alignment: .top) { Rectangle().fill(C.line).frame(height: 1) }
            }
        }
    }
}

/// 하단 단추(48 · 알약 · 17/600)
struct FootButton: View {
    let label: String
    var disabled = false
    let action: () -> Void
    var body: some View {
        Button(action: action) { Text(label).frame(maxWidth: .infinity) }.buttonStyle(MainButton(height: 48)).disabled(disabled)
    }
}

/// 상세 안 구역(위 선 + 제목 14/600)
struct DetailSection<V: View>: View {
    let title: String
    var count: Int?
    @ViewBuilder var content: V
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(C.ink)
                if let count { Text("\(count)").font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(C.muted) }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 18)
        .overlay(alignment: .top) { Rectangle().fill(C.line).frame(height: 1) }
        .padding(.top, 4)
    }
}

/// 정보 줄: 이름 92 | 값
struct InfoRow: View {
    let name: String, value: String
    var link: (() -> Void)?
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(name).font(.system(size: 13.5)).foregroundStyle(C.muted).frame(width: 92, alignment: .leading)
            if let link {
                Button(action: link) { Text(value).font(.system(size: 14, weight: .medium)).foregroundStyle(C.brandInk).lineLimit(1) }.buttonStyle(.plain)
            } else {
                Text(value).font(.system(size: 14, weight: .medium)).foregroundStyle(C.ink).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
    }
}
