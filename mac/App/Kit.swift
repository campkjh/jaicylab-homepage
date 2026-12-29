import AppKit
import SwiftUI

// 공용 부품 — 색은 고른 테마(Theme.swift), 크기는 웹 어드민(src/app/admin/admin.css 의 .ad-*) 값 그대로.
// 누르는 것 · 치는 칸 · 떠 있는 것 = macOS 26 시스템 리퀴드 글래스. 14~15 에서만 시스템 재질로 대신한다.

enum C {
    private static var t: Palette { Themes.shared.now }
    static var canvas: Color { t.canvas }
    static var sheet: Color { t.sheet }
    static var ink: Color { t.ink }
    static var soft: Color { t.soft }
    static var muted: Color { t.muted }
    static var line: Color { t.line }
    static var box: Color { t.box }
    static var fill: Color { t.fill }
    static var press: Color { t.press }
    static var band: Color { t.band }
    static var on: Color { t.on }
    static var hover: Color { t.hover }
    static var main: Color { t.main }
    static var onMain: Color { t.onMain }
    static var dark: Color { t.dark2 }
    static var brand: Color { t.brand }
    static var onBrand: Color { t.onBrand }
    static var brandInk: Color { t.brandInk }
    static var brandSoft: Color { t.brandSoft }
    static var danger: Color { hex(t.dark ? 0xFCA5A5 : 0xD92D2D) }
    static var red: Color { hex(t.dark ? 0xF87171 : 0xE5484D) }
    static var sat: Color { hex(t.dark ? 0x60A5FA : 0x2563EB) }
    static func hex(_ h: UInt32) -> Color { Color(nsColor: NSColor(admHex: h)) }
}

/// 칩 색(웹 EVENT_COLOR): 점 · 글자(밝은 판은 진하게, 어두운 판은 옅게) · 바탕
struct Tone {
    let dot: Color, text: Color, fill: Color
    private init(_ d: UInt32, _ light: UInt32, _ dark: UInt32, _ a: Double) {
        dot = C.hex(d); text = C.hex(Themes.shared.now.dark ? dark : light); fill = dot.opacity(a)
    }
    static func of(_ name: String?) -> Tone {
        switch name {
        case "blue": Tone(0x3B82F6, 0x1D4ED8, 0xBFDBFE, 0.15)
        case "green": Tone(0x10B981, 0x047857, 0xA7F3D0, 0.15)
        case "red": Tone(0xEF4444, 0xB91C1C, 0xFECACA, 0.15)
        case "amber": Tone(0xF59E0B, 0xA84B06, 0xFDE68A, 0.17)
        case "purple": Tone(0x8B5CF6, 0x6D28D9, 0xDDD6FE, 0.18)
        case "sky": Tone(0x0EA5E9, 0x0369A1, 0xBAE6FD, 0.15)
        case "indigo": Tone(0x6366F1, 0x4338CA, 0xC7D2FE, 0.18)
        case "pink": Tone(0xF472B6, 0xBE185D, 0xFBCFE8, 0.17)
        default: Tone(0x8B93A1, 0x52525B, 0xC9D3E6, 0.17)
        }
    }
    static let choices: [(key: String, label: String)] = [("blue", "파랑"), ("green", "초록"), ("red", "빨강"), ("amber", "노랑"), ("purple", "보라"), ("gray", "회색")]
}

struct Icon: View {
    let name: String
    var size: CGFloat = 16
    init(_ name: String, _ size: CGFloat = 16) { self.name = name; self.size = size }
    var body: some View { Image(name).renderingMode(.template).resizable().scaledToFit().frame(width: size, height: size) }
}

extension Animation {
    /// 웹 어드민 상세가 나오는 느낌
    static let glide = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.44)
}

/// 모서리 규칙 — 글자 단추 = 알약 · 아이콘 단추 = 원 · 입력·고르기 칸 = 44 높이에 14 · 줄 바탕 = 12 · 판 = 20(= 12 + 여백 8)
func rr(_ r: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: r, style: .continuous) }

extension View {
    /// 표가 바뀌면 다시 받는다(처음 뜰 때도 한 번)
    func live(_ tables: [String], _ reload: @escaping () async -> Void) -> some View { modifier(Live(tables: tables, reload: reload)) }
}

