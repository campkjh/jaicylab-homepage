import UIKit

/// 어드민 테마(사장 261209 "타임키퍼처럼 테마 적용") — 타임키퍼 lib/theme/themes.ts 의 색 묶음 중 캐릭터 그림이 없는 것만.
/// 이 목록 하나가 진실: AdmTheme.brand/brandSoft/canvas · 달력 오늘 동그라미 · 탭 켬 색 · 팝업 주 단추(OLAccent)가 모두 여기서 나온다.
/// 저장 = 기기 UserDefaults(계정 아이디별). 바꾸면 어드민 탭바를 새로 만들어 전 화면에 바로 칠한다.
struct AdmThemeDef {
    let id: String
    let name: String
    /// 강조(탭 켬·주 단추·오늘 동그라미·칩 켬)
    let accent: UInt32
    /// 흰 바탕 위 강조 글자
    let text: UInt32
    /// 옅은 강조 면(칩 켬 바탕)
    let soft: UInt32
    /// 화면 바탕 아주 옅은 물(라이트)
    let page: UInt32
    /// 주 단추 그라데이션 3점
    let grad: [UInt32]
}

enum AdmThemes {
    static let all: [AdmThemeDef] = [
        AdmThemeDef(id: "basic", name: "기본", accent: 0x3182F6, text: 0x1B64DA, soft: 0xE8F3FF, page: 0xF2F4F6, grad: [0x5C92F2, 0x4B83EE, 0x4880EC]),
        AdmThemeDef(id: "sakura", name: "벚꽃", accent: 0xE2557D, text: 0xB8325C, soft: 0xFFF0F4, page: 0xFFF7F9, grad: [0xF28BA8, 0xE2557D, 0xD94A74]),
        AdmThemeDef(id: "ocean", name: "바다", accent: 0x1489C2, text: 0x0F6F9E, soft: 0xE4F4FB, page: 0xF5FBFE, grad: [0x3BB0E0, 0x1489C2, 0x0F78B0]),
        AdmThemeDef(id: "matcha", name: "말차", accent: 0x3F8F4A, text: 0x2E7038, soft: 0xEEF7EC, page: 0xF7FBF5, grad: [0x6BAE5E, 0x3F8F4A, 0x337A3D]),
        AdmThemeDef(id: "peach", name: "복숭아", accent: 0xE35F52, text: 0xBF4336, soft: 0xFFF0EE, page: 0xFFF8F6, grad: [0xF58C7A, 0xE35F52, 0xD65045]),
        AdmThemeDef(id: "starry", name: "밤하늘", accent: 0x7B5CE0, text: 0x5E3FC4, soft: 0xF2EEFF, page: 0xF9F7FF, grad: [0x9B7BF2, 0x7B5CE0, 0x6C4EE0]),
        AdmThemeDef(id: "snow", name: "겨울", accent: 0xCF4646, text: 0xB12E2E, soft: 0xFDEEEE, page: 0xF6F9FC, grad: [0xE2706A, 0xCF4646, 0xBD3A3A]),
        AdmThemeDef(id: "ink", name: "먹색", accent: 0x3D4260, text: 0x2E3250, soft: 0xEEEFF5, page: 0xF7F7FA, grad: [0x5A6085, 0x3D4260, 0x2E3250]),
        AdmThemeDef(id: "cocoa", name: "코코아", accent: 0xA8652E, text: 0x8A5022, soft: 0xF8EEE3, page: 0xFCF8F3, grad: [0xC98A4E, 0xA8652E, 0x94561F]),
        AdmThemeDef(id: "mint", name: "민트", accent: 0x0B9483, text: 0x0A7D70, soft: 0xE6F7F4, page: 0xF5FBF9, grad: [0x2CC3B0, 0x0B9483, 0x08806F]),
    ]

    private static func key() -> String {
        let owner = UserDefaults.standard.string(forKey: "JaicyLabAdminLastId") ?? "default"
        return "JaicyLabAdminTheme:\(owner)"
    }

    /// 지금 테마(그릴 때마다 읽는다 — 동적 색이 이걸 본다)
    private(set) static var current: AdmThemeDef = load()

    private static func load() -> AdmThemeDef {
        let id = UserDefaults.standard.string(forKey: key()) ?? "basic"
        return all.first { $0.id == id } ?? all[0]
    }

    static var isBasic: Bool { current.id == "basic" }

    /// 로그인한 계정이 바뀌었을 때(어드민 탭바를 만들 때) 다시 읽는다
    static func reload() {
        current = load()
        applyToPopups()
    }

    static func set(_ theme: AdmThemeDef) {
        UserDefaults.standard.set(theme.id, forKey: key())
        current = theme
        applyToPopups()
    }

