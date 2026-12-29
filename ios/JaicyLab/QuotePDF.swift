import PDFKit
import UIKit

/// 견적서·기능명세서 PDF(A4) — 웹 PrintableSpec 과 같은 차례: 표지 → 견적 요약 → 투입 공수 → 기능 명세서.
struct QuotePDF {
    private struct Line { let label: String; let sub: String?; let price: String }
    private let title: String
    private var groups: [(title: String, items: [Line])] = []
    private var amounts: [(label: String, value: String, strong: Bool)] = []
    private var facts: [(String, String)] = []
    private var team: [(role: String, mm: Double)] = []
    private let note: String

    @MainActor init(_ m: EstimateModel, title: String) {
        self.title = title
        let t = m.text
        if m.kind == .app {
            let r = m.result
            groups = m.data.categories.compactMap { c in
                let items = m.picked(in: c)
                return items.isEmpty ? nil : (c.title, items.map { Line(label: $0.label, sub: nil, price: Won.man($0.price)) })
            }
            amounts = [(t.supplyPrice, Won.man(r.subtotal), false), (t.vatLine, Won.man(r.vat), false), (T.total, Won.man(r.total), true)]
            team = r.team.map { (m.data.roles[$0.id] ?? $0.id, $0.mm) }
            facts = [(t.totalMM, QuoteText.mm(r.totalMM)), (t.estDuration, String(format: "%.1f", r.months) + t.monthsUnit)]
        } else {
            let r = m.webResult
            groups = r.groups.map { g in (g.title, g.items.map { Line(label: $0.label, sub: $0.sub, price: QuoteText.price($0.label, $0.price)) }) }
            amounts = [(t.supplyPrice, Won.full(r.subtotal), false)]
            if r.discount > 0 { amounts.append(("할인", "−\(Won.full(r.discount))", false)) }
            amounts += [(t.vatLine, Won.full(r.vat), false), (T.total, Won.full(r.total), true)]
            team = r.team
            facts = [(t.totalMM, QuoteText.mm(r.totalMM)), (t.estDuration, String(format: "%.1f", r.months) + t.monthsUnit)]
        }
        note = t.disclaimer
    }

