import UIKit

// 애플 시스템 유리(리퀴드 글래스) — 팀 화면의 단추·입력칸은 전부 여기 것만 쓴다(사장 261229 "흉내 말고 네이티브로").
// 단추 = UIButton.Configuration.glass(색을 채우지 않는다 — 사장 261229 "파란색 버튼이 너무 쨍해 그냥 글래스") · 모양은 전부 알약 · 판과 입력칸 = UIGlassEffect. iOS 25 이하는 시스템 채움·흐림으로 대신한다.

enum AdmGlass {
    /// 유리 단추 모양. radius 는 입력칸과 나란히 놓는 단추에만(안 주면 알약)
    static func config(_ title: String? = nil, icon: UIImage? = nil, font: UIFont = AdmType.chip,
                       ink: UIColor = AdmTheme.ink, radius: CGFloat? = nil, side: CGFloat = 14) -> UIButton.Configuration {
        var c: UIButton.Configuration
        if #available(iOS 26.0, *) {
            c = .glass()
        } else {
            c = .gray()
        }
        c.baseForegroundColor = ink
        if let radius {
            c.cornerStyle = .fixed
            c.background.cornerRadius = radius
        } else {
            c.cornerStyle = .capsule
        }
        c.title = title
        c.image = icon
        c.imagePadding = 6
        c.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: side, bottom: 0, trailing: side)
        c.titleLineBreakMode = .byTruncatingTail
        c.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { a in
            var a = a
            a.font = font
            return a
        }
        return c
    }

    static func symbol(_ name: String, _ size: CGFloat = 15, _ weight: UIImage.SymbolWeight = .medium) -> UIImage? {
        UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: weight))
    }

    /// 유리 판(입력칸 · 도구 묶음) — 손이 닿으면 시스템 유리처럼 반응한다
    static func panel(radius: CGFloat? = nil, fallback: CGFloat = 22) -> UIVisualEffectView {
        if #available(iOS 26.0, *) {
            let glass = UIGlassEffect()
            glass.isInteractive = true
            let v = UIVisualEffectView(effect: glass)
            v.cornerConfiguration = radius.map { .corners(radius: .fixed($0)) } ?? .capsule()
            return v
        }
        let v = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
        v.layer.cornerRadius = radius ?? fallback
        v.layer.cornerCurve = .continuous
        v.clipsToBounds = true
        return v
    }

    /// 붙어 있는 유리끼리 하나로 섞이게 하는 그릇
    static func group(spacing: CGFloat) -> UIVisualEffectView {
        if #available(iOS 26.0, *) {
            let effect = UIGlassContainerEffect()
            effect.spacing = spacing
            return UIVisualEffectView(effect: effect)
        }
        return UIVisualEffectView(effect: nil)
    }
}

extension UIView {
    /// 네 변을 안쪽 여백만큼 띄워 붙인다
    func admPin(_ child: UIView, _ inset: UIEdgeInsets = .zero) {
        child.translatesAutoresizingMaskIntoConstraints = false
        addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: topAnchor, constant: inset.top),
            child.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset.bottom),
            child.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset.left),
            child.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset.right),
        ])
    }
}