    /// 원라인 카드 팝업 주 단추·약한 단추도 테마 색으로(기본이면 원래 파랑)
    static func applyToPopups() {
        if isBasic {
            OLAccent.gradient = nil
            OLAccent.tint = nil
        } else {
            let c = current
            let glow = UIColor(admHex: c.grad[0]).mixed(with: .white, 0.3).rgb
            OLAccent.gradient = (c.grad, glow)
            OLAccent.tint = c.accent
        }
    }

    // MARK: 동적 색(AdmTheme 이 쓴다)

    /// 강조 — 라이트 = accent · 다크 = 남색 위에서 읽히게 밝힌 accent(기본은 웹 어드민 하늘색)
    static let brand = UIColor { trait in
        let c = current
        if trait.userInterfaceStyle == .dark {
            return c.id == "basic" ? UIColor(admHex: 0x79B8EC) : UIColor(admHex: c.accent).mixed(with: .white, 0.32)
        }
        return UIColor(admHex: c.accent)
    }
    /// 옅은 강조 면
    static let brandSoft = UIColor { trait in
        let c = current
        if trait.userInterfaceStyle == .dark {
            return c.id == "basic" ? UIColor(admHex: 0x1E3253) : UIColor(admHex: 0x0B1226).mixed(with: UIColor(admHex: c.accent), 0.26)
        }
        return UIColor(admHex: c.soft)
    }
    /// 화면 바탕 — 라이트 = 쿨그레이에 테마 물 아주 살짝 · 다크 = 남색에 테마 물 살짝
    static let canvas = UIColor { trait in
        let c = current
        if trait.userInterfaceStyle == .dark {
            return c.id == "basic" ? UIColor(admHex: 0x0B1226) : UIColor(admHex: 0x0B1226).mixed(with: UIColor(admHex: c.accent), 0.05)
        }
        return c.id == "basic" ? UIColor(admHex: 0xF2F4F6) : UIColor(admHex: 0xF2F4F6).mixed(with: UIColor(admHex: c.accent), 0.05)
    }
    /// 달력처럼 흰 바탕 화면(라이트) — 테마 page 물
    static let page = UIColor { trait in
        let c = current
        if trait.userInterfaceStyle == .dark {
            return c.id == "basic" ? UIColor(admHex: 0x0B1226) : UIColor(admHex: 0x0B1226).mixed(with: UIColor(admHex: c.accent), 0.05)
        }
        return c.id == "basic" ? .white : UIColor(admHex: c.page)
    }
    /// 오늘 동그라미 등 채운 강조(라이트·다크 같은 accent)
    static let solid = UIColor { _ in UIColor(admHex: current.accent) }
    /// 탭 켬 색 — 기본은 글자색(ink), 테마는 강조색
    static let tab = UIColor { trait in
        isBasic ? (trait.userInterfaceStyle == .dark ? UIColor(admHex: 0xEEF3FB) : UIColor(admHex: 0x191F28)) : brand.resolvedColor(with: trait)
    }
}

extension UIColor {
    /// 두 색 섞기(amount 0 = 나, 1 = other)
    func mixed(with other: UIColor, _ amount: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = max(0, min(1, amount))
        return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: a1 + (a2 - a1) * t)
    }

    var rgb: UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return (UInt32(max(0, min(1, r)) * 255) << 16) | (UInt32(max(0, min(1, g)) * 255) << 8) | UInt32(max(0, min(1, b)) * 255)
    }
}

// MARK: - 테마 고르기 화면(마이페이지 › 테마)

/// 위 = 미리 보기 카드(칩·오늘 동그라미·주 단추), 아래 = 3열 색 동그라미. 누르면 바로 저장하고 어드민 전체를 새로 칠한다.
final class AdminThemeViewController: UIViewController {
    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private let grid = UIStackView()
    private var cells: [String: ThemeSwatch] = [:]

