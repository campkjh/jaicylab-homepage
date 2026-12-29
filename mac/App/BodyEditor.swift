import AppKit
import SwiftUI

// 일정 본문 — 맥 글 편집기(NSTextView). 저장 모양(HTML)은 웹·아이폰과 같은 AdmBodyCodec 이 맡는다.

@MainActor
@Observable
final class BodyBox {
    @ObservationIgnored weak var view: BodyTextView?
    var fmt = AdmFmt()
    var height: CGFloat = 160

    var html: String { view.map { AdmBodyCodec.encode($0.attributedString()) } ?? "" }

    func load(_ html: String) {
        guard let v = view else { return }
        let text = AdmBodyCodec.decode(html, width: v.imageWidth)
        let at = min(v.selectedRange().location, text.length)
        v.textStorage?.setAttributedString(text)
        v.setSelectedRange(NSRange(location: at, length: 0))
        v.undoManager?.removeAllActions(withTarget: v)
        v.typingAttributes = text.length == 0 ? AdmFmt().attributes : v.typingAttributes
        v.loadImages()
        v.measure()
    }

    // MARK: 서식

    /// 고른 글(없으면 다음에 칠 글)의 모양 바꾸기
    private func change(_ range: NSRange? = nil, _ edit: (inout AdmFmt) -> Void) {
        guard let v = view, let s = v.textStorage else { return }
        let r = range ?? v.selectedRange()
        if r.length > 0, v.shouldChangeText(in: r, replacementString: nil) {
            s.beginEditing()
            s.enumerateAttributes(in: r) { a, sub, _ in
                var f = AdmFmt(a)
                edit(&f)
                var next = f.attributes
                if let img = a[.attachment] { next[.attachment] = img }
                s.setAttributes(next, range: sub)
            }
            s.endEditing()
            v.didChangeText()
        }
        var f = AdmFmt(v.typingAttributes)
        edit(&f)
        v.typingAttributes = f.attributes
        fmt = f
        v.window?.makeFirstResponder(v)
    }

    func toggle(_ key: WritableKeyPath<AdmFmt, Bool>) { let on = !fmt[keyPath: key]; change { $0[keyPath: key] = on } }
    func color(_ css: String?) { change { $0.color = css } }
    func mark(_ css: String?) { change { $0.back = css } }

    private var lines: NSRange {
        guard let v = view else { return NSRange() }
        return (v.string as NSString).paragraphRange(for: v.selectedRange())
    }

    func block(_ b: AdmFmt.Block) { let next: AdmFmt.Block? = fmt.block == b ? nil : b; change(lines) { $0.block = next } }

    /// 줄 앞에 '• ' 나 '1. ' 을 붙이거나 뗀다
    func list(ordered: Bool) {
        guard let v = view, let s = v.textStorage else { return }
        let range = lines
        let old = s.attributedSubstring(from: range)
        let out = NSMutableAttributedString()
        var n = 0
        let ns = old.string as NSString
        let first = ns.length == 0 ? "" : ns.substring(with: ns.paragraphRange(for: NSRange(location: 0, length: 0)))
        let has = ordered ? AdmBodyCodec.orderedMarker(first) != nil : first.hasPrefix("• ")
        var at = 0
        repeat {
            let p = ns.length == 0 ? NSRange() : ns.paragraphRange(for: NSRange(location: at, length: 0))
            let line = NSMutableAttributedString(attributedString: old.attributedSubstring(from: p))
            let text = line.string
            let cut = text.hasPrefix("• ") ? 2 : AdmBodyCodec.orderedMarker(text).map { "\($0). ".count } ?? 0
            line.deleteCharacters(in: NSRange(location: 0, length: cut))
            if !has {
                n += 1
                var f = AdmFmt()
                if ordered { f.block = .ol }
                line.insert(NSAttributedString(string: ordered ? "\(n). " : "• ", attributes: f.attributes), at: 0)
            }
            out.append(line)
            at = NSMaxRange(p)
        } while at < ns.length
        guard v.shouldChangeText(in: range, replacementString: out.string) else { return }
        s.replaceCharacters(in: range, with: out)
        v.didChangeText()
        let end = range.location + out.length - (out.string.hasSuffix("\n") ? 1 : 0)
        v.setSelectedRange(NSRange(location: end, length: 0))
        v.typingAttributes = AdmFmt().attributes
        v.window?.makeFirstResponder(v)
    }

