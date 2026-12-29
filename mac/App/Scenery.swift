import AppKit
import SwiftUI

// 계절 장면 — 그림·자리·속도는 웹 어드민(components/admin/scenes/*.tsx)에서 뽑았다(Resources/scene).
// 움직임은 전부 Core Animation(화면 서버가 돌린다) — SwiftUI 반복 애니메이션은 맥에서 CPU 를 계속 쓴다.

struct Scenery: NSViewRepresentable {
    let theme: String
    /// 고르기 카드 속 그림 — 움직이지 않는다
    var still = false
    /// 화면 아래에서 장면이 차지하는 높이 — 판은 이만큼 위에서 끝난다
    static func height(_ window: CGFloat) -> CGFloat { Themes.shared.now.kind == .season ? (window <= 800 ? 72 : 104) : 0 }
    func makeNSView(context: Context) -> SceneView { SceneView(theme, still: still) }
    func updateNSView(_ v: SceneView, context: Context) {}
}

/// 장면 한 벌(scenes.json)
private struct SceneBook: Decodable {
    struct Strip: Decodable { let name: String, w: CGFloat, h: CGFloat, y: CGFloat, move: Double }
    struct Piece: Decodable { let name: String, w: CGFloat, h: CGFloat, y: CGFloat, at: CGFloat?, right: CGFloat? }
    struct Bird: Decodable { let name: String, w: CGFloat, h: CGFloat, y: CGFloat, secs: Double, alpha: Float }
    struct Fall: Decodable { let name: String, w: CGFloat, h: CGFloat }
    struct Ground: Decodable { let color: String, dot: String, leaf: String? }
    let strips: [Strip], pieces: [Piece], birds: [Bird], fall: [Fall], ground: Ground, stars: Bool, crab: String

    static let all: [String: SceneBook] = Bundle.main.url(forResource: "scenes", withExtension: "json", subdirectory: "scene").flatMap { try? JSONDecoder().decode([String: SceneBook].self, from: Data(contentsOf: $0)) } ?? [:]
}