    init() {
        super.init(nibName: nil, bundle: nil)
        title = "테마"
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AdmTheme.canvas
        scroll.alwaysBounceVertical = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        stack.axis = .vertical
        stack.spacing = AdmMetric.labelGap
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: AdmMetric.side),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -AdmMetric.side),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -32),
        ])

        stack.addArrangedSubview(sectionLabel("미리 보기"))
        stack.addArrangedSubview(PreviewCard())
        stack.setCustomSpacing(AdmMetric.sectionGap, after: stack.arrangedSubviews.last!)
        stack.addArrangedSubview(sectionLabel("색"))

        let card = UIView()
        card.backgroundColor = AdmTheme.surface
        card.layer.cornerRadius = AdmMetric.cardRadius
        card.layer.cornerCurve = .continuous
        grid.axis = .vertical
        grid.spacing = 18
        grid.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: card.topAnchor, constant: 20),
            grid.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: AdmMetric.cardPad),
            grid.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -AdmMetric.cardPad),
            grid.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -20),
        ])
        let perRow = 4
        for start in stride(from: 0, to: AdmThemes.all.count, by: perRow) {
            let row = UIStackView()
            row.axis = .horizontal
            row.distribution = .fillEqually
            for i in start..<(start + perRow) {
                if i < AdmThemes.all.count {
                    let theme = AdmThemes.all[i]
                    let swatch = ThemeSwatch(theme: theme)
                    swatch.addAction(UIAction { [weak self] _ in self?.choose(theme) }, for: .touchUpInside)
                    cells[theme.id] = swatch
                    row.addArrangedSubview(swatch)
                } else {
                    row.addArrangedSubview(UIView())
                }
            }
            grid.addArrangedSubview(row)
        }
        stack.addArrangedSubview(card)
        let foot = UILabel()
        foot.text = "어드민 화면 전체(탭·단추·달력·팝업)에 바로 적용돼요. 이 기기에만 저장돼요."
        foot.font = AdmType.caption
        foot.textColor = AdmTheme.inkMuted
        foot.numberOfLines = 0
        stack.setCustomSpacing(8, after: card)
        stack.addArrangedSubview(foot)
        mark()
    }

    private func sectionLabel(_ text: String) -> UIView {
        let l = UILabel()
        l.text = text
        l.font = AdmType.caption
        l.textColor = AdmTheme.inkMuted
        let wrap = UIView()
        l.translatesAutoresizingMaskIntoConstraints = false
        wrap.addSubview(l)
        NSLayoutConstraint.activate([
            l.topAnchor.constraint(equalTo: wrap.topAnchor),
            l.bottomAnchor.constraint(equalTo: wrap.bottomAnchor),
            l.leadingAnchor.constraint(equalTo: wrap.leadingAnchor, constant: 4),
            l.trailingAnchor.constraint(equalTo: wrap.trailingAnchor),
        ])
        return wrap
    }

    private func mark() {
        cells.forEach { $0.value.isOn = $0.key == AdmThemes.current.id }
    }

    private func choose(_ theme: AdmThemeDef) {
        guard theme.id != AdmThemes.current.id else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        AdmThemes.set(theme)
        mark()
        // 어드민 탭바를 새로 만들어 전 화면을 새 색으로 — 마이 탭 › 테마 화면으로 돌아온다
        sceneDelegate?.reloadAdmin(reopenTheme: true)
        OLToast.show("\(theme.name) 테마로 바꿨어요")
    }
}

/// 색 동그라미 하나(그라데이션 원 52 + 이름). 고르면 바깥 고리 + 체크.
private final class ThemeSwatch: UIControl {
    private let ring = UIView()
    private let dot = UIView()
    private let gradient = CAGradientLayer()
    private let check = UIImageView(image: UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .bold)))
    private let name = UILabel()
    private let theme: AdmThemeDef

    var isOn = false { didSet { update() } }

    init(theme: AdmThemeDef) {
        self.theme = theme
        super.init(frame: .zero)
        accessibilityLabel = "\(theme.name) 테마"
        accessibilityTraits = .button
        isAccessibilityElement = true
        [ring, dot, check, name].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; $0.isUserInteractionEnabled = false; addSubview($0) }
        ring.layer.cornerRadius = 30
        ring.layer.borderWidth = 2
        dot.layer.cornerRadius = 25
        dot.clipsToBounds = true
        gradient.colors = theme.grad.map { UIColor(admHex: $0).cgColor }
        gradient.startPoint = CGPoint(x: 0, y: 0)
        gradient.endPoint = CGPoint(x: 1, y: 1)
        dot.layer.addSublayer(gradient)
        check.tintColor = .white
        name.text = theme.name
        name.font = AdmType.chip
        name.textColor = AdmTheme.inkSoft
        name.textAlignment = .center
        NSLayoutConstraint.activate([
            ring.topAnchor.constraint(equalTo: topAnchor),
            ring.centerXAnchor.constraint(equalTo: centerXAnchor),
            ring.widthAnchor.constraint(equalToConstant: 60),
            ring.heightAnchor.constraint(equalToConstant: 60),
            dot.centerXAnchor.constraint(equalTo: ring.centerXAnchor),
            dot.centerYAnchor.constraint(equalTo: ring.centerYAnchor),
            dot.widthAnchor.constraint(equalToConstant: 50),
            dot.heightAnchor.constraint(equalToConstant: 50),
            check.centerXAnchor.constraint(equalTo: dot.centerXAnchor),
            check.centerYAnchor.constraint(equalTo: dot.centerYAnchor),
            name.topAnchor.constraint(equalTo: ring.bottomAnchor, constant: 6),
            name.leadingAnchor.constraint(equalTo: leadingAnchor),
            name.trailingAnchor.constraint(equalTo: trailingAnchor),
            name.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        update()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradient.frame = dot.bounds
    }

    override var isHighlighted: Bool {
        didSet { UIView.animate(withDuration: 0.18) { self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.94, y: 0.94) : .identity } }
    }

    private func update() {
        ring.layer.borderColor = isOn ? UIColor(admHex: theme.accent).cgColor : UIColor.clear.cgColor
        check.isHidden = !isOn
        name.textColor = isOn ? AdmTheme.ink : AdmTheme.inkSoft
        name.font = isOn ? UIFont.systemFont(ofSize: 13, weight: .bold) : AdmType.chip
        accessibilityTraits = isOn ? [.button, .selected] : .button
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        update()
    }
}