private struct Live: ViewModifier {
    let tables: [String]
    let reload: () async -> Void
    @Environment(Desk.self) private var desk
    func body(content: Content) -> some View { content.task(id: desk.stamp(tables)) { await reload() } }
}

// MARK: - 유리

private struct OnGlassKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// 이미 유리 위인가 — 유리 위에는 유리를 또 올리지 않는다
    var onGlass: Bool { get { self[OnGlassKey.self] } set { self[OnGlassKey.self] = newValue } }
}

private struct Glassy<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color?
    let press: Bool
    @Environment(\.onGlass) private var onGlass
    func body(content: Content) -> some View {
        if onGlass {
            content.contentShape(shape).background(tint ?? C.fill, in: shape)
        } else if #available(macOS 26.0, *) {
            content.contentShape(shape).glassEffect(.regular.tint(tint).interactive(press), in: shape)
        } else {
            content.contentShape(shape).background(tint ?? .clear, in: shape).background(.regularMaterial, in: shape).overlay(shape.strokeBorder(C.box))
        }
    }
}

extension View {
    func glass<S: InsettableShape>(_ shape: S, tint: Color? = nil, press: Bool = true) -> some View { modifier(Glassy(shape: shape, tint: tint, press: press)) }

    /// 말풍선 바탕 — macOS 26 은 시스템 유리 그대로
    @ViewBuilder func popoverFace() -> some View {
        if #available(macOS 26.0, *) { environment(\.onGlass, true) } else { background(C.sheet.ignoresSafeArea()) }
    }
}

/// 붙어 있는 유리끼리 한 덩어리로
struct Cluster<V: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: V
    var body: some View {
        if #available(macOS 26.0, *) { GlassEffectContainer(spacing: spacing) { content } } else { content }
    }
}

// MARK: - 단추

/// 단추는 전부 물들이지 않은 시스템 유리 하나 — 색으로 채운 단추는 쓰지 않는다(지우기만 빨간 글자)
struct MainButton: PrimitiveButtonStyle {
    var danger = false
    var height: CGFloat = 32
    func makeBody(configuration: Configuration) -> some View { ButtonFace(danger: danger, height: height, c: configuration) }
}

private struct ButtonFace: View {
    let danger: Bool
    let height: CGFloat
    let c: PrimitiveButtonStyleConfiguration
    @Environment(\.onGlass) private var onGlass
    @Environment(\.isEnabled) private var on

    var body: some View {
        let big = height >= 48
        let label = c.label.font(.system(size: big ? 17 : height < 30 ? 12.5 : 13.5, weight: .semibold)).lineLimit(1).foregroundStyle(danger ? C.danger : C.ink).opacity(on ? 1 : 0.4)
        if #available(macOS 26.0, *), !onGlass {
            // 시스템 단추가 둘레에 12 · 4 씩 자리를 둔다
            Button(role: c.role, action: c.trigger) { label.padding(.horizontal, big ? 4 : 1).frame(height: height - 8) }
                .buttonStyle(.glass).buttonBorderShape(.capsule).tint(nil as Color?)
        } else {
            Button(role: c.role, action: c.trigger) { label.padding(.horizontal, big ? 16 : 13).frame(height: height) }.buttonStyle(Flat(material: !onGlass))
        }
    }

    private struct Flat: ButtonStyle {
        let material: Bool
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.contentShape(Capsule())
                .background(material ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(C.fill), in: Capsule())
                .overlay(Capsule().strokeBorder(material ? C.box : .clear))
                .scaleEffect(configuration.isPressed ? 0.97 : 1).animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        }
    }
}

/// 아이콘 단추. glass = 떠 있거나 머리에 있는 것(유리 동그라미) · 표 안에서 되풀이되는 것은 올리면 옅은 바탕만
struct IconButton: View {
    let icon: String
    var help = ""
    var size: CGFloat = 15
    var box: CGFloat = 28
    var tint: Color = C.muted
    var overTint: Color = C.ink
    var glass = false
    let action: () -> Void
    @State private var over = false