    func link() {
        guard let v = view else { return }
        let r = v.selectedRange()
        if fmt.link != nil {
            var whole = NSRange()
            if v.attributedString().length > 0 {
                let at = min(max(r.location - (r.length == 0 ? 1 : 0), 0), v.attributedString().length - 1)
                _ = v.textStorage?.attributes(at: at, longestEffectiveRange: &whole, in: NSRange(location: 0, length: v.attributedString().length))
            }
            return change(r.length > 0 ? r : whole) { $0.link = nil; $0.under = false }
        }
        Desk.shared.prompt("링크", fields: [("https://", "")], yes: "넣기") { [weak self] values in
            guard let self, var url = values.first, !url.isEmpty else { return }
            if !url.contains("://") { url = "https://" + url }
            if r.length > 0 { v.setSelectedRange(r); return self.change { $0.link = url } }
            var f = AdmFmt()
            f.link = url
            v.insert(NSAttributedString(string: url, attributes: f.attributes), at: r)
        }
    }

    func picture(_ image: NSImage? = nil) {
        guard let image else { return choosePicture { self.picture($0) } }
        Desk.shared.run {
            Desk.shared.say("올리는 중")
            let url = try await API.upload(image, folder: "event")
            guard let v = self.view else { return }
            let a = AdmImageAttachment(url: url)
            a.setDisplay(image, width: v.imageWidth)
            let piece = NSMutableAttributedString(string: "\n", attributes: AdmFmt().attributes)
            let img = NSMutableAttributedString(attachment: a)
            img.addAttributes(AdmFmt().attributes, range: NSRange(location: 0, length: img.length))
            piece.append(img)
            piece.append(NSAttributedString(string: "\n", attributes: AdmFmt().attributes))
            v.insert(piece, at: v.selectedRange())
        }
    }
}

final class BodyTextView: NSTextView {
    weak var box: BodyBox?
    var onEdit: () -> Void = {}
    var imageWidth: CGFloat { max(200, min(bounds.width - 8, 520)) }

    func insert(_ text: NSAttributedString, at range: NSRange) {
        guard shouldChangeText(in: range, replacementString: text.string) else { return }
        textStorage?.replaceCharacters(in: range, with: text)
        didChangeText()
        setSelectedRange(NSRange(location: range.location + text.length, length: 0))
        window?.makeFirstResponder(self)
    }

    func measure() {
        guard let lm = layoutManager, let tc = textContainer else { return }
        lm.ensureLayout(for: tc)
        let h = max(160, ceil(lm.usedRect(for: tc).height) + textContainerInset.height * 2 + 20)
        if box?.height != h { DispatchQueue.main.async { self.box?.height = h } }
    }

    func loadImages() {
        guard let s = textStorage else { return }
        s.enumerateAttribute(.attachment, in: NSRange(location: 0, length: s.length)) { v, r, _ in
            guard let a = v as? AdmImageAttachment, let url = Site.image(a.url) else { return }
            Task { @MainActor [weak self] in
                guard let self, let image = await Pictures.load(url) else { return }
                a.setDisplay(image, width: self.imageWidth)
                if NSMaxRange(r) <= s.length {
                    self.layoutManager?.invalidateLayout(forCharacterRange: r, actualCharacterRange: nil)
                    self.layoutManager?.invalidateDisplay(forCharacterRange: r)
                }
                self.measure()
            }
        }
    }

    override func setFrameSize(_ s: NSSize) {
        let w = frame.width
        super.setFrameSize(s)
        if w != s.width { measure() }
    }