    private static let page = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)
    private static let side: CGFloat = 44
    private static let ink = UIColor(admHex: 0x191F28), soft = UIColor(admHex: 0x4E5968), muted = UIColor(admHex: 0x8B95A1)
    private static let band = UIColor(admHex: 0xF2F4F6), rule = UIColor(admHex: 0xE5E8EB), blue = UIColor(admHex: 0x3180F7)

    func data() -> Data {
        let info = [kCGPDFContextTitle as String: title, kCGPDFContextCreator as String: "JAICYLAB"]
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = info
        return UIGraphicsPDFRenderer(bounds: Self.page, format: format).pdfData { ctx in
            let left = Self.side, right = Self.page.width - Self.side, width = right - left, bottom = Self.page.height - 48
            var y: CGFloat = 0
            func newPage() { ctx.beginPage(); y = 48 }
            func need(_ h: CGFloat) { if y + h > bottom { newPage() } }
            func string(_ s: String, _ size: CGFloat, _ weight: UIFont.Weight, _ color: UIColor, right: Bool = false) -> NSAttributedString {
                let p = NSMutableParagraphStyle()
                p.alignment = right ? .right : .left
                p.lineBreakStrategy = .hangulWordPriority
                p.lineSpacing = size * 0.28
                return NSAttributedString(string: s, attributes: [.font: UIFont.adm_systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: p])
            }
            func height(_ s: NSAttributedString, _ w: CGFloat) -> CGFloat { ceil(s.boundingRect(with: CGSize(width: w, height: 5000), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height) }
            func draw(_ s: NSAttributedString, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat) { s.draw(with: CGRect(x: x, y: y, width: w, height: 5000), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil) }
            func hline(_ color: UIColor = Self.rule, _ h: CGFloat = 0.7) { color.setFill(); ctx.fill(CGRect(x: left, y: y, width: width, height: h)) }
            func row(_ a: NSAttributedString, _ b: NSAttributedString, sub: NSAttributedString? = nil, valueWidth: CGFloat = 120, pad: CGFloat = 6, inset: CGFloat = 0, line: Bool = true) {
                let w = width - valueWidth - 12 - inset * 2
                let h1 = height(a, w), h2 = sub.map { height($0, w) + 2 } ?? 0
                let h = max(h1 + h2, height(b, valueWidth)) + pad * 2
                need(h)
                draw(a, left + inset, y + pad, w)
                if let sub { draw(sub, left + inset, y + pad + h1 + 2, w) }
                draw(b, right - valueWidth - inset, y + pad, valueWidth)
                y += h
                if line { hline() }
            }
            func heading(_ s: String) { draw(string(s, 12, .bold, Self.muted), left, y, width); y += 22 }

            newPage()
            // 표지
            if let mark = UIImage(named: "JLWordmark")?.withTintColor(Self.ink, renderingMode: .alwaysOriginal), mark.size.height > 0 {
                let h: CGFloat = 24, w = mark.size.width * h / mark.size.height
                let f = UIGraphicsImageRendererFormat()
                f.scale = 6
                UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: f).image { _ in mark.draw(in: CGRect(x: 0, y: 0, width: w, height: h)) }.draw(in: CGRect(x: left, y: y, width: w, height: h))
            }
            let day = DateFormatter()
            day.locale = Locale(identifier: "ko_KR")
            day.dateFormat = "yyyy. M. d"
            draw(string(day.string(from: Date()), 11, .regular, Self.muted, right: true), right - 160, y + 6, 160)
            y += 38
            let head = string(title, 19, .bold, Self.ink)
            draw(head, left, y, width)
            y += height(head, width) + 14
            hline(Self.ink, 1.6)
            y += 24
            // 요약
            for a in amounts { row(string(a.label, a.strong ? 13.5 : 12, a.strong ? .bold : .regular, a.strong ? Self.ink : Self.soft),
                                   string(a.value, a.strong ? 15 : 12, a.strong ? .bold : .medium, a.strong ? Self.blue : Self.ink, right: true), valueWidth: 190, pad: a.strong ? 9 : 7, line: !a.strong) }
            y += 22
            // 투입
            if !team.isEmpty {
                heading((facts.map { "\($0.0) \($0.1)" } + ["\(T.team) \(team.count)"]).joined(separator: "   ·   "))
                for t in team { row(string(t.role, 11.5, .regular, Self.soft), string(QuoteText.mm(t.mm), 11.5, .medium, Self.ink, right: true), pad: 5) }
                y += 24
            }
            // 기능 명세
            for g in groups {
                need(64)
                Self.band.setFill()
                UIBezierPath(roundedRect: CGRect(x: left, y: y, width: width, height: 25), cornerRadius: 6).fill()
                draw(string(g.title, 11.5, .bold, Self.ink), left + 10, y + 5.5, width - 20)
                y += 27
                for i in g.items { row(string(i.label, 11.5, .regular, Self.ink), string(i.price, 11.5, .regular, Self.soft, right: true), sub: i.sub.map { string($0, 9.5, .regular, Self.muted) }, pad: 5.5, inset: 10) }
                y += 14
            }
            let foot = string(note + "\njaicylab2009@gmail.com · jaicylab.com", 9.5, .regular, Self.muted)
            need(height(foot, width) + 16)
            y += 8
            draw(foot, left, y, width)
        }
    }

    /// 나누기용 파일
    func file() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("JAICYLAB-quote.pdf")
        try data().write(to: url, options: .atomic)
        return url
    }
}

/// 견적서 보기 + 나누기(저장·인쇄·카톡)
final class QuotePDFViewController: UIViewController {
    private let pdf: QuotePDF
    private let pdfView = PDFView()

    init(_ pdf: QuotePDF) {
        self.pdf = pdf
        super.init(nibName: nil, bundle: nil)
        title = T.s("견적서", "Quote", "見積書", "报价单")
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = UIColor(white: 0.11, alpha: 1)
        pdfView.backgroundColor = view.backgroundColor ?? .black
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.pageBreakMargins = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        pdfView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(pdfView)
        NSLayoutConstraint.activate([
            pdfView.topAnchor.constraint(equalTo: view.topAnchor),
            pdfView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            pdfView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            pdfView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
        ])
        pdfView.document = PDFDocument(data: pdf.data())
        let share = UIBarButtonItem(image: UIImage(systemName: "square.and.arrow.up"), primaryAction: nil)
        share.primaryAction = UIAction(image: UIImage(systemName: "square.and.arrow.up")) { [weak self, weak share] _ in
            guard let self, let url = try? self.pdf.file() else { return }
            let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            sheet.popoverPresentationController?.barButtonItem = share
            self.present(sheet, animated: true)
        }
        share.accessibilityLabel = T.s("나누기", "Share", "共有", "分享")
        navigationItem.rightBarButtonItem = share
    }
}
