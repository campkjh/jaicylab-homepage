#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// 일정 본문 HTML ↔ 서식 있는 글. 아이폰 앱과 맥 프로그램(mac/)이 같이 쓴다.

// MARK: - 글 모양 한 벌(웹 편집기 서식 = 서버 sanitize 가 남기는 것과 같은 범위)

extension NSAttributedString.Key {
    fileprivate static let admColor = NSAttributedString.Key("admColor")
    fileprivate static let admBack = NSAttributedString.Key("admBack")
    fileprivate static let admLink = NSAttributedString.Key("admLink")
    fileprivate static let admBlock = NSAttributedString.Key("admBlock")
}

struct AdmFmt {
    enum Block: String { case h2, h3, quote, code, ol }
    var bold = false
    var italic = false
    var under = false
    var strike = false
    /// CSS 색 글자 그대로(#rrggbb · rgb() · 이름) — 저장할 때 원래 값이 바뀌지 않게
    var color: String?
    var back: String?
    var link: String?
    var block: Block?

    init(bold: Bool = false) { self.bold = bold }

    #if canImport(UIKit)
    private static let size: (body: CGFloat, h2: CGFloat, h3: CGFloat, code: CGFloat) = (17, 22, 19, 15)
    #else
    private static let size: (body: CGFloat, h2: CGFloat, h3: CGFloat, code: CGFloat) = (14, 20, 17, 13)   // 맥 글자 크기
    #endif

    init(_ a: [NSAttributedString.Key: Any]) {
        block = (a[.admBlock] as? String).flatMap(Block.init)
        bold = (a[.font] as? UIFont)?.fontDescriptor.symbolicTraits.contains(.traitBold) ?? false
        italic = ((a[.obliqueness] as? NSNumber)?.doubleValue ?? 0) > 0
        under = ((a[.underlineStyle] as? NSNumber)?.intValue ?? 0) != 0
        strike = ((a[.strikethroughStyle] as? NSNumber)?.intValue ?? 0) != 0
        color = a[.admColor] as? String
        back = a[.admBack] as? String
        link = a[.admLink] as? String
    }

