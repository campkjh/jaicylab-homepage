import AppKit
import SwiftUI

// 테마 — 목록과 값은 웹(src/lib/admin-theme.ts · src/app/admin/admin.css)과 같다. 기본 = 프리티풀 PC 어드민 같은 흰 판.

struct Palette: Identifiable, Equatable {
    enum Kind { case plain, season, picture }
    struct Glow { let x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, color: Color }

    let id: String, name: String
    let kind: Kind
    let dark: Bool
    let glows: [Glow]

    let nsInk: NSColor, nsSoft: NSColor, nsCanvas: NSColor, nsBrand: NSColor
    let canvas: Color, panel: Color, sheet: Color, frame: Color
    let ink: Color, soft: Color, muted: Color
    /// 줄 · 입력칸 테두리 · 옅은 칸 · 눌린 칸 · 고른 줄 · 마우스 올린 줄
    let line: Color, box: Color, fill: Color, press: Color, on: Color, hover: Color
    let main: Color, onMain: Color, dark2: Color
    let brand: Color, onBrand: Color, brandInk: Color, brandSoft: Color
    /// 여러 날 띠 밑(칸 선이 비치지 않게)
    let band: Color
    let shade: Color

    static func == (a: Palette, b: Palette) -> Bool { a.id == b.id }

    private init(_ id: String, _ name: String, _ kind: Kind, dark: Bool = false, ink i: UInt32, soft s: UInt32, muted m: UInt32, canvas c: UInt32, brand b: UInt32,
                 onMain o: UInt32 = 0xFFFFFF, panel p: Color? = nil, sheet sh: UInt32? = nil, glows: [Glow] = []) {
        self.id = id; self.name = name; self.kind = kind; self.dark = dark; self.glows = glows
        let k = NSColor(admHex: i), ca = NSColor(admHex: c), br = NSColor(admHex: b), color = { (n: NSColor) in Color(nsColor: n) }
        let tint = { (a: CGFloat) in Color(nsColor: k.withAlphaComponent(a)) }
        let white = { (a: CGFloat) in Color(nsColor: NSColor.white.withAlphaComponent(a)) }
        nsInk = k; nsSoft = NSColor(admHex: s); nsCanvas = ca; nsBrand = br
        canvas = color(ca); ink = color(k); soft = color(nsSoft); muted = color(NSColor(admHex: m)); brand = color(br)
        onBrand = color(NSColor(admHex: o)); onMain = onBrand
        if kind == .plain {
            let hex = { (h: UInt32) in Color(nsColor: NSColor(admHex: h)) }
            panel = .white; sheet = .white; band = .white; frame = hex(0xF1F1F4)
            line = hex(0xF1F1F4); box = hex(0xE9E9EE); fill = hex(0xF2F2F5); press = hex(0xE9E9EE); on = hex(0xF1F1F3); hover = tint(0.045)
            main = hex(0x33333D); dark2 = hex(0x33333D); brandInk = hex(0x2272EB); brandSoft = hex(0xE8F3FF)
            shade = Color(nsColor: NSColor(admHex: 0x14183C, alpha: 0.10))
        } else {
            let mixed = sh.map { NSColor(admHex: $0) } ?? NSColor.white.blended(withFraction: 0.12, of: ca)!
            sheet = color(mixed)
            band = sh != nil ? sheet : color(NSColor.white.blended(withFraction: 0.18, of: ca)!)
            panel = p ?? white(kind == .picture ? 0.86 : 0.8)
            frame = white(dark ? 0.11 : 0.8)
            line = tint(dark ? 0.10 : 0.09); box = tint(0.15); fill = tint(0.07); press = tint(0.12); on = tint(0.08); hover = tint(0.06)
            main = brand; dark2 = ink; brandInk = brand; brandSoft = Color(nsColor: br.withAlphaComponent(0.15))
            shade = dark ? Color.black.opacity(0.4) : tint(0.16)
        }
    }

