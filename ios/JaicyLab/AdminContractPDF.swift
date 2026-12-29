#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// 아이폰 앱과 맥 프로그램(mac/)이 같은 이 파일로 계약서를 그린다 — 맥은 mac/App/Shim.swift 가 UIKit 이름을 이어 준다.

// MARK: - A4 문서 그리기(웹 ContractDocument 와 같은 모양 · 794px 폭 기준)

struct AdmContractPDF {
    private let doc: AdmJSON
    private let c: AdmJSON

    init(_ doc: AdmJSON) {
        self.doc = doc
        c = doc["contract"]
    }

    private static let page = CGSize(width: 595.28, height: 841.89)   // A4 pt
    private static let width: CGFloat = 794                           // 웹 문서 폭(px)
    private static let scale = page.width / width
    private static let side = width * 0.09
    private static let top = width * 0.08
    private static let bottom = page.height / scale - width * 0.08
    private static let inner = width - side * 2

    private static let ink = UIColor(admHex: 0x191F28)
    private static let soft = UIColor(admHex: 0x4E5968)
    private static let muted = UIColor(admHex: 0x8B95A1)
    private static let box = UIColor(admHex: 0xF4F5F7)
    private static let line = UIColor(admHex: 0xE5E8EB)

    /// 그릴 덩어리: 높이 + (x, y)에 그리기
    private struct Block {
        let height: CGFloat
        let draw: (CGFloat, CGFloat) -> Void
        static let empty = Block(height: 0) { _, _ in }
    }