    var attributes: [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 5
        p.paragraphSpacing = 2
        if block == .quote { p.firstLineHeadIndent = 14; p.headIndent = 14 }
        var font = UIFont.systemFont(ofSize: Self.size.body, weight: bold ? .bold : .regular)
        switch block {
        case .h2: font = .systemFont(ofSize: Self.size.h2, weight: .bold)
        case .h3: font = .systemFont(ofSize: Self.size.h3, weight: .bold)
        case .code: font = .monospacedSystemFont(ofSize: Self.size.code, weight: bold ? .bold : .regular)
        default: break
        }
        var out: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: p]
        out[.foregroundColor] = link != nil ? AdmTheme.brand : (color.flatMap(Self.uiColor) ?? (block == .quote ? AdmTheme.inkSoft : AdmTheme.ink))
        if italic { out[.obliqueness] = 0.18 }   // 한글은 기울임 글꼴이 없어 기울여 그린다
        if under { out[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if strike { out[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        if let back, let c = Self.uiColor(back) { out[.backgroundColor] = c.withAlphaComponent(0.35) }
        out[.admColor] = color
        out[.admBack] = back
        out[.admLink] = link
        out[.admBlock] = block?.rawValue
        return out
    }

    private static let names: [String: UInt32] = [
        "red": 0xFF0000, "blue": 0x0000FF, "green": 0x008000, "orange": 0xFFA500, "purple": 0x800080, "yellow": 0xFFFF00,
        "gray": 0x808080, "grey": 0x808080, "pink": 0xFFC0CB, "brown": 0xA52A2A, "navy": 0x000080, "teal": 0x008080, "white": 0xFFFFFF, "black": 0,
    ]

    /// 아주 어두운 글자색(웹 기본 #37352f 등)은 nil = 화면 글자색(다크에서도 보이게)
    static func uiColor(_ css: String) -> UIColor? {
        let s = css.trimmingCharacters(in: .whitespaces).lowercased()
        var hex: UInt32?
        if s.hasPrefix("#") {
            var h = String(s.dropFirst())
            if h.count == 3 || h.count == 4 { h = h.prefix(3).map { "\($0)\($0)" }.joined() }
            hex = h.count >= 6 ? UInt32(h.prefix(6), radix: 16) : nil
        } else if s.hasPrefix("rgb") {
            let n = s.split(whereSeparator: { !$0.isNumber }).compactMap { UInt32($0) }
            if n.count >= 3 { hex = (min(n[0], 255) << 16) | (min(n[1], 255) << 8) | min(n[2], 255) }
        } else {
            hex = names[s]
        }
        guard let v = hex else { return nil }
        let r = Double((v >> 16) & 0xFF), g = Double((v >> 8) & 0xFF), b = Double(v & 0xFF)
        return 0.299 * r + 0.587 * g + 0.114 * b < 62 && max(r, g, b) < 90 ? nil : UIColor(admHex: v)
    }
}

// MARK: - 본문 HTML ↔ 글

/// 웹 편집기(RichEditor)·서버 sanitize 가 남기는 태그 전부: p div br · b strong i em u s · span(색·굵기·밑줄) · a · ul ol li · h2 h3 · blockquote · code · img
enum AdmBodyCodec {
    private static let tagRE = try! NSRegularExpression(pattern: "^<\\s*(/?)\\s*([a-zA-Z0-9]+)([^>]*)>")
    private static let tokenRE = try! NSRegularExpression(pattern: "<[^>]*>|[^<]+")
    private static let markerRE = try! NSRegularExpression(pattern: "^(\\d{1,3})\\. ")
    private static let blocks: Set<String> = ["p", "div", "ul", "ol", "li", "h2", "h3", "blockquote"]

    private static func attribute(_ name: String, in attrs: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: "\\b\(name)\\s*=\\s*(\"([^\"]*)\"|'([^']*)')", options: .caseInsensitive) else { return nil }
        let ns = attrs as NSString
        guard let m = re.firstMatch(in: attrs, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: m.range(at: 2).location != NSNotFound ? m.range(at: 2) : m.range(at: 3))
    }

    private static func style(_ css: String, on f: inout AdmFmt) {
        for part in css.split(separator: ";") {
            let kv = part.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard kv.count == 2 else { continue }
            let value = kv[1]
            switch kv[0].lowercased() {
            case "color": f.color = value
            case "background-color": f.back = value
            case "font-weight": f.bold = value.lowercased() == "bold" || (Int(value) ?? 400) >= 600
            case "text-decoration":
                if value.lowercased() == "underline" { f.under = true }
                if value.lowercased() == "line-through" { f.strike = true }
            default: break
            }
        }
    }

    static func decode(_ html: String, width: CGFloat) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let ns = html as NSString
        var f = AdmFmt()
        var stack: [(tag: String, before: AdmFmt)] = []
        var lists: [Int?] = []          // nil = 점 목록, 수 = 번호 목록의 마지막 번호
        var fresh = true                // 줄 맨 앞(또는 목록 표시 바로 뒤)
        var breakBefore = false         // 앞에서 묶음이 닫혔다 → 다음 글은 새 줄
        func add(_ s: String, _ fmt: AdmFmt) { out.append(NSAttributedString(string: s, attributes: fmt.attributes)) }
        func newline() { add("\n", AdmFmt()); fresh = true; breakBefore = false }
        func lineStart() { if !fresh { newline() }; breakBefore = false }

        for m in tokenRE.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let token = ns.substring(with: m.range)
            guard token.hasPrefix("<") else {
                let collapsed = token.replacingOccurrences(of: "[ \\t\\r\\n]+", with: " ", options: .regularExpression)
                if collapsed == " ", fresh || breakBefore { continue }
                if breakBefore { lineStart() }
                add(entities(collapsed), f)
                fresh = false
                continue
            }
            let t = token as NSString
            guard let tm = tagRE.firstMatch(in: token, range: NSRange(location: 0, length: t.length)) else { continue }
            let closing = t.length > 1 && t.substring(with: tm.range(at: 1)) == "/"
            let tag = t.substring(with: tm.range(at: 2)).lowercased()
            let attrs = t.substring(with: tm.range(at: 3))
            if tag == "br" { newline(); continue }
            if tag == "img" {
                guard let src = attribute("src", in: attrs) else { continue }
                lineStart()
                let attachment = AdmImageAttachment(url: entities(src))
                attachment.bounds = CGRect(x: 0, y: 0, width: width, height: width * 0.62)
                let piece = NSMutableAttributedString(attachment: attachment)
                piece.addAttributes(AdmFmt().attributes, range: NSRange(location: 0, length: piece.length))
                out.append(piece)
                newline()
                continue
            }
            if closing {
                if let i = stack.lastIndex(where: { $0.tag == tag }) {
                    f = stack[i].before
                    stack.removeSubrange(i...)
                }
                if tag == "ul" || tag == "ol" { _ = lists.popLast() }
                if blocks.contains(tag) { breakBefore = !fresh }
                continue
            }
            if blocks.contains(tag) { lineStart() }
            stack.append((tag, f))
            switch tag {
            case "ul": lists.append(nil)
            case "ol": lists.append(0)
            case "li":
                if let last = lists.last, let n = last {
                    lists[lists.count - 1] = n + 1
                    var marker = AdmFmt()
                    marker.block = .ol
                    add("\(n + 1). ", marker)
                } else {
                    add("• ", AdmFmt())
                }
                fresh = true
            case "b", "strong": f.bold = true
            case "i", "em": f.italic = true
            case "u": f.under = true
            case "s": f.strike = true
            case "a": f.link = attribute("href", in: attrs).map(entities)
            case "h2": f.block = .h2
            case "h3": f.block = .h3
            case "blockquote": f.block = .quote
            case "code": f.block = .code
            default: break
            }
            if let css = attribute("style", in: attrs) { style(entities(css), on: &f) }
        }
        while out.string.hasSuffix("\n") { out.deleteCharacters(in: NSRange(location: out.length - 1, length: 1)) }
        return out
    }