    private static func glow(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: UInt32, _ a: CGFloat = 1) -> Glow { Glow(x: x, y: y, w: w, h: h, color: Color(nsColor: NSColor(admHex: c, alpha: a))) }
    private static func season(_ id: String, _ name: String, _ ink: UInt32, _ soft: UInt32, _ muted: UInt32, _ canvas: UInt32, _ brand: UInt32, _ right: UInt32, _ left: UInt32) -> Palette {
        Palette(id, name, .season, ink: ink, soft: soft, muted: muted, canvas: canvas, brand: brand, glows: [glow(id == "pepero" ? 0.8 : 0.82, 0, 0.6, 0.5, right), glow(0.08, 0.4, 0.5, 0.5, left)])
    }
    private static func picture(_ id: String, _ name: String, _ canvas: UInt32, _ brand: UInt32) -> Palette {
        Palette(id, name, .picture, ink: 0x22262E, soft: 0x454D59, muted: 0x6B7583, canvas: canvas, brand: brand)
    }
    private static func rgba(_ r: Double, _ g: Double, _ b: Double, _ a: Double) -> Color { Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: a) }

    static let all: [Palette] = [
        Palette("plain", "기본", .plain, ink: 0x2B2B33, soft: 0x4E4E58, muted: 0x85858F, canvas: 0xF9F9FA, brand: 0x3182F6),
        Palette("winter", "설원 밤", .season, dark: true, ink: 0xEEF3FB, soft: 0xC3CFE5, muted: 0x8F9EC0, canvas: 0x0B1226, brand: 0x79B8EC, onMain: 0x0B1226, panel: rgba(24, 34, 64, 0.72), sheet: 0x18223F,
                glows: [glow(0.78, 0.06, 0.6, 0.46, 0x7AA0EC, 0.26), glow(0.12, 0.3, 0.52, 0.5, 0x4A6CC8, 0.24)]),
        season("pepero", "빼빼로 데이", 0x4A2F2A, 0x7D5148, 0xA27A72, 0xFDEEF1, 0xE05A7D, 0xFFD3DF, 0xFFE4CF),
        season("halloween", "할로윈", 0x2B2538, 0x5C5273, 0x7F7596, 0xECE7F5, 0xDD6410, 0xD3C3F2, 0xFFDCC0),
        season("autumn", "가을 산", 0x3D3023, 0x71604A, 0x917A5A, 0xF7EAD0, 0xCD6414, 0xFFD79C, 0xF6D3B4),
        season("leaf", "낙엽 해변", 0x3D3023, 0x71604A, 0x917A5A, 0xF7EAD0, 0xCD6414, 0xFFD9A8, 0xCFE6E6),
        season("summer", "여름 바다", 0x3D3527, 0x6F6350, 0x8D7F64, 0xF9F0D9, 0x0890AB, 0xBDEBF5, 0xFFEAB3),
        picture("basic", "맑은 하늘", 0xE8F0FF, 0x2272EB),
        picture("sakura", "벚꽃", 0xFFF0F4, 0xD43F6A),
        picture("ocean", "바다", 0xE4F4FB, 0x0F78B0),
        picture("matcha", "말차", 0xEEF7EC, 0x337A3D),
        picture("peach", "복숭아", 0xFFF0EE, 0xD14B3F),
        Palette("starry", "밤하늘", .picture, dark: true, ink: 0xF4F0FF, soft: 0xD8CFF5, muted: 0xAC9FD8, canvas: 0x1D0F4A, brand: 0xB9A1FF, onMain: 0x1D0F4A, panel: rgba(36, 21, 86, 0.8), sheet: 0x2A1A63),
        picture("snow", "겨울", 0xF0F5FA, 0xC43C3C),
        picture("ink", "먹색", 0xEEEFF5, 0x3D4260),
        picture("cocoa", "코코아", 0xF8EEE3, 0x94561F),
        picture("mint", "민트", 0xE6F7F4, 0x08806F),
    ]
}

/// 고른 테마 — 색을 읽는 화면은 바뀌면 저절로 다시 그린다
@Observable
final class Themes {
    static let shared = Themes()
    var now = Palette.all.first { $0.id == UserDefaults.standard.string(forKey: "theme") } ?? Palette.all[0] {
        didSet {
            UserDefaults.standard.set(now.id, forKey: "theme")
            dress()
        }
    }
    func dress() { NSApp.appearance = NSAppearance(named: now.dark ? .darkAqua : .aqua) }

    private static var kept: [String: NSImage] = [:]
    /// 앱 안에 묶어 둔 그림(theme/… · menu/… · scene/…)
    static func art(_ path: String) -> NSImage? {
        if let hit = kept[path] { return hit }
        guard let image = Bundle.main.resourceURL.flatMap({ NSImage(contentsOf: $0.appendingPathComponent(path)) }) else { return nil }
        kept[path] = image
        return image
    }
}

/// 창 바탕 — 그림 또는 옅은 빛 두 점
struct Backdrop: View {
    var body: some View {
        let t = Themes.shared.now
        GeometryReader { g in
            ZStack {
                t.canvas
                if t.kind == .picture, let i = Themes.art("theme/\(t.id).jpg") {
                    Image(nsImage: i).resizable().scaledToFill().frame(width: g.size.width, height: g.size.height).clipped()
                }
                ForEach(t.glows.indices, id: \.self) { n in
                    let q = t.glows[n]
                    Ellipse().fill(EllipticalGradient(colors: [q.color, q.color.opacity(0)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.35))
                        .frame(width: g.size.width * q.w * 2, height: g.size.height * q.h * 2)
                        .position(x: g.size.width * q.x, y: g.size.height * q.y)
                }
            }
        }
        .ignoresSafeArea().allowsHitTesting(false)
    }
}