    var body: some View {
        Button(action: action) {
            if glass { face.glass(Circle()) } else { face.background(over ? C.hover : .clear, in: Circle()).contentShape(Rectangle()) }
        }
        .buttonStyle(.plain)
        .onHover { over = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
    private var face: some View { Icon(icon, size).foregroundStyle(over ? overTint : tint).frame(width: box, height: box) }
}

/// 누르는 줄(마우스를 올리면 옅은 바탕)
struct RowStyle: ButtonStyle {
    var on = false
    var radius: CGFloat = 0
    @State private var over = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(rr(radius).fill(on ? C.on : over ? C.hover : .clear))
            .contentShape(Rectangle())
            .onHover { over = $0 }
            .animation(.easeOut(duration: 0.1), value: over)
    }
}

/// 상태표(22 · 모서리 7)
struct Chip: View {
    let text: String
    var tone = "gray"
    var body: some View {
        let t = Tone.of(tone)
        Text(text).font(.system(size: 12, weight: .semibold)).lineLimit(1).foregroundStyle(t.text)
            .padding(.horizontal, 7).frame(height: 22).background(t.fill, in: rr(7)).fixedSize()
    }
}

struct Empty: View {
    let text: String
    var body: some View { Text(text).font(.system(size: 14)).foregroundStyle(C.muted).frame(maxWidth: .infinity).padding(.vertical, 72) }
}

struct Loading: View {
    var body: some View { ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 160) }
}

struct Avatar: View {
    let name: String
    var url: String?
    var size: CGFloat = 36
    @State private var image: NSImage?
    var body: some View {
        ZStack {
            if let image { Image(nsImage: image).resizable().scaledToFill() } else {
                C.fill
                // 사진 주소 대신 이모지 한 글자가 올 수 있다(계정 폴더 · 프로젝트)
                if let url, url.count == 1 { Text(url).font(.system(size: size * 0.54)) } else {
                    Text(String(name.prefix(1))).font(.system(size: size * 0.36, weight: .semibold)).foregroundStyle(C.soft)
                }
            }
        }
        .frame(width: size, height: size).clipShape(Circle())
        .task(id: url) { image = nil; if url?.count != 1, let u = Site.image(url) { image = await Pictures.load(u) } }
    }
}

struct Picture: View {
    let url: String?
    @State private var image: NSImage?
    var body: some View {
        ZStack {
            C.fill
            if let image { Image(nsImage: image).resizable().scaledToFill() }
        }
        .task(id: url) { image = nil; if let u = Site.image(url) { image = await Pictures.load(u) } }
    }
}

// MARK: - 입력 칸

enum Look { case box, soft, bare }

extension View {
    /// 칸 모양: box = 유리 칸 · soft = 옅은 바탕 · bare = 글만(올리면 옅은 바탕)
    func look(_ look: Look, focused: Bool, over: Bool, radius: CGFloat = 14) -> some View { modifier(LookFace(look: look, focused: focused, over: over, radius: radius)) }
}

private struct LookFace: ViewModifier {
    let look: Look, focused: Bool, over: Bool, radius: CGFloat
    func body(content: Content) -> some View {
        let radius = look == .bare ? min(radius, 8) : radius
        Group {
            if look == .box { content.glass(rr(radius), press: false) } else {
                content.background(look == .soft ? C.fill : over || focused ? C.hover : .clear, in: rr(radius)).contentShape(rr(radius))
            }
        }
        .overlay(rr(radius).strokeBorder(C.dark, lineWidth: 1.5).opacity(focused ? 1 : 0).allowsHitTesting(false))
        .animation(.easeOut(duration: 0.14), value: focused)
        .animation(.easeOut(duration: 0.1), value: over)
    }
}

/// 멈추면 저절로 저장되는 한 줄 칸. 밖에서 값이 바뀌면 치고 있지 않을 때만 따라간다.
struct AutoField: View {
    let value: String
    var placeholder = ""
    var look: Look = .box
    var font: Font = .system(size: 14, weight: .medium)
    var height: CGFloat = 44
    var color: Color = C.ink
    /// 숫자만(평소엔 쉼표 찍어 보임)
    var number = false
    var align: TextAlignment = .leading
    let save: (String) -> Void

