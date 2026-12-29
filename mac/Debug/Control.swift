import AppKit
import SwiftUI

// 시험 통로(개발판에만 들어간다 · build.sh debug). JL_CONTROL 파일에 한 줄씩 적힌 일을 이 창에만 한다 — 화면 앞으로 나오지도, 마우스를 움직이지도 않는다.
//   page 이름 | click x y | dbl x y | right x y | move x y | drag x1 y1 x2 y2 | type 글 | key 이름[+cmd] | scroll x y dy | size w h | shot 파일 | wait 초 | sign 켬

@MainActor
enum Control {
    private static var done = 0
    private static var path = ""
    private static var window: NSWindow? { NSApp.windows.first { $0.identifier?.rawValue.contains("main") == true } ?? NSApp.windows.first { $0.canBecomeMain } }

    private static var pick: String?
    static func choose(_ items: [Item]) -> Bool {
        guard let name = pick else { return false }
        pick = nil
        func find(_ all: [Item]) -> Item? { all.first { $0.title == name && $0.children.isEmpty } ?? all.lazy.compactMap { find($0.children) }.first }
        guard let i = find(items) else { NSLog("메뉴에 없음: \(name) / \(items.map(\.title))"); return true }
        i.action()
        return true
    }

    /// 다음 '사진 고르기' 에서 창 대신 쓸 그림
    private static var photo: String?
    static func picture() -> NSImage? { defer { photo = nil }; return photo.flatMap { NSImage(contentsOfFile: $0) } }

    /// 다음 '파일 넣기' 에서 창 대신 쓸 파일
    private static var paper: String?
    static func file() -> URL? { defer { paper = nil }; return paper.map { URL(fileURLWithPath: $0) } }

    /// 다음 'PDF 저장' 이 창 대신 쓸 자리
    private static var target: String?
    static func saved() -> String? { defer { target = nil }; return target }