    override func didChangeText() {
        super.didChangeText()
        measure()
        onEdit()
    }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        guard !stillSelecting else { return }
        let r = selectedRange()
        let f = r.length > 0 && r.location < (textStorage?.length ?? 0) ? AdmFmt(textStorage!.attributes(at: r.location, effectiveRange: nil)) : AdmFmt(typingAttributes)
        DispatchQueue.main.async { self.box?.fmt = f }
    }

    override func insertNewline(_ sender: Any?) {
        let ns = string as NSString, r = selectedRange()
        let lineRange = ns.paragraphRange(for: NSRange(location: r.location, length: 0))
        let line = ns.substring(with: lineRange).trimmingCharacters(in: .newlines)
        let block = lineRange.length > 0 ? AdmFmt(textStorage!.attributes(at: lineRange.location, effectiveRange: nil)).block : nil
        let number = block == .ol ? AdmBodyCodec.orderedMarker(line) : nil
        let marker = line.hasPrefix("• ") ? "• " : number.map { "\($0). " }
        if let marker, r.location >= lineRange.location + (marker as NSString).length {
            if line == marker {   // 빈 목록 줄에서 엔터 = 목록 끝
                return insert(NSAttributedString(string: "", attributes: AdmFmt().attributes), at: NSRange(location: lineRange.location, length: (marker as NSString).length))
            }
            var f = AdmFmt()
            if number != nil { f.block = .ol }
            insert(NSAttributedString(string: "\n" + (number.map { "\($0 + 1). " } ?? "• "), attributes: f.attributes), at: r)
            typingAttributes = AdmFmt().attributes
            return
        }
        super.insertNewline(sender)
        if block == .h2 || block == .h3 || (block == .quote && line.isEmpty) { typingAttributes = AdmFmt().attributes }
    }

    /// '- ' · '1. ' · '# ' 을 치면 목록·제목으로
    override func insertText(_ s: Any, replacementRange: NSRange) {
        super.insertText(s, replacementRange: replacementRange)
        guard (s as? String) == " ", !hasMarkedText() else { return }
        let ns = string as NSString, at = selectedRange().location
        let start = ns.paragraphRange(for: NSRange(location: at, length: 0)).location
        let head = ns.substring(with: NSRange(location: start, length: at - start)), range = NSRange(location: start, length: at - start)
        var f = AdmFmt()
        switch head {
        case "- ", "* ": insert(NSAttributedString(string: "• ", attributes: f.attributes), at: range)
        case "1. ":
            f.block = .ol
            insert(NSAttributedString(string: "1. ", attributes: f.attributes), at: range)
        case "# ", "## ":
            insert(NSAttributedString(string: "", attributes: f.attributes), at: range)
            f.block = head == "# " ? .h2 : .h3
        default: return
        }
        if f.block != .ol { typingAttributes = f.attributes } else { typingAttributes = AdmFmt().attributes }
    }

    override func paste(_ sender: Any?) {
        let board = NSPasteboard.general
        if board.string(forType: .string) == nil, let image = NSImage(pasteboard: board) { box?.picture(image); return }
        guard let text = board.string(forType: .string) else { return }
        var f = AdmFmt(typingAttributes)
        f.link = nil
        insert(NSAttributedString(string: text.replacingOccurrences(of: "\r\n", with: "\n"), attributes: f.attributes), at: selectedRange())
    }

    override func clicked(onLink link: Any, at charIndex: Int) {}

    /// 링크는 ⌘ 누르고 누르면 열린다
    override func mouseDown(with e: NSEvent) {
        if e.modifierFlags.contains(.command) {
            let i = characterIndexForInsertion(at: convert(e.locationInWindow, from: nil))
            if i < (textStorage?.length ?? 0), let url = AdmFmt(textStorage!.attributes(at: i, effectiveRange: nil)).link { return openLink(url) }
        }
        super.mouseDown(with: e)
    }

    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        guard window?.firstResponder === self, e.modifierFlags.intersection([.command, .option, .control]) == .command, let box else { return super.performKeyEquivalent(with: e) }
        switch e.charactersIgnoringModifiers?.lowercased() {
        case "b": box.toggle(\.bold)
        case "i": box.toggle(\.italic)
        case "u": box.toggle(\.under)
        case "k": box.link()
        default: return super.performKeyEquivalent(with: e)
        }
        return true
    }
}

struct BodyEditor: NSViewRepresentable {
    let box: BodyBox
    let html: String
    let theme: String
    let onEdit: () -> Void

    private func dress(_ v: BodyTextView) {
        v.insertionPointColor = AdmTheme.brand
        v.selectedTextAttributes = [.backgroundColor: AdmTheme.brand.withAlphaComponent(0.28)]
    }