    @State private var text = ""
    @State private var sent: String?
    @State private var over = false
    @State private var wait: Task<Void, Never>?
    @FocusState private var focused: Bool

    private func shown(_ v: String) -> String { number ? (Int(v).map { $0 == 0 ? "" : AdmTheme.comma($0) } ?? v) : v }

    var body: some View {
        TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(C.muted.opacity(0.7)))
            .textFieldStyle(.plain).font(font).foregroundStyle(color).multilineTextAlignment(align)
            .focused($focused)
            .padding(.horizontal, look == .bare ? 6 : 14).frame(height: height)
            .look(look, focused: focused, over: over)
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
            .onHover { over = $0 }
            .onAppear { text = shown(value) }
            .onChange(of: value) { if !focused { text = shown(value); sent = nil } }
            .onChange(of: text) {
                guard focused else { return }
                wait?.cancel()
                wait = Task { try? await Task.sleep(for: .milliseconds(700)); if !Task.isCancelled { flush() } }
            }
            .onChange(of: focused) {
                if focused { if number { text = Int(value).map { $0 == 0 ? "" : String($0) } ?? value } } else { flush(); if number { text = shown(clean) } }
            }
            .onSubmit { flush(); focused = false }
            .onDisappear { flush() }
    }

    private var clean: String { number ? String(text.filter { $0.isNumber }.prefix(12)) : text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func flush() {
        wait?.cancel()
        wait = nil
        let now = clean
        guard now != (sent ?? value), !(number && (Int(now) ?? 0) == (Int(sent ?? value) ?? 0)) else { return }
        sent = now
        save(now)
    }
}

/// 여러 줄 칸(멈추면 저장)
struct AutoText: View {
    let value: String
    var placeholder = ""
    var look: Look = .box
    var minHeight: CGFloat = 72
    let save: (String) -> Void
    @State private var text = ""
    @State private var sent: String?
    @State private var over = false
    @State private var wait: Task<Void, Never>?
    @FocusState private var focused: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            // 글 높이만큼 저절로 늘어난다
            Text(text.isEmpty ? " " : text + (text.hasSuffix("\n") ? " " : "")).font(.system(size: 14)).lineSpacing(4).padding(.horizontal, 5).opacity(0).frame(maxWidth: .infinity, alignment: .leading)
            if text.isEmpty { Text(placeholder).font(.system(size: 14)).foregroundStyle(C.muted.opacity(0.7)).padding(.leading, 5).allowsHitTesting(false) }
            TextEditor(text: $text).font(.system(size: 14)).lineSpacing(4).foregroundStyle(C.ink).scrollContentBackground(.hidden).scrollDisabled(true).focused($focused)
        }
        .padding(.horizontal, 8).padding(.vertical, 10)
        .frame(minHeight: minHeight, alignment: .topLeading)
        .look(look, focused: focused, over: over)
        .onHover { over = $0 }
        .onAppear { text = value }
        .onChange(of: value) { if !focused { text = value; sent = nil } }
        .onChange(of: text) {
            guard focused else { return }
            wait?.cancel()
            wait = Task { try? await Task.sleep(for: .milliseconds(800)); if !Task.isCancelled { flush() } }
        }
        .onChange(of: focused) { if !focused { flush() } }
        .onDisappear { flush() }
    }

    private func flush() {
        wait?.cancel()
        guard text != (sent ?? value) else { return }
        sent = text
        save(text)
    }
}

/// 그냥 치는 칸(만들기 폼)
struct Input: View {
    let placeholder: String
    @Binding var text: String
    var secure = false
    var height: CGFloat = 44
    var submit: () -> Void = {}
    @State private var over = false
    @FocusState private var focused: Bool
    var body: some View {
        Group {
            if secure { SecureField("", text: $text, prompt: prompt) } else { TextField("", text: $text, prompt: prompt) }
        }
        .textFieldStyle(.plain).font(.system(size: 14, weight: .medium)).foregroundStyle(C.ink).focused($focused).onSubmit(submit)
        .padding(.horizontal, 14).frame(height: height)
        .look(.box, focused: focused, over: over)
        .contentShape(Rectangle()).onTapGesture { focused = true }.onHover { over = $0 }
    }
    private var prompt: Text { Text(placeholder).foregroundStyle(C.muted.opacity(0.8)) }
}