/// 미리 보기: 칩 줄 · 오늘 동그라미 달력 한 줄 · 주 단추
private final class PreviewCard: UIView {
    init() {
        super.init(frame: .zero)
        backgroundColor = AdmThemes.page
        layer.cornerRadius = AdmMetric.cardRadius
        layer.cornerCurve = .continuous
        let v = UIStackView()
        v.axis = .vertical
        v.spacing = 16
        v.translatesAutoresizingMaskIntoConstraints = false
        addSubview(v)
        NSLayoutConstraint.activate([
            v.topAnchor.constraint(equalTo: topAnchor, constant: 18),
            v.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AdmMetric.cardPad),
            v.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -AdmMetric.cardPad),
            v.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -18),
        ])

        let chips = UIStackView()
        chips.axis = .horizontal
        chips.spacing = 8
        for (i, t) in ["전체", "신규", "완료"].enumerated() {
            let chip = AdmFolderChip(title: t)
            chip.isOn = i == 0
            chip.count = [12, 3, nil][i]
            chip.isUserInteractionEnabled = false
            chips.addArrangedSubview(chip)
        }
        chips.addArrangedSubview(UIView())
        v.addArrangedSubview(chips)

        let week = UIStackView()
        week.axis = .horizontal
        week.distribution = .fillEqually
        for (i, d) in [7, 8, 9, 10, 11, 12, 13].enumerated() {
            let l = UILabel()
            l.text = "\(d)"
            l.textAlignment = .center
            l.font = .monospacedDigitSystemFont(ofSize: 16, weight: i == 2 ? .bold : .medium)
            l.textColor = i == 2 ? .white : (i == 0 ? AdmTheme.danger : AdmTheme.ink)
            if i == 2 {
                l.backgroundColor = AdmThemes.solid
                l.layer.cornerRadius = 16
                l.clipsToBounds = true
            }
            l.heightAnchor.constraint(equalToConstant: 32).isActive = true
            let wrap = UIView()
            l.translatesAutoresizingMaskIntoConstraints = false
            wrap.addSubview(l)
            NSLayoutConstraint.activate([
                l.centerXAnchor.constraint(equalTo: wrap.centerXAnchor),
                l.topAnchor.constraint(equalTo: wrap.topAnchor),
                l.bottomAnchor.constraint(equalTo: wrap.bottomAnchor),
                l.widthAnchor.constraint(equalToConstant: 32),
            ])
            week.addArrangedSubview(wrap)
        }
        v.addArrangedSubview(week)

        let button = PreviewButton()
        button.heightAnchor.constraint(equalToConstant: AdmMetric.buttonH).isActive = true
        v.addArrangedSubview(button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}

private final class PreviewButton: UIView {
    private let gradient = CAGradientLayer()
    private let label = UILabel()

    init() {
        super.init(frame: .zero)
        layer.cornerRadius = AdmMetric.buttonR
        layer.cornerCurve = .continuous
        clipsToBounds = true
        gradient.colors = AdmThemes.current.grad.map { UIColor(admHex: $0).cgColor }
        gradient.startPoint = CGPoint(x: 0, y: 0.41)
        gradient.endPoint = CGPoint(x: 1, y: 0.59)
        layer.addSublayer(gradient)
        label.text = "저장하기"
        label.font = AdmType.headline
        label.textColor = .white
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradient.frame = bounds
    }
}

private final class ThemeChipLabel: UILabel {
    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: s.width + AdmMetric.chipPad * 2, height: s.height)
    }
    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.insetBy(dx: AdmMetric.chipPad, dy: 0))
    }
}
