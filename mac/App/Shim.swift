import AppKit

// 아이폰 앱과 같이 쓰는 파일(AdminContractPDF · AdminBodyCodec)이 부르는 UIKit 이름을 맥 것으로 이어 준다.

typealias UIColor = NSColor
typealias UIFont = NSFont
typealias UIImage = NSImage
typealias UIBezierPath = NSBezierPath

func UIRectFill(_ rect: CGRect) { rect.fill(using: .sourceOver) }

extension NSColor {
    convenience init(admHex hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension NSFont {
    var lineHeight: CGFloat { ascender - descender + leading }
    static func adm_systemFont(ofSize size: CGFloat, weight: Weight) -> NSFont { .systemFont(ofSize: size, weight: weight) }
}

extension NSFontDescriptor.SymbolicTraits {
    static var traitBold: NSFontDescriptor.SymbolicTraits { .bold }
}

extension NSBezierPath {
    convenience init(roundedRect rect: CGRect, cornerRadius r: CGFloat) { self.init(roundedRect: rect, xRadius: r, yRadius: r) }
}

extension NSImage {
    enum ShimMode { case alwaysOriginal, alwaysTemplate }
    /// 로고처럼 한 색으로 그린 그림을 그 색으로 물들인다
    func withTintColor(_ color: NSColor, renderingMode: ShimMode) -> NSImage {
        let base = self
        return NSImage(size: size, flipped: false) { rect in
            base.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }
}

final class UIGraphicsImageRendererFormat { var scale: CGFloat = 2 }

struct UIGraphicsImageRenderer {
    let size: CGSize
    var format = UIGraphicsImageRendererFormat()

    func image(_ draw: (CGContext) -> Void) -> NSImage {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(size.width * format.scale)), pixelsHigh: Int(ceil(size.height * format.scale)), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.current = ctx
        draw(ctx.cgContext)
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: size)
        image.addRepresentation(rep)
        return image
    }
}

final class UIGraphicsPDFRendererFormat { var documentInfo: [String: Any] = [:] }

/// 왼쪽 위가 (0,0)인 PDF 그리개 — UIGraphicsPDFRenderer 와 같은 쓰임
struct UIGraphicsPDFRenderer {
    let bounds: CGRect
    let format: UIGraphicsPDFRendererFormat

    final class Context {
        let cgContext: CGContext
        private let bounds: CGRect
        private var open = false
        init(_ c: CGContext, _ b: CGRect) { cgContext = c; bounds = b }

        func beginPage() {
            endPage()
            open = true
            cgContext.beginPDFPage(nil)
            cgContext.translateBy(x: 0, y: bounds.height)
            cgContext.scaleBy(x: 1, y: -1)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: cgContext, flipped: true)
        }

        func endPage() {
            guard open else { return }
            cgContext.endPDFPage()
            open = false
        }
    }

    func pdfData(_ actions: (Context) -> Void) -> Data {
        let data = NSMutableData()
        var box = bounds
        guard let consumer = CGDataConsumer(data: data), let cg = CGContext(consumer: consumer, mediaBox: &box, format.documentInfo as CFDictionary) else { return Data() }
        NSGraphicsContext.saveGraphicsState()
        let ctx = Context(cg, bounds)
        actions(ctx)
        ctx.endPage()
        NSGraphicsContext.restoreGraphicsState()
        cg.closePDF()
        return data as Data
    }
}

/// 같이 쓰는 파일이 부르는 테마 값(고른 테마)
enum AdmTheme {
    static var ink: NSColor { Themes.shared.now.nsInk }
    static var inkSoft: NSColor { Themes.shared.now.nsSoft }
    static var brand: NSColor { Themes.shared.now.nsBrand }

    static func won(_ value: Int?) -> String { comma(value ?? 0) + "원" }
    static func comma(_ value: Int) -> String { value.formatted(.number.grouping(.automatic).locale(Locale(identifier: "ko_KR"))) }
}

/// 본문 속 그림 한 장
final class AdmImageAttachment: NSTextAttachment {
    let url: String

    init(url: String) {
        self.url = url
        super.init(data: nil, ofType: nil)
        setDisplay(nil, width: 300)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func setDisplay(_ source: NSImage?, width: CGFloat) {
        let ratio = source.map { $0.size.width > 0 ? $0.size.height / $0.size.width : 0.62 } ?? 0.62
        let w = min(width, source.map { max($0.size.width, 80) } ?? width)
        let size = CGSize(width: w, height: w * ratio)
        image = NSImage(size: size, flipped: false) { rect in
            let path = NSBezierPath(roundedRect: rect, cornerRadius: 8)
            if let source {
                path.addClip()
                source.draw(in: rect)
            } else {
                NSColor.gray.withAlphaComponent(0.15).setFill()
                path.fill()
            }
            return true
        }
        bounds = CGRect(origin: .zero, size: size)
    }
}