struct Labeled<V: View>: View {
    let label: String
    @ViewBuilder var content: V
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.system(size: 13, weight: .medium)).foregroundStyle(C.muted)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 맥 메뉴

struct Item {
    var title: String
    var symbol: String?
    var swatch: Color?
    var on = false
    var danger = false
    var children: [Item] = []
    var line = false
    var action: () -> Void = {}
    static let divider = Item(title: "", line: true)
}

/// 오른쪽 누르기 메뉴
struct MenuItems: View {
    let items: [Item]
    var body: some View {
        ForEach(items.indices, id: \.self) { i in
            let m = items[i]
            if m.line { Divider() } else if !m.children.isEmpty {
                Menu { MenuItems(items: m.children) } label: { label(m) }
            } else {
                Button(role: m.danger ? .destructive : nil, action: m.action) { label(m) }
            }
        }
    }
    @ViewBuilder private func label(_ m: Item) -> some View {
        if m.on { Label(m.title, systemImage: "checkmark") } else if let c = m.swatch { Label { Text(m.title) } icon: { Image(nsImage: NativeMenu.dot(NSColor(c))) } } else if let s = m.symbol { Label(m.title, systemImage: s) } else { Text(m.title) }
    }
}

/// 누르면 바로 아래에 맥 메뉴가 뜨는 단추
struct MenuButton<L: View>: View {
    let items: () -> [Item]
    @ViewBuilder var label: L
    @State private var anchor = Anchor()
    var body: some View {
        Button { NativeMenu.pop(items(), under: anchor.view) } label: { label.contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .background(AnchorView(anchor: anchor))
    }
}

final class Anchor { weak var view: NSView? }

struct AnchorView: NSViewRepresentable {
    let anchor: Anchor
    func makeNSView(context: Context) -> NSView { let v = NSView(); anchor.view = v; return v }
    func updateNSView(_ v: NSView, context: Context) { anchor.view = v }
}

@MainActor
enum NativeMenu {
    private final class Target: NSObject {
        let action: () -> Void
        init(_ a: @escaping () -> Void) { action = a }
        @objc func go() { action() }
    }

    static func dot(_ color: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 12, height: 12), flipped: false) { r in
            color.setFill()
            NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 4).fill()
            return true
        }
    }

    static func build(_ items: [Item]) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for m in items {
            if m.line { menu.addItem(.separator()); continue }
            let i = NSMenuItem(title: m.title, action: nil, keyEquivalent: "")
            i.state = m.on ? .on : .off
            if let c = m.swatch { i.image = dot(NSColor(c)) } else if let s = m.symbol { i.image = NSImage(systemSymbolName: s, accessibilityDescription: nil) }
            if m.danger { i.attributedTitle = NSAttributedString(string: m.title, attributes: [.foregroundColor: NSColor.systemRed, .font: NSFont.menuFont(ofSize: 0)]) }
            if m.children.isEmpty {
                let t = Target(m.action)
                i.target = t
                i.representedObject = t
                i.action = #selector(Target.go)
            } else { i.submenu = build(m.children) }
            menu.addItem(i)
        }
        return menu
    }

    static func pop(_ items: [Item], under view: NSView?) {
        #if DEBUG
        if Control.choose(items) { return }
        #endif
        guard let view, view.window != nil else { return }
        let menu = build(items)
        menu.minimumWidth = view.bounds.width
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.isFlipped ? view.bounds.height + 5 : -5), in: view)
    }
}

/// 고르는 칸(웹 select)
struct SelectBox: View {
    let options: [(key: String, label: String)]
    let current: String
    var look: Look = .box
    var height: CGFloat = 44
    var size: CGFloat = 14
    var placeholder = "선택"
    let pick: (String) -> Void
    @State private var over = false
    var body: some View {
        MenuButton(items: { options.map { o in Item(title: o.label, on: o.key == current) { if o.key != current { pick(o.key) } } } }) {
            HStack(spacing: 6) {
                Text(options.first { $0.key == current }?.label ?? placeholder).font(.system(size: size, weight: .medium)).foregroundStyle(C.ink).lineLimit(1)
                Spacer(minLength: 2)
                Icon("AdmArrowDown", 17).foregroundStyle(C.muted)
            }
            .padding(.leading, look == .bare ? 6 : 14).padding(.trailing, look == .bare ? 4 : 9).frame(height: height)
            .look(look, focused: false, over: over)
        }
        .onHover { over = $0 }
    }
}