final class SceneView: NSView {
    private let book: SceneBook?
    private let still: Bool
    private let sky = CALayer(), front = CALayer()
    private var strips: [CALayer] = []
    private let crab = CALayer(), bubble = CALayer(), words = CATextLayer()
    private var laid = CGSize.zero
    private var walk: Timer?
    private var hush: DispatchWorkItem?
    private var mouse: Any?
    private var calm: Bool { still || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    init(_ theme: String, still: Bool = false) {
        self.still = still
        book = SceneBook.all[theme]
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        strips = book?.strips.map { _ in CALayer() } ?? []
        for l in [sky] + strips + [front, crab] { layer?.addSublayer(l) }
        crab.contents = book.flatMap { Self.art($0.crab, CGSize(width: 56, height: 40)) }
        crab.magnificationFilter = .nearest
        crab.anchorPoint = CGPoint(x: 0.5, y: 0)
        crab.bounds = CGRect(x: 0, y: 0, width: 56, height: 40)
        bubble.backgroundColor = NSColor.white.cgColor
        bubble.cornerRadius = 9
        bubble.opacity = 0
        words.foregroundColor = NSColor(admHex: 0x22262E).cgColor
        words.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        words.fontSize = 12
        words.alignmentMode = .center
        bubble.addSublayer(words)
        crab.addSublayer(bubble)
        setAccessibilityElement(false)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    // 꾸밈일 뿐 — 누르기를 막지 않는다
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        walk?.invalidate()
        walk = nil
        if let mouse { NSEvent.removeMonitor(mouse) }
        mouse = nil
        guard window != nil else { return }
        words.contentsScale = window?.backingScaleFactor ?? 2
        walk = Timer.scheduledTimer(withTimeInterval: 7, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.stroll() } }
        mouse = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] e in
            MainActor.assumeIsolated {
                guard let self, e.window === self.window, let now = self.crab.presentation()?.frame, now.contains(self.convert(e.locationInWindow, from: nil)) else { return }
                self.say(Self.poke.randomElement()!)
            }
            return e
        }
    }

    override func layout() {
        super.layout()
        guard bounds.size != laid, bounds.width > 0 else { return }
        let first = laid == .zero
        laid = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let w = bounds.width
        if let book {
            for (l, s) in zip(strips, book.strips) { strip(l, s) }
            foreground(w, book)
            heavens(book)
        }
        crab.position.y = 2
        if first { crab.position.x = w * 0.42 } else { crab.position.x = min(crab.position.x, w - 60) }
        CATransaction.commit()
        if first { stroll() }
    }

    // MARK: 그리기

    private static var cache: [String: CGImage] = [:]
    /// 2배로 그려 둔 그림
    private static func art(_ name: String, _ size: CGSize) -> CGImage? {
        if let hit = cache[name] { return hit }
        guard let image = Themes.art("scene/\(name).svg") else { return nil }
        let out = canvas(size) { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        cache[name] = out
        return out
    }

    private static func canvas(_ size: CGSize, _ draw: (CGContext) -> Void) -> CGImage? {
        guard let c = CGContext(data: nil, width: Int(size.width * 2), height: Int(size.height * 2), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.scaleBy(x: 2, y: 2)
        c.setShouldAntialias(false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        draw(c)
        NSGraphicsContext.restoreGraphicsState()
        return c.makeImage()
    }

    private static func tile(_ c: CGContext, _ name: String, _ size: CGSize, y: CGFloat, width: CGFloat) {
        guard let image = art(name, size) else { return }
        var x: CGFloat = 0
        while x < width { c.draw(image, in: CGRect(x: x, y: y, width: size.width, height: size.height)); x += size.width }
    }

    /// 가로로 이어 붙인 띠(능선 · 안개 · 물결). move = 한 바퀴 도는 초(음수면 왼쪽으로)
    private func strip(_ l: CALayer, _ s: SceneBook.Strip) {
        let slide = s.move == 0 ? 0 : s.w * (s.h > 8 || s.w < 40 ? 2 : 1), size = CGSize(width: bounds.width + slide, height: s.h)
        l.contents = Self.canvas(size) { Self.tile($0, s.name, CGSize(width: s.w, height: s.h), y: 0, width: size.width) }
        l.frame = CGRect(x: 0, y: s.y, width: size.width, height: s.h)
        l.removeAllAnimations()
        guard s.move != 0, !calm else { return }
        l.add(loop("transform.translation.x", from: s.move < 0 ? 0 : -slide, to: s.move < 0 ? -slide : 0, abs(s.move)), forKey: "drift")
    }

    /// 땅 · 나무와 소품을 한 장으로
    private func foreground(_ w: CGFloat, _ b: SceneBook) {
        front.contents = Self.canvas(CGSize(width: w, height: 116)) { c in
            c.setFillColor(Self.color(b.ground.color))
            c.fill(CGRect(x: 0, y: 0, width: w, height: 26))
            c.setFillColor(Self.color(b.ground.dot))
            for y in stride(from: 21.5 as CGFloat, to: 0, by: -9) { for x in stride(from: 7 as CGFloat, to: w, by: 14) { c.fill(CGRect(x: x - 1, y: y - 1, width: 2, height: 2)) } }
            if let leaf = b.ground.leaf {
                c.setFillColor(Self.color(leaf))
                for y in stride(from: 13 as CGFloat, to: -4, by: -17) { for x in stride(from: 24 as CGFloat, to: w, by: 34) { c.fill(CGRect(x: x - 2, y: y - 2, width: 4, height: 4)) } }
            }
            for p in b.pieces where p.y < 90 {
                let x = p.right.map { w - $0 - p.w } ?? (w * (p.at ?? 0)).rounded()
                if let i = Self.art(p.name, CGSize(width: p.w, height: p.h)) { c.draw(i, in: CGRect(x: x, y: p.y, width: p.w, height: p.h)) }
            }
        }
        front.frame = CGRect(x: 0, y: 0, width: w, height: 116)
    }

    private static func color(_ s: String) -> CGColor {
        let v = UInt32(s.dropFirst().prefix(6), radix: 16) ?? 0, a = s.count > 7 ? CGFloat(UInt32(s.suffix(2), radix: 16) ?? 255) / 255 : 1
        return NSColor(admHex: v, alpha: a).cgColor
    }

    /// 해·달 · 별 · 새 · 떨어지는 눈송이와 잎
    private func heavens(_ b: SceneBook) {
        sky.frame = bounds
        sky.sublayers?.forEach { $0.removeFromSuperlayer() }
        let w = bounds.width, h = bounds.height
        func put(_ name: String, _ r: CGRect) -> CALayer {
            let l = CALayer()
            l.contents = Self.art(name, r.size)
            l.frame = r
            sky.addSublayer(l)
            return l
        }
        if b.stars {
            for i in 0..<18 {
                let l = CALayer(), s: CGFloat = i % 3 == 0 ? 2 : 1
                l.backgroundColor = NSColor(admHex: 0xEAF3FF).cgColor
                l.cornerRadius = s / 2
                l.frame = CGRect(x: w * CGFloat((13 + i * 73) % 100) / 100, y: h * (1 - CGFloat((6 + i * 59) % 72) / 100), width: s, height: s)
                l.opacity = 0.5
                sky.addSublayer(l)
                if !calm {
                    let a = loop("opacity", from: 0.25, to: 0.9, 1.8 + Double(i % 5) * 0.5)
                    a.autoreverses = true
                    a.timeOffset = Double(i) * 0.33
                    l.add(a, forKey: "twinkle")
                }
            }
        }
        for p in b.pieces where p.y >= 90 { _ = put(p.name, CGRect(x: w - (p.right ?? 190) - p.w, y: p.y, width: p.w, height: p.h)) }
        guard !calm else { return }
        for (n, q) in b.birds.enumerated() {
            let l = put(q.name, CGRect(x: -60, y: q.y, width: q.w, height: q.h))
            l.opacity = q.alpha
            let a = loop("transform.translation.x", from: 0, to: w + 120, q.secs)
            a.timeOffset = Double(n) * 24 + q.secs * 0.35
            l.add(a, forKey: "fly")
        }
        guard !b.fall.isEmpty else { return }
        for (n, (x, s, t)) in [(0.06, 17.0, 0.0), (0.22, 21, 6), (0.38, 15, 11), (0.57, 19, 3), (0.73, 16, 9), (0.9, 22, 14)].enumerated() {
            let q = b.fall[n % b.fall.count], f = put(q.name, CGRect(x: w * x, y: h + 30, width: q.w, height: q.h))
            let dx = CAKeyframeAnimation(keyPath: "transform.translation.x"), dy = loop("transform.translation.y", from: 0, to: -(h + 60), s), turn = loop("transform.rotation.z", from: 0, to: -6.1, s)
            dx.values = [0, -16, 12, -14, 8]
            let g = CAAnimationGroup()
            dx.duration = s
            g.animations = [dx, dy, turn]
            g.duration = s
            g.repeatCount = .infinity
            g.timeOffset = t
            f.add(g, forKey: "fall")
        }
    }

    private func loop(_ key: String, from: CGFloat, to: CGFloat, _ seconds: Double) -> CABasicAnimation {
        let a = CABasicAnimation(keyPath: key)
        a.fromValue = from
        a.toValue = to
        a.duration = seconds
        a.repeatCount = .infinity
        a.isRemovedOnCompletion = false
        return a
    }

    // MARK: 꽃게

    private static let poke = ["왜 건들여", "응? 왜", "집게 조심해라?", "옆구리 간지럽다니까", "헉 깜짝이야", "노크 먼저 해줄래?", "헤헤 왔구나", "오늘도 와줬네~", "집게 하이파이브!", "등딱지 광나지?", "옆으로 걷는 게 제일 빨라", "오늘 할 일 다 끝냈어?", "따뜻한 코코아 한 잔 어때~", "여기 관리자가 나야"]

    private func stroll() {
        guard !calm, window?.occlusionState.contains(.visible) == true, bubble.opacity == 0, Bool.random() || crab.animation(forKey: "walk") == nil else { return }
        let now = crab.presentation()?.position.x ?? crab.position.x
        let to = CGFloat.random(in: 60...max(61, bounds.width - 180)), time = Double(abs(to - now)) / 42
        let a = CABasicAnimation(keyPath: "position.x")
        a.fromValue = now
        a.toValue = to
        a.duration = time
        let bob = CAKeyframeAnimation(keyPath: "transform.translation.y")
        bob.values = [0, 2, 0]
        bob.calculationMode = .discrete
        bob.duration = 0.32
        bob.repeatCount = Float(time / 0.32)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        crab.position.x = to
        CATransaction.commit()
        crab.add(a, forKey: "walk")
        crab.add(bob, forKey: "bob")
    }

    private func say(_ s: String) {
        let at = crab.presentation()?.position.x ?? crab.position.x
        let w = ceil((s as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium)]).width) + 20
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        crab.removeAllAnimations()
        crab.position.x = at
        words.string = s
        bubble.frame = CGRect(x: 28 - w / 2, y: 48, width: w, height: 26)
        words.frame = CGRect(x: 0, y: 5, width: w, height: 16)
        CATransaction.commit()
        bubble.opacity = 1
        hush?.cancel()
        let end = DispatchWorkItem { [weak self] in self?.bubble.opacity = 0 }
        hush = end
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6, execute: end)
    }
}