    static func start() {
        guard let p = ProcessInfo.processInfo.environment["JL_CONTROL"] else { return }
        path = p
        if ProcessInfo.processInfo.environment["JL_ASIS"] == nil { pretendActive() }
        Task {
            while true {
                // 늘 다른 창들 뒤에 · 쓰는 사람의 마우스는 받지 않는다(시험 누름은 sendEvent 라 상관없음)
                for w in NSApp.windows where w.level == .normal { w.level = NSWindow.Level(-1); w.ignoresMouseEvents = true; if w === window { pretendKey(w) } }
                let lines = ((try? String(contentsOfFile: p, encoding: .utf8)) ?? "").split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init)
                if lines.count < done { done = 0 }
                while done < lines.count {
                    let l = lines[done]
                    done += 1
                    let r = await run(l)
                    let h = FileHandle(forWritingAtPath: p + ".out") ?? { FileManager.default.createFile(atPath: p + ".out", contents: nil); return FileHandle(forWritingAtPath: p + ".out")! }()
                    h.seekToEndOfFile()
                    h.write(Data("\(done) \(r)\n".utf8))
                    try? h.close()
                }
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    /// 뒤에 떠 있는 채로도 활성 창처럼 눌리고 쳐지게(개발판에서만) — 쓰는 사람 화면을 뺏지 않는다
    private static func pretendActive() {
        let yes: @convention(block) (AnyObject) -> Bool = { _ in true }
        for (c, name) in [(NSWindow.self as AnyClass, "isKeyWindow"), (NSWindow.self, "isMainWindow"), (NSApplication.self, "isActive"), (NSWindow.self, "_hasActiveAppearance"), (NSWindow.self, "hasKeyAppearance"), (NSWindow.self, "hasMainAppearance"), (NSWindow.self, "_hasKeyAppearance"), (NSWindow.self, "_hasMainAppearance")] {
            if let m = class_getInstanceMethod(c, NSSelectorFromString(name)) { method_setImplementation(m, imp_implementationWithBlock(yes)) }
        }
    }

    /// 메뉴 단축키(⌘A …)가 이 창으로 가게
    private static func pretendKey(_ w: NSWindow) {
        let me: @convention(block) (AnyObject) -> NSWindow? = { [weak w] _ in w }
        for name in ["keyWindow", "mainWindow"] { if let m = class_getInstanceMethod(NSApplication.self, NSSelectorFromString(name)) { method_setImplementation(m, imp_implementationWithBlock(me)) } }
    }

    /// 눌릴 자리에 있는 부품이 '첫 누름'도 받게
    private static var eased: Set<ObjectIdentifier> = []
    private static func ease(_ w: NSWindow, _ p: NSPoint) {
        let first: @convention(block) (AnyObject, NSEvent?) -> Bool = { _, _ in true }
        var v = w.contentView?.superview?.hitTest(p)
        while let x = v {
            let c: AnyClass = type(of: x)
            if eased.insert(ObjectIdentifier(c)).inserted {
                let sel = #selector(NSView.acceptsFirstMouse(for:)), imp = imp_implementationWithBlock(first)
                if !class_addMethod(c, sel, imp, "B@:@"), let m = class_getInstanceMethod(c, sel) { method_setImplementation(m, imp) }
            }
            v = x.superview
        }
    }

    private static func run(_ l: String) async -> String {
        let a = l.split(separator: " ", maxSplits: 1).map(String.init)
        let n = (a.count > 1 ? a[1] : "").split(separator: " ").compactMap { Double($0) }
        guard let w = window else { return "창 없음" }
        func at(_ i: Int) -> NSPoint { NSPoint(x: n[i], y: w.contentView!.bounds.height - n[i + 1]) }
        switch a[0] {
        case "page":
            guard let p = Page(rawValue: a[1]) else { return "없는 화면" }
            Desk.shared.page = p
        case "click" where n.count == 2: ease(w, at(0)); await click(w, at(0), 1)
        case "pop" where n.count == 2:   // 떠 있는 말풍선 안을 누른다(왼쪽 위 기준)
            guard let q = NSApp.windows.last(where: { $0.isVisible && $0 !== w && String(describing: type(of: $0)).contains("Popover") }), let v = q.contentView else { return "말풍선 없음" }
            let p = NSPoint(x: n[0], y: v.bounds.height - n[1])
            ease(q, p); await click(q, p, 1)
            return "됨 \(v.bounds.size)"
        case "dbl" where n.count == 2: await click(w, at(0), 1); await click(w, at(0), 2)
        case "move" where n.count == 2: hover(w, at(0))
        case "drag" where n.count == 4:
            ease(w, at(0))
            hover(w, at(0))
            send(w, .leftMouseDown, at(0), 1)
            for i in 1...12 {
                let k = CGFloat(i) / 12, p = at(0), q = at(2)
                try? await Task.sleep(for: .milliseconds(16))
                send(w, .leftMouseDragged, NSPoint(x: p.x + (q.x - p.x) * k, y: p.y + (q.y - p.y) * k), 1)
            }
            send(w, .leftMouseUp, at(2), 1)
        case "type":
            guard let v = w.firstResponder as? NSTextView else { return "치는 칸 없음" }
            for c in l.dropFirst(5) { v.insertText(String(c), replacementRange: v.selectedRange()) }
        case "all": (w.firstResponder as? NSTextView)?.selectAll(nil)
        case "key": key(w, a[1])
        case "scroll" where n.count == 3:
            // 뒤에 있는 창에는 진짜 휠이 안 가므로 받는 자리에 바로 넣는다
            hover(w, at(0))
            func find(_ v: NSView?) -> WheelSteps.Catcher? { v.flatMap { v in v as? WheelSteps.Catcher ?? v.subviews.lazy.compactMap { find($0) }.first } }
            if find(w.contentView)?.take(-n[2], at: at(0)) == true { return "달 넘김" }
            var v = w.contentView?.superview?.hitTest(at(0))
            while let x = v, !(x is NSScrollView) { v = x.superview }
            guard let s = v as? NSScrollView, let d = s.documentView else { return "내릴 것 없음" }
            let max = Swift.max(0, d.frame.height - s.contentView.bounds.height)
            s.contentView.scroll(to: NSPoint(x: s.contentView.bounds.minX, y: min(max, Swift.max(0, s.contentView.bounds.minY - n[2]))))
            s.reflectScrolledClipView(s.contentView)
        case "size" where n.count == 2: w.setContentSize(NSSize(width: n[0], height: n[1]))
        case "wait": try? await Task.sleep(for: .seconds(n.first ?? 0.5))
        case "shot": return shot(w, a[1])
        case "pick": pick = a[1]   // 다음에 뜰 맥 메뉴에서 이 이름을 고른다
        case "photo": photo = a[1]   // 다음에 고를 사진
        case "file": paper = a.dropFirst().joined(separator: " ")   // 다음에 넣을 파일
        case "save": target = a[1]
        case "theme":
            guard let p = Palette.all.first(where: { $0.id == a[1] }) else { return "없는 테마" }
            Themes.shared.now = p
        case "sheet": Desk.shared.closeSheet()
        case "state": return "page=\(Desk.shared.page) toast=\(Desk.shared.toast?.text ?? "-") ask=\(Desk.shared.ask?.title ?? "-") size=\(w.contentView!.bounds.size)"
        default: return "모르는 말: \(l)"
        }
        return "됨"
    }

    private static func send(_ w: NSWindow, _ t: NSEvent.EventType, _ p: NSPoint, _ count: Int) {
        if let e = NSEvent.mouseEvent(with: t, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: count, pressure: 1) { NSApp.sendEvent(e) }
    }

    private static func hover(_ w: NSWindow, _ p: NSPoint) { send(w, .mouseMoved, p, 0) }

    private static func click(_ w: NSWindow, _ p: NSPoint, _ count: Int) async {
        // 맥 메뉴처럼 눌러 두는 창이 뜨면 mouseDown 이 안 돌아오므로 떼기를 먼저 줄에 넣는다
        if let up = NSEvent.mouseEvent(with: .leftMouseUp, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime + 0.05, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: count, pressure: 0) { NSApp.postEvent(up, atStart: false) }
        send(w, .leftMouseDown, p, count)
        try? await Task.sleep(for: .milliseconds(90))
    }

    private static func key(_ w: NSWindow, _ s: String) {
        let p = s.split(separator: "+").map(String.init)
        let names: [String: (UInt16, String)] = ["return": (36, "\r"), "esc": (53, "\u{1b}"), "tab": (48, "\t"), "delete": (51, "\u{7f}"), "space": (49, " "), "left": (123, "\u{F702}"), "right": (124, "\u{F703}"), "down": (125, "\u{F701}"), "up": (126, "\u{F700}")]
        let k = names[p[0]] ?? (0, p[0])
        var m: NSEvent.ModifierFlags = []
        if p.contains("cmd") { m.insert(.command) }
        if p.contains("shift") { m.insert(.shift) }
        if p.contains("opt") { m.insert(.option) }
        for t in [NSEvent.EventType.keyDown, .keyUp] {
            if let e = NSEvent.keyEvent(with: t, location: .zero, modifierFlags: m, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, characters: k.1, charactersIgnoringModifiers: k.1, isARepeat: false, keyCode: k.0) {
                if t == .keyDown, m.contains(.command), NSApp.mainMenu?.performKeyEquivalent(with: e) == true || w.performKeyEquivalent(with: e) { return }
                NSApp.sendEvent(e)
            }
        }
    }

    /// 자기 창만 찍는다(다른 프로그램은 안 찍힌다)
    private static func shot(_ w: NSWindow, _ file: String) -> String {
        // 자기 창은 화면 녹화 허락 없이 찍을 수 있다. SDK 에서 이름이 빠져 실행 중에 찾아 쓴다
        typealias Grab = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?
        guard let f = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImageFromArray") else { return "안 됨" }
        // 팝오버 · 메뉴 같은 딸린 창까지
        let ids = NSApp.windows.filter { $0.isVisible && $0.windowNumber > 0 }.sorted { ($0 === w ? 1 : 0) < ($1 === w ? 1 : 0) }.map(\.windowNumber)
        var raw = ids.map { UnsafeRawPointer(bitPattern: $0) }
        guard let list = CFArrayCreate(nil, &raw, raw.count, nil) else { return "안 됨" }
        let fr = w.frame, rect = CGRect(x: fr.minX, y: NSScreen.screens[0].frame.height - fr.maxY, width: fr.width, height: fr.height)
        guard let cg = unsafeBitCast(f, to: Grab.self)(rect, list, 1)?.takeRetainedValue() else { return "안 됨" }
        let rep = NSBitmapImageRep(cgImage: cg)
        guard let data = rep.representation(using: .png, properties: [:]) else { return "안 됨" }
        do { try data.write(to: URL(fileURLWithPath: file)) } catch { return "\(error)" }
        return "찍음 \(rep.pixelsWide)x\(rep.pixelsHigh)"
    }
}