/// 날짜 칸 — 누르면 달력이 뜬다
struct DateBox: View {
    let value: String?
    var look: Look = .box
    var height: CGFloat = 44
    var placeholder = "날짜"
    var from: String?
    var clearable = true
    var compact = false
    let pick: (String?) -> Void
    @State private var open = false
    @State private var over = false
    var body: some View {
        HStack(spacing: 2) {
            Button { open = true } label: {
                Text(value.map { compact ? Day.short($0) : Day.long($0) } ?? placeholder)
                    .font(.system(size: 14, weight: .medium)).monospacedDigit().foregroundStyle(value == nil ? C.muted.opacity(0.8) : C.ink).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading).frame(height: height).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if clearable, value != nil, over { IconButton(icon: "AdmX", help: "지우기", size: 11, box: 22) { pick(nil) } }
        }
        .padding(.leading, look == .bare ? 6 : 14).padding(.trailing, 7)
        .look(look, focused: open, over: over)
        .onHover { over = $0 }
        .popover(isPresented: $open, arrowEdge: .bottom) {
            CalendarPopover(value: value ?? from ?? Day.today, from: from) { pick($0); open = false }
        }
    }
}

/// 작은 달력(한 달 · 일요일부터)
struct CalendarPopover: View {
    let value: String
    var from: String?
    let pick: (String) -> Void
    @State private var ym = ""
    var body: some View {
        let g = Day.grid(ym.isEmpty ? String(value.prefix(7)) : ym)
        VStack(spacing: 8) {
            HStack {
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(C.ink)
                Spacer()
                IconButton(icon: "WebBack", help: "지난달", size: 18, box: 24) { ym = Day.shift(ym: ym, -1) }
                IconButton(icon: "AdmChevron", help: "다음 달", size: 18, box: 24) { ym = Day.shift(ym: ym, 1) }
            }
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(Day.names[i]).font(.system(size: 11, weight: .medium)).foregroundStyle(i == 0 ? C.red : i == 6 ? C.sat : C.muted).frame(width: 32, height: 20)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 0), count: 7), spacing: 2) {
                ForEach(0..<(g.weeks * 7), id: \.self) { i in
                    let d = Day.add(g.start, i)
                    let off = from.map { d < $0 } ?? false
                    Button { pick(d) } label: {
                        Text("\(Int(d.suffix(2)) ?? 0)").font(.system(size: 13, weight: d == value ? .semibold : .regular)).monospacedDigit()
                            .foregroundStyle(d == value ? C.ink : off || !d.hasPrefix(ym) ? C.muted.opacity(0.5) : d == Day.today ? C.brandInk : C.ink)
                            .frame(width: 30, height: 30)
                            .background(d == value ? C.on : .clear, in: Circle()).overlay(Circle().strokeBorder(C.dark, lineWidth: 1.5).opacity(d == value ? 1 : 0))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).disabled(off)
                }
            }
        }
        .padding(14).frame(width: 252).popoverFace()
        .onAppear { ym = String(value.prefix(7)) }
    }
    private var title: String {
        let p = ym.split(separator: "-").compactMap { Int($0) }
        return p.count == 2 ? "\(p[0])년 \(p[1])월" : ""
    }
}