    func makeNSView(context: Context) -> BodyTextView {
        let storage = NSTextStorage(), lm = NSLayoutManager(), tc = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        tc.widthTracksTextView = true
        tc.lineFragmentPadding = 0
        lm.addTextContainer(tc)
        storage.addLayoutManager(lm)
        let v = BodyTextView(frame: .zero, textContainer: tc)
        context.coordinator.storage = storage
        v.box = box
        v.onEdit = onEdit
        v.isRichText = true
        v.allowsUndo = true
        v.drawsBackground = false
        v.isVerticallyResizable = false
        v.isAutomaticQuoteSubstitutionEnabled = false
        v.isAutomaticDashSubstitutionEnabled = false
        v.isAutomaticLinkDetectionEnabled = false
        dress(v)
        context.coordinator.theme = theme
        v.typingAttributes = AdmFmt().attributes
        v.setAccessibilityLabel("내용")
        box.view = v
        box.load(html)
        return v
    }

    func updateNSView(_ v: BodyTextView, context: Context) {
        v.onEdit = onEdit
        guard context.coordinator.theme != theme else { return }
        context.coordinator.theme = theme
        dress(v)
        let now = box.html
        DispatchQueue.main.async { box.load(now) }
    }
    func makeCoordinator() -> Keep { Keep() }
    final class Keep { var storage: NSTextStorage?; var theme = "" }
}

/// 서식 단추 줄
struct BodyBar: View {
    let box: BodyBox
    var body: some View {
        HStack(spacing: 1) {
            sym("bold", "굵게", box.fmt.bold) { box.toggle(\.bold) }
            sym("italic", "기울임", box.fmt.italic) { box.toggle(\.italic) }
            sym("underline", "밑줄", box.fmt.under) { box.toggle(\.under) }
            sym("strikethrough", "취소선", box.fmt.strike) { box.toggle(\.strike) }
            gap
            MenuButton(items: {
                [Item(title: "큰 제목", on: box.fmt.block == .h2) { box.block(.h2) }, Item(title: "작은 제목", on: box.fmt.block == .h3) { box.block(.h3) }, Item(title: "인용", on: box.fmt.block == .quote) { box.block(.quote) }, Item(title: "코드", on: box.fmt.block == .code) { box.block(.code) }]
            }) { face("textformat.size", box.fmt.block != nil && box.fmt.block != .ol) }.help("글 모양")
            MenuButton(items: {
                [Item(title: "기본", on: box.fmt.color == nil) { box.color(nil) }] + Self.colors.map { c in Item(title: c.0, swatch: Color(nsColor: AdmFmt.uiColor(c.1) ?? .white), on: box.fmt.color == c.1) { box.color(c.1) } }
                    + [.divider, Item(title: "형광펜", children: [Item(title: "없음", on: box.fmt.back == nil) { box.mark(nil) }] + Self.colors.map { c in Item(title: c.0, swatch: Color(nsColor: AdmFmt.uiColor(c.1) ?? .white), on: box.fmt.back == c.1) { box.mark(c.1) } })]
            }) { face("paintpalette", box.fmt.color != nil || box.fmt.back != nil) }.help("색")
            gap
            sym("list.bullet", "점 목록", false) { box.list(ordered: false) }
            sym("list.number", "번호 목록", box.fmt.block == .ol) { box.list(ordered: true) }
            gap
            sym("link", "링크", box.fmt.link != nil) { box.link() }
            sym("photo", "사진", false) { box.picture() }
        }
    }

    private static let colors = [("빨강", "#f87171"), ("주황", "#fb923c"), ("노랑", "#facc15"), ("초록", "#34d399"), ("파랑", "#60a5fa"), ("보라", "#a78bfa"), ("회색", "#94a3b8")]
    private var gap: some View { Rectangle().fill(C.line).frame(width: 1, height: 16).padding(.horizontal, 5) }
    private func face(_ s: String, _ on: Bool) -> some View {
        Image(systemName: s).font(.system(size: 13, weight: .medium)).foregroundStyle(on ? C.ink : C.soft)
            .frame(width: 30, height: 30).background(on ? C.press : .clear, in: Circle())
    }
    private func sym(_ s: String, _ help: String, _ on: Bool, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { face(s, on).contentShape(Rectangle()) }.buttonStyle(.plain).focusable(false).help(help).accessibilityLabel(help)
    }
}