    static func orderedMarker(_ line: String) -> Int? {
        let ns = line as NSString
        return markerRE.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)).flatMap { Int(ns.substring(with: $0.range(at: 1))) }
    }

    static func encode(_ text: NSAttributedString) -> String {
        let s = text.string as NSString
        guard s.length > 0, !(text.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !hasAttachment(text)) else { return "" }
        var html = ""
        var open: String?      // 지금 열린 묶음(ul · ol · blockquote)
        func group(_ tag: String?) {
            guard tag != open else { return }
            if let open { html += "</\(open)>" }
            if let tag { html += "<\(tag)>" }
            open = tag
        }
        var start = 0
        var ranges: [NSRange] = []
        for i in 0..<s.length where s.character(at: i) == 10 {
            ranges.append(NSRange(location: start, length: i - start))
            start = i + 1
        }
        ranges.append(NSRange(location: start, length: s.length - start))
        for r in ranges {
            let line = s.substring(with: r)
            let block = r.length > 0 ? AdmFmt(text.attributes(at: r.location, effectiveRange: nil)).block : nil
            if line.hasPrefix("• ") {
                group("ul")
                html += "<li>" + inline(text, NSRange(location: r.location + 2, length: r.length - 2)) + "</li>"
            } else if block == .ol, let n = orderedMarker(line) {
                let skip = "\(n). ".count
                group("ol")
                html += "<li>" + inline(text, NSRange(location: r.location + skip, length: r.length - skip)) + "</li>"
            } else if block == .quote {
                group("blockquote")
                html += "<p>" + inline(text, r) + "</p>"
            } else {
                group(nil)
                switch block {
                case .h2: html += "<h2>" + inline(text, r) + "</h2>"
                case .h3: html += "<h3>" + inline(text, r) + "</h3>"
                default: html += line.isEmpty ? "<p><br></p>" : "<p>" + inline(text, r) + "</p>"
                }
            }
        }
        group(nil)
        return html
    }

    private static func hasAttachment(_ text: NSAttributedString) -> Bool {
        var found = false
        text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: text.length)) { v, _, stop in
            if v is AdmImageAttachment { found = true; stop.pointee = true }
        }
        return found
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func inline(_ text: NSAttributedString, _ range: NSRange) -> String {
        guard range.length > 0 else { return "<br>" }
        var html = ""
        text.enumerateAttributes(in: range) { attrs, sub, _ in
            if let a = attrs[.attachment] as? AdmImageAttachment {
                html += "<img src=\"\(a.url.replacingOccurrences(of: "\"", with: ""))\">"
                return
            }
            let raw = (text.string as NSString).substring(with: sub).replacingOccurrences(of: "\u{FFFC}", with: "")
            guard !raw.isEmpty else { return }
            let f = AdmFmt(attrs)
            var piece = escape(raw)
            if f.block == .code { piece = "<code>\(piece)</code>" }
            if f.strike { piece = "<s>\(piece)</s>" }
            if f.under { piece = "<u>\(piece)</u>" }
            if f.italic { piece = "<em>\(piece)</em>" }
            if f.bold, f.block != .h2, f.block != .h3 { piece = "<strong>\(piece)</strong>" }
            let css = [f.color.map { "color: \($0)" }, f.back.map { "background-color: \($0)" }].compactMap { $0 }.joined(separator: "; ")
            if !css.isEmpty { piece = "<span style=\"\(escape(css))\">\(piece)</span>" }
            if let link = f.link { piece = "<a href=\"\(escape(link))\">\(piece)</a>" }
            html += piece
        }
        return html
    }

    private static func entities(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = s
        for (k, v) in ["&nbsp;": "\u{00A0}", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'"] { out = out.replacingOccurrences(of: k, with: v) }
        if let re = try? NSRegularExpression(pattern: "&#(\\d+);") {
            let ns = out as NSString
            for m in re.matches(in: out, range: NSRange(location: 0, length: ns.length)).reversed() {
                if let code = UInt32(ns.substring(with: m.range(at: 1))), let scalar = Unicode.Scalar(code) {
                    out = (out as NSString).replacingCharacters(in: m.range, with: String(Character(scalar)))
                }
            }
        }
        return out.replacingOccurrences(of: "&amp;", with: "&")
    }
}