/// 시간 칸 'HH:mm'
struct TimeBox: View {
    let value: String?
    var look: Look = .box
    var height: CGFloat = 44
    let pick: (String?) -> Void
    @State private var open = false
    @State private var over = false
    var body: some View {
        HStack(spacing: 2) {
            Button { open = true } label: {
                Text(value ?? "없음").font(.system(size: 14, weight: .medium)).monospacedDigit().foregroundStyle(value == nil ? C.muted.opacity(0.8) : C.ink)
                    .frame(maxWidth: .infinity, alignment: .leading).frame(height: height).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if value != nil, over { IconButton(icon: "AdmX", help: "지우기", size: 11, box: 22) { pick(nil) } }
        }
        .padding(.leading, look == .bare ? 6 : 14).padding(.trailing, 7)
        .look(look, focused: open, over: over)
        .onHover { over = $0 }
        .popover(isPresented: $open, arrowEdge: .bottom) {
            let p = (value ?? "10:00").split(separator: ":").compactMap { Int($0) }
            let h = p.first ?? 10, m = p.count > 1 ? p[1] : 0
            HStack(alignment: .top, spacing: 12) {
                grid(Array(0..<24), 6, on: h, label: { "\($0)시" }) { pick(String(format: "%02d:%02d", $0, m)) }
                Rectangle().fill(C.line).frame(width: 1)
                grid(Array(stride(from: 0, to: 60, by: 5)), 3, on: m, label: { String(format: "%02d분", $0) }) { pick(String(format: "%02d:%02d", h, $0)); open = false }
            }
            .fixedSize().padding(14).popoverFace()
        }
    }
    private func grid(_ all: [Int], _ cols: Int, on: Int, label: @escaping (Int) -> String, tap: @escaping (Int) -> Void) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(44), spacing: 4), count: cols), spacing: 4) {
            ForEach(all, id: \.self) { n in
                Button { tap(n) } label: {
                    Text(label(n)).font(.system(size: 12, weight: n == on ? .semibold : .regular)).monospacedDigit().foregroundStyle(n == on ? C.ink : C.soft)
                        .frame(width: 44, height: 28).background(C.fill, in: Capsule()).overlay(Capsule().strokeBorder(C.dark, lineWidth: 1.5).opacity(n == on ? 1 : 0)).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// 찾기 칸
struct SearchBox: View {
    let placeholder: String
    @Binding var text: String
    @Environment(Desk.self) private var desk
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 8) {
            Icon("AdmSearch", 15).foregroundStyle(C.muted)
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(C.muted.opacity(0.8))).textFieldStyle(.plain).font(.system(size: 14, weight: .medium)).foregroundStyle(C.ink).focused($focused)
            if !text.isEmpty { IconButton(icon: "AdmX", help: "지우기", size: 11, box: 22) { text = "" } }
        }
        .padding(.leading, 14).padding(.trailing, 9).frame(height: 44)
        .look(.box, focused: focused, over: false)
        .onTapGesture { focused = true }
        .onChange(of: desk.findTick) { focused = true }
    }
}

/// 여러 줄 치는 칸(만들기 폼)
struct Area: View {
    @Binding var text: String
    var placeholder = ""
    var lines: ClosedRange<Int> = 2...8
    @FocusState private var focused: Bool
    var body: some View {
        TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(C.muted.opacity(0.8)), axis: .vertical).textFieldStyle(.plain).font(.system(size: 14, weight: .medium)).lineSpacing(4).lineLimit(lines).foregroundStyle(C.ink).focused($focused)
            .onKeyPress(.return) { NSApp.sendAction(#selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)), to: nil, from: nil); return .handled }
            .padding(.horizontal, 14).padding(.vertical, 12).look(.box, focused: focused, over: false).onTapGesture { focused = true }
    }
}

/// 사진 고르기 창
@MainActor
func choosePictures(many: Bool = true, _ done: @escaping ([NSImage]) -> Void) {
    #if DEBUG
    if let i = Control.picture() { return done([i]) }
    #endif
    let p = NSOpenPanel()
    p.allowedContentTypes = [.image]
    p.allowsMultipleSelection = many
    p.begin { if $0 == .OK { done(p.urls.compactMap { NSImage(contentsOf: $0) }) } }
}

@MainActor
func choosePicture(_ done: @escaping (NSImage) -> Void) { choosePictures(many: false) { if let i = $0.first { done(i) } else { Desk.shared.say("이 사진은 열 수 없어요.", bad: true) } } }

func openLink(_ link: String) {
    let s = link.contains("://") ? link : "https://\(link)"
    guard let u = URL(string: s), ["http", "https"].contains(u.scheme?.lowercased() ?? "") else { return }
    NSWorkspace.shared.open(u)
}