    // 문서는 앱 글꼴(테마)과 상관없이 늘 기기 기본 글꼴
    private static func font(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont { UIFont.adm_systemFont(ofSize: size, weight: weight) }

    private static func attr(_ s: String, _ size: CGFloat, _ weight: UIFont.Weight = .regular, _ color: UIColor = soft, leading: CGFloat = 1.35, right: Bool = false) -> NSMutableAttributedString {
        let f = font(size, weight)
        let p = NSMutableParagraphStyle()
        p.minimumLineHeight = size * leading
        p.maximumLineHeight = size * leading
        p.lineBreakStrategy = .hangulWordPriority
        p.alignment = right ? .right : .left
        return NSMutableAttributedString(string: s, attributes: [.font: f, .foregroundColor: color, .paragraphStyle: p, .baselineOffset: (size * leading - f.lineHeight) / 2])
    }

    /// 회색 이름 + 값 한 줄
    private static func pair(_ k: String, _ v: String, _ size: CGFloat = 12.5) -> NSMutableAttributedString {
        let s = attr("\(k)  ", size, .regular, muted)
        s.append(attr(v, size))
        return s
    }

    private static func text(_ s: NSAttributedString, _ w: CGFloat) -> Block {
        let h = ceil(s.boundingRect(with: CGSize(width: w, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height)
        return Block(height: h) { x, y in s.draw(with: CGRect(x: x, y: y, width: w, height: h + 2), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil) }
    }

    private static func stack(_ blocks: [Block], gap: CGFloat = 0) -> Block {
        let shown = blocks.filter { $0.height > 0 }
        let h = shown.reduce(0) { $0 + $1.height } + gap * CGFloat(max(shown.count - 1, 0))
        return Block(height: h) { x, y in
            var y = y
            for b in shown {
                b.draw(x, y)
                y += b.height + gap
            }
        }
    }

    private static func columns(_ parts: [(x: CGFloat, block: Block)]) -> Block {
        Block(height: parts.map(\.block.height).max() ?? 0) { x, y in parts.forEach { $0.block.draw(x + $0.x, y) } }
    }

    private static func card(_ content: Block) -> Block {
        Block(height: content.height + 40) { x, y in
            box.setFill()
            UIBezierPath(roundedRect: CGRect(x: x, y: y, width: inner, height: content.height + 40), cornerRadius: 16).fill()
            content.draw(x + 24, y + 20)
        }
    }

    /// 위에 줄 긋고 여백 20
    private static func ruled(_ content: Block) -> Block {
        Block(height: content.height + 21) { x, y in
            line.setFill()
            UIRectFill(CGRect(x: x, y: y, width: inner, height: 1))
            content.draw(x, y + 21)
        }
    }

    private static func heading(_ ko: String, _ en: String, size: CGFloat, sub: CGFloat) -> Block {
        stack([text(attr(ko, size, .bold, ink), inner), text(attr(en, sub, .regular, muted), inner)], gap: 2)
    }

    /// 장 제목(아래 검은 줄)
    private static func chapter(_ ko: String, _ en: String) -> Block {
        let t = stack([text(attr(ko, 15, .bold, ink), inner), text(attr(en.uppercased(), 10.5, .medium, muted), inner)])
        return Block(height: t.height + 19) { x, y in
            t.draw(x, y)
            ink.setFill()
            UIRectFill(CGRect(x: x, y: y + t.height + 6, width: inner, height: 1))
        }
    }

    private static func party(_ rows: [(String, String?)], _ w: CGFloat) -> Block {
        stack(rows.map { k, v in
            columns([(0, text(attr(k, 12.5, .regular, muted), 72)), (76, text(attr(v ?? " ", 12.5, .regular, ink), w - 76))])
        }, gap: 6)
    }

    private var provider: [(String, String?)] {
        let p = doc["provider"]
        return [("상호", p["company"].text), ("주소", p["address"].text), ("업태", p["bizType"].text), ("종목", p["bizItem"].text), ("사업자번호", p["bizNo"].text), ("대표전화", p["phone"].text), ("대표자", "\(p["ceo"].str)(인)")]
    }

    private func amounts(_ w: CGFloat) -> Block {
        let dev = AdmTheme.won(c["dev_amount"].int)
        // 큰 금액도 한 줄에(‘원’이 아랫줄로 떨어지지 않게 폭에 맞춰 줄인다)
        var size: CGFloat = 30
        while size > 14, Self.attr(dev, size, .bold).size().width > w - 2 { size -= 1 }
        return Self.stack([
            Self.text(Self.attr("Total", 13, .bold, Self.ink), w),
            Self.text(Self.attr(dev, size, .bold, Self.ink, leading: 1.3), w),
            Block(height: 4) { _, _ in },
            Self.text(Self.pair("개발비", dev), w),
            Self.text(Self.pair("부가세", AdmTheme.won(c["vat"].int)), w),
            Self.text(Self.pair("Vat포함", AdmTheme.won(c["total"].int)), w),
        ], gap: 2)
    }

    /// 보증금 · 구분 · 대금지급 · 지체상금율(2×2)
    private func info(_ w: CGFloat) -> Block {
        func one(_ k: String, _ key: String) -> Block { Self.text(Self.pair(k, c[key].text ?? "N/A"), w / 2 - 12) }
        return Self.stack([
            Self.columns([(0, one("계약 보증금", "deposit")), (w / 2, one("보증금 구분", "deposit_type"))]),
            Self.columns([(0, one("대금지급", "payment_terms")), (w / 2, one("지체상금율", "penalty_rate"))]),
        ], gap: 6)
    }

    private func schedule(_ w: CGFloat) -> Block {
        let stages = doc["schedule"].array
        guard !stages.isEmpty else { return .empty }
        let s = Self.attr("대금 지급 일정  ", 12.5, .regular, Self.muted)
        for (i, x) in stages.enumerated() {
            if i > 0 { s.append(Self.attr(" · ", 12.5, .regular, Self.muted)) }
            s.append(Self.attr("\(x["label"].str)(\(x["percent"].trimmed)%) ", 12.5))
            s.append(Self.attr(AdmTheme.won(x["amount"].int), 12.5, .semibold, Self.ink))
        }
        return Self.text(s, w)
    }

    private var feeGuide: Block {
        Self.stack([
            Self.text(Self.attr("재경비 및 기술료 청구 안내", 12.5, .bold, Self.ink), Self.inner),
            Self.text(Self.attr(doc["fee_guide"].str, 11.5, leading: 1.625), Self.inner),
        ], gap: 6)
    }

    private static func wordmark(_ color: UIColor) -> Block {
        guard let mark = UIImage(named: "JLWordmark")?.withTintColor(color, renderingMode: .alwaysOriginal), mark.size.height > 0 else { return .empty }
        let size = CGSize(width: 22 * mark.size.width / mark.size.height, height: 22)
        // PDF 에 물들인 그림을 바로 그리면 네모로 칠해진다 → 또렷한 비트맵으로 한 번 그려서 넣는다
        let format = UIGraphicsImageRendererFormat()
        format.scale = 6
        let logo = UIGraphicsImageRenderer(size: size, format: format).image { _ in mark.draw(in: CGRect(origin: .zero, size: size)) }
        return Block(height: 22) { x, y in logo.draw(in: CGRect(origin: CGPoint(x: x, y: y), size: size)) }
    }

    func render() -> Data {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: "표준계약서 \(c["gap_company"].str)", kCGPDFContextCreator as String: "제이씨랩"]
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: Self.page), format: format)
        // 색은 문서용 고정값 — 다크 모드여도 흰 종이
        return renderer.pdfData { ctx in
            var y: CGFloat = 0
            func newPage() {
                ctx.beginPage()
                ctx.cgContext.scaleBy(x: Self.scale, y: Self.scale)
                y = Self.top
            }
            /// 자리가 모자라면 다음 장으로
            func put(_ b: Block, gap: CGFloat = 0) {
                guard b.height > 0 else { return }
                if y > Self.top {
                    if y + gap + b.height > Self.bottom { newPage() } else { y += gap }
                }
                b.draw(Self.side, y)
                y += b.height
            }
            /// 한 장보다 긴 글(특약)은 문단씩 나눠 잇는다
            func putLong(_ title: NSAttributedString, _ paragraphs: [NSAttributedString], gap: CGFloat) {
                let blocks = [Self.text(title, Self.inner)] + paragraphs.map { Self.text($0, Self.inner) }
                let whole = Self.stack(blocks, gap: 4)
                if whole.height <= Self.bottom - Self.top { return put(whole, gap: gap) }
                put(blocks[0], gap: gap)
                for p in paragraphs {
                    var rest = p
                    while rest.length > 0 {
                        let b = Self.text(rest, Self.inner)
                        if b.height <= Self.bottom - Self.top {
                            put(b, gap: 4)
                            break
                        }
                        // 문단 하나가 한 장보다 길다 → 들어가는 만큼 자른다
                        let room = CGSize(width: Self.inner, height: Self.bottom - y - 4)
                        var fit = CFRange()
                        CTFramesetterSuggestFrameSizeWithConstraints(CTFramesetterCreateWithAttributedString(rest), CFRange(), nil, room, &fit)
                        guard fit.length > 0 else {
                            newPage()
                            continue
                        }
                        // 낱말 중간이면 바로 앞 띄어쓰기까지만
                        let space = (rest.string as NSString).range(of: " ", options: .backwards, range: NSRange(location: 0, length: fit.length))
                        let cut = space.location == NSNotFound || space.location == 0 ? fit.length : space.location + 1
                        put(Self.text(rest.attributedSubstring(from: NSRange(location: 0, length: cut)), Self.inner), gap: 4)
                        rest = rest.attributedSubstring(from: NSRange(location: cut, length: rest.length - cut))
                    }
                }
            }

            // 표지
            newPage()
            Self.wordmark(UIColor(admHex: 0xC4CBD4)).draw(Self.width - Self.side - 99, y + 6)
            put(Self.heading("표준계약서", "standard contract", size: 28, sub: 14))
            put(amounts(Self.inner), gap: 36)
            let inBox = Self.inner - 48
            let name = Self.attr("계약명  ", 15, .bold, Self.soft)
            name.append(Self.attr(c["title"].str, 15, .bold, Self.ink))
            put(Self.card(Self.stack([
                Self.text(name, inBox),
                Block(height: 6) { _, _ in },
                info(inBox),
                Self.text(Self.pair("계약기간", c["period"].str), inBox),
                Self.text(Self.pair("사후오류보증", c["warranty"].str), inBox),
                Self.text(Self.pair("입금계좌", c["account"].str), inBox),
                schedule(inBox),
            ], gap: 6)), gap: 32)
            let half = (inBox - 32) / 2
            func titled(_ t: String, _ rows: [(String, String?)], _ w: CGFloat) -> Block {
                Self.stack([Self.text(Self.attr(t, 14, .bold, Self.ink), w), Self.party(rows, w)], gap: 12)
            }
            let gap: [(String, String?)] = [("상호", c["gap_company"].text), ("주소", c["gap_address"].text), ("사업자번호", c["gap_biz_no"].text), ("대표전화", c["gap_phone"].text), ("대표자", c["gap_ceo"].text)]
            put(Self.card(Self.columns([(0, titled("Provider info.(을)", provider, half)), (half + 32, titled("Recipient info.(갑)", gap, half))])), gap: 28)
            put(Self.ruled(feeGuide), gap: 32)
            put(Self.ruled(Self.text(Self.attr(doc["pledge"].str, 12, leading: 1.625), Self.inner)), gap: 24)
            let d = doc["date"]
            put(Self.text(Self.attr("\(d["y"].text ?? "        ")년   \(d["m"].text ?? "    ")월   \(d["d"].text ?? "    ")일", 15, .bold, Self.ink), Self.inner), gap: 28)

            // 계약명세서
            newPage()
            put(Self.heading("계약명세서", "Statement of contract", size: 22, sub: 13))
            let left = inBox - 230
            put(Self.card(Self.columns([
                (0, Self.stack([Self.text(Self.pair("대금지급", c["account"].str), left), info(left), schedule(left)], gap: 8)),
                (inBox - 206, amounts(206)),
            ])), gap: 24)
            for (i, p) in doc["statement"].array.enumerated() {
                put(Self.columns([(0, Self.text(Self.attr("\(i + 1).", 12, .bold, Self.muted, leading: 1.625), 20)), (22, Self.text(Self.attr(p.str, 12, leading: 1.625), Self.inner - 22))]), gap: i == 0 ? 28 : 12)
            }

            // 약관 6장
            newPage()
            for (i, ch) in doc["chapters"].array.enumerated() {
                let head = Self.chapter(ch["titleKo"].str, ch["titleEn"].str)
                let articles = ch["articles"].array.map { a -> (NSAttributedString, [NSAttributedString]) in
                    let title = Self.attr("\(a["no"].str) ", 12.5, .bold, Self.ink)
                    title.append(Self.attr("(\(a["title"].str))", 12.5, .semibold, Self.ink))
                    return (title, a["clauses"].array.map { Self.attr($0.str, 11.5, leading: 1.625) })
                }
                // 장 제목만 쪽 끝에 남지 않게 첫 조가 들어갈 자리까지 보고 앉힌다
                let first = articles.first.map { Self.stack(([$0.0] + $0.1).map { Self.text($0, Self.inner) }, gap: 4).height } ?? 0
                if y > Self.top, y + 32 + head.height + 12 + first > Self.bottom { newPage() }
                put(head, gap: i == 0 ? 0 : 32)
                for (title, clauses) in articles { putLong(title, clauses, gap: 12) }
            }

            // Man month
            newPage()
            put(Self.wordmark(Self.ink))
            let mmTitle = Self.text(Self.attr("Man month", 22, .bold, Self.ink), Self.inner - 14)
            put(Block(height: mmTitle.height) { x, y in
                Self.ink.setFill()
                UIRectFill(CGRect(x: x, y: y, width: 2, height: mmTitle.height))
                mmTitle.draw(x + 14, y)
            }, gap: 28)
            put(Self.columns([(0, amounts(200)), (240, titled("Provider info.(을)", provider, Self.inner - 240))]), gap: 28)
            put(Self.ruled(feeGuide), gap: 32)
            let tech = doc["tech_stack"].array
            if !tech.isEmpty {
                put(Self.ruled(Self.stack([Self.text(Self.attr("사용기술스택 및 서드파티", 12.5, .bold, Self.ink), Self.inner)]
                    + tech.enumerated().map { Self.text(Self.attr("\($0.offset + 1). \($0.element.str)", 12), Self.inner) }, gap: 3)), gap: 24)
            }
            let widths: [CGFloat] = [0.29, 0.14, 0.10, 0.17, 0.12, 0.18].map { $0 * Self.inner }
            func tableRow(_ cells: [NSAttributedString], pad: CGFloat, border: UIColor?) -> Block {
                var x: CGFloat = 0
                let parts = zip(cells, widths).map { s, w -> (x: CGFloat, block: Block) in
                    defer { x += w }
                    return (x, Self.text(s, w - (x + w > Self.inner - 1 ? 0 : 10)))
                }
                let row = Self.columns(parts)
                return Block(height: row.height + pad * 2) { x, y in
                    row.draw(x, y + pad)
                    if let border {
                        border.setFill()
                        UIRectFill(CGRect(x: x, y: y + row.height + pad * 2 - 1, width: Self.inner, height: 1))
                    }
                }
            }
            let heads = [("Role", "역할"), ("Project in all", "투여인원 수"), ("Grade", "등급"), ("Participation rate", "참여율"), ("Man month", "M/M"), ("Total labor costs", "총 인건비")]
            put(Self.ruled(tableRow(heads.enumerated().map { i, h in
                let s = Self.attr(h.0 + "\n", 11.5, .semibold, Self.ink, right: i == 5)
                s.append(Self.attr(h.1, 10, .medium, Self.muted, right: i == 5))
                return s
            }, pad: 4, border: Self.ink)), gap: 28)
            for r in doc["manmonth"]["rows"].array {
                put(tableRow([
                    Self.attr(r["role"].str, 11.5, .medium, Self.ink),
                    Self.attr(r["headcount"].trimmed, 11.5),
                    Self.attr(r["grade"].str, 11.5),
                    Self.attr(r["participation"].trimmed, 11.5),
                    Self.attr(mmText(r["mm"].double), 11.5),
                    Self.attr(AdmTheme.won(r["laborCost"].int), 11.5, .semibold, Self.ink, right: true),
                ], pad: 10, border: Self.line))
            }
            put(tableRow([
                Self.attr("합계", 11.5, .bold, Self.ink), Self.attr("", 11.5), Self.attr("", 11.5), Self.attr("", 11.5),
                Self.attr(mmText(doc["manmonth"]["total_mm"].double), 11.5, .bold, Self.ink),
                Self.attr(AdmTheme.won(doc["manmonth"]["total"].int), 11.5, .bold, Self.ink, right: true),
            ], pad: 10, border: nil))

            // 특약
            let terms = doc["terms"].array
            if !terms.isEmpty {
                newPage()
                put(Self.chapter("특약사항", "Special Terms"))
                for (i, t) in terms.enumerated() {
                    let title = Self.attr("특약 \(i + 1)" + (t["title"].text.map { " (\($0))" } ?? ""), 12.5, .bold, Self.ink)
                    putLong(title, t["body"].str.components(separatedBy: "\n").map { Self.attr($0.isEmpty ? " " : $0, 11.5, leading: 1.625) }, gap: 12)
                }
            }
        }
    }
}
