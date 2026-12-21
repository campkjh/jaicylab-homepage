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

// MARK: - 글꼴(사장 261209 "워크키퍼처럼 글꼴") — 무료(SIL OFL) 한글 글꼴, Fonts/ 폴더에 담아 실행 때 등록

struct AdmFontDef {
    let id: String
    let name: String
    /// PostScript 이름(nil = 기기 기본 글꼴)
    let postScript: String?
    /// 같은 크기에서 작아 보이는 손글씨류는 키운다
    let scale: CGFloat
}

enum AdmFonts {
    static let all: [AdmFontDef] = [
        AdmFontDef(id: "basic", name: "기본", postScript: nil, scale: 1),
        AdmFontDef(id: "bubble", name: "버블", postScript: "Jua-Regular", scale: 1),
        AdmFontDef(id: "sunflower", name: "선플라워", postScript: "Sunflower-Medium", scale: 1),
        AdmFontDef(id: "serif", name: "명조", postScript: "SongMyung-Regular", scale: 1),
        AdmFontDef(id: "poster", name: "포스터", postScript: "BlackHanSans-Regular", scale: 0.96),
        AdmFontDef(id: "pen", name: "손글씨", postScript: "NanumPen-Regular", scale: 1.28),
        AdmFontDef(id: "cute", name: "큐트", postScript: "CuteFont-Regular", scale: 1.22),
        AdmFontDef(id: "singleday", name: "싱글데이", postScript: "SingleDay-Regular", scale: 1.08),
        AdmFontDef(id: "editor", name: "에디터", postScript: "NanumGothicCoding", scale: 0.96),
    ]

    private static func key() -> String {
        "JaicyLabAdminFont:" + (UserDefaults.standard.string(forKey: "JaicyLabAdminLastId") ?? "default")
    }

    private(set) static var current: AdmFontDef = load()
    /// 어드민 화면일 때만 글꼴을 바꾼다(고객 화면은 기기 글꼴)
    static var active = false

    private static func load() -> AdmFontDef {
        let id = UserDefaults.standard.string(forKey: key()) ?? "basic"
        return all.first { $0.id == id } ?? all[0]
    }

    static func reload() { current = load() }

    static func set(_ font: AdmFontDef) {
        UserDefaults.standard.set(font.id, forKey: key())
        current = font
    }

    /// 앱 시작 때 한 번 — Fonts/*.ttf 등록 + UIFont.systemFont 갈아 끼우기
    static func bootstrap() {
        if let dir = Bundle.main.url(forResource: "Fonts", withExtension: nil),
           let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for url in files where url.pathExtension.lowercased() == "ttf" {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
        UIFont.admInstallFontSwap()
    }

    /// 고른 글꼴(없으면 nil = 기기 글꼴 그대로)
    static func custom(_ size: CGFloat, _ def: AdmFontDef? = nil) -> UIFont? {
        let d = def ?? current
        guard let ps = d.postScript else { return nil }
        return UIFont(name: ps, size: (size * d.scale).rounded(.toNearestOrEven))
    }
}

extension UIFont {
    private static var admSwapped = false

    static func admInstallFontSwap() {
        guard !admSwapped else { return }
        admSwapped = true
        let pairs: [(Selector, Selector)] = [
            (#selector(UIFont.systemFont(ofSize:weight:)), #selector(UIFont.adm_systemFont(ofSize:weight:))),
            (#selector(UIFont.systemFont(ofSize:)), #selector(UIFont.adm_systemFont(ofSize:))),
            (#selector(UIFont.boldSystemFont(ofSize:)), #selector(UIFont.adm_boldSystemFont(ofSize:))),
        ]
        for (a, b) in pairs {
            guard let m1 = class_getClassMethod(UIFont.self, a), let m2 = class_getClassMethod(UIFont.self, b) else { continue }
            method_exchangeImplementations(m1, m2)
        }
    }

    // 바뀐 뒤엔 adm_* 를 부르면 원래 시스템 글꼴이 나온다
    @objc class func adm_systemFont(ofSize size: CGFloat, weight: UIFont.Weight) -> UIFont {
        if AdmFonts.active, let f = AdmFonts.custom(size) { return f }
        return adm_systemFont(ofSize: size, weight: weight)
    }

    @objc class func adm_systemFont(ofSize size: CGFloat) -> UIFont {
        if AdmFonts.active, let f = AdmFonts.custom(size) { return f }
        return adm_systemFont(ofSize: size)
    }

    @objc class func adm_boldSystemFont(ofSize size: CGFloat) -> UIFont {
        if AdmFonts.active, let f = AdmFonts.custom(size) { return f }
        return adm_boldSystemFont(ofSize: size)
    }
}

// MARK: - 맞춤 설정 시트(인스타 '맞춤 설정' 견본: [테마 | 글꼴] · 카드 고르기 · 적용)

final class AdminLookSheet: UIViewController {
    private enum Pane { case theme, font }
    private var pane: Pane = .theme
    private var draftTheme = AdmThemes.current
    private var draftFont = AdmFonts.current

    private let themeTab = UIButton(type: .system)
    private let fontTab = UIButton(type: .system)
    private let indicator = UIView()
    private let themeScroll = UIScrollView()
    private let fontScroll = UIScrollView()
    private let applyButton = UIButton(type: .system)
    private var themeCards: [String: LookThemeCard] = [:]
    private var fontCards: [String: LookFontCard] = [:]
    private var indicatorX: NSLayoutConstraint!

    static func present(from vc: UIViewController) {
        let sheet = AdminLookSheet()
        sheet.modalPresentationStyle = .pageSheet
        if let s = sheet.sheetPresentationController {
            s.detents = [.large()]
            s.prefersGrabberVisible = true
            s.preferredCornerRadius = 32
        }
        vc.present(sheet, animated: true)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AdmTheme.dyn(0x111A30, 0xFFFFFF)

        let title = UILabel()
        title.text = "맞춤 설정"
        title.font = .systemFont(ofSize: 17, weight: .bold)
        title.textColor = AdmTheme.ink
        title.textAlignment = .center

        for (b, t) in [(themeTab, "테마"), (fontTab, "글꼴")] {
            var c = UIButton.Configuration.plain()
            c.attributedTitle = AttributedString(t, attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 16, weight: .semibold)]))
            b.configuration = c
        }
        themeTab.addAction(UIAction { [weak self] _ in self?.switchTab(.theme) }, for: .touchUpInside)
        fontTab.addAction(UIAction { [weak self] _ in self?.switchTab(.font) }, for: .touchUpInside)
        let tabs = UIStackView(arrangedSubviews: [themeTab, fontTab])
        tabs.distribution = .fillEqually
        let hairline = UIView()
        hairline.backgroundColor = AdmTheme.line
        indicator.backgroundColor = AdmTheme.ink
        indicator.layer.cornerRadius = 1.25

        [title, tabs, hairline, indicator, themeScroll, fontScroll].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }
        let bottom = makeBottom()
        indicatorX = indicator.centerXAnchor.constraint(equalTo: themeTab.centerXAnchor)
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: view.topAnchor, constant: 26),
            title.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            tabs.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 14),
            tabs.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            tabs.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            tabs.heightAnchor.constraint(equalToConstant: 46),
            hairline.topAnchor.constraint(equalTo: tabs.bottomAnchor),
            hairline.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            hairline.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale),
            indicator.bottomAnchor.constraint(equalTo: hairline.bottomAnchor),
            indicator.widthAnchor.constraint(equalToConstant: 64),
            indicator.heightAnchor.constraint(equalToConstant: 2.5),
            indicatorX,
        ])
        for scroll in [themeScroll, fontScroll] {
            scroll.alwaysBounceVertical = true
            NSLayoutConstraint.activate([
                scroll.topAnchor.constraint(equalTo: hairline.bottomAnchor),
                scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
                scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
                scroll.bottomAnchor.constraint(equalTo: bottom.topAnchor),
            ])
        }
        buildThemeGrid()
        buildFontGrid()
        switchTab(.theme, animated: false)
        refresh()
    }

    private func makeBottom() -> UIView {
        let bar = UIView()
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.backgroundColor = view.backgroundColor
        view.addSubview(bar)
        let line = UIView()
        line.backgroundColor = AdmTheme.line
        line.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(line)
        applyButton.translatesAutoresizingMaskIntoConstraints = false
        applyButton.addAction(UIAction { [weak self] _ in self?.apply() }, for: .touchUpInside)
        bar.addSubview(applyButton)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            line.topAnchor.constraint(equalTo: bar.topAnchor),
            line.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            line.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            line.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale),
            applyButton.topAnchor.constraint(equalTo: bar.topAnchor, constant: 14),
            applyButton.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 16),
            applyButton.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -16),
            applyButton.heightAnchor.constraint(equalToConstant: AdmMetric.buttonH),
            applyButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
        ])
        return bar
    }

    private func grid(in scroll: UIScrollView, columns: Int, spacing: CGFloat, top: UIView?, cells: [UIView]) {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = spacing + 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        if let top { stack.addArrangedSubview(top); stack.setCustomSpacing(18, after: top) }
        for start in stride(from: 0, to: cells.count, by: columns) {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = spacing
            row.distribution = .fillEqually
            row.alignment = .top
            for i in start..<(start + columns) { row.addArrangedSubview(i < cells.count ? cells[i] : UIView()) }
            stack.addArrangedSubview(row)
        }
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 22),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
        ])
    }

    private func buildThemeGrid() {
        let cells: [UIView] = AdmThemes.all.map { theme in
            let card = LookThemeCard(theme: theme)
            card.addAction(UIAction { [weak self] _ in self?.pick(theme: theme) }, for: .touchUpInside)
            themeCards[theme.id] = card
            return card
        }
        grid(in: themeScroll, columns: 3, spacing: 12, top: nil, cells: cells)
    }

    private func buildFontGrid() {
        let note = UILabel()
        note.text = "어드민 화면 글꼴을 골라 보세요."
        note.font = .systemFont(ofSize: 14, weight: .regular)
        note.textColor = AdmTheme.inkMuted
        note.textAlignment = .center
        let cells: [UIView] = AdmFonts.all.map { font in
            let card = LookFontCard(font: font)
            card.addAction(UIAction { [weak self] _ in self?.pick(font: font) }, for: .touchUpInside)
            fontCards[font.id] = card
            return card
        }
        grid(in: fontScroll, columns: 2, spacing: 14, top: note, cells: cells)
    }

    private func switchTab(_ next: Pane, animated: Bool = true) {
        if next != pane, animated { UISelectionFeedbackGenerator().selectionChanged() }
        pane = next
        themeScroll.isHidden = next != .theme
        fontScroll.isHidden = next != .font
        themeTab.configuration?.baseForegroundColor = next == .theme ? AdmTheme.ink : AdmTheme.inkMuted
        fontTab.configuration?.baseForegroundColor = next == .font ? AdmTheme.ink : AdmTheme.inkMuted
        indicatorX.isActive = false
        indicatorX = indicator.centerXAnchor.constraint(equalTo: (next == .theme ? themeTab : fontTab).centerXAnchor)
        indicatorX.isActive = true
        if animated {
            UIView.animate(withDuration: 0.32, delay: 0, usingSpringWithDamping: 0.86, initialSpringVelocity: 0) { self.view.layoutIfNeeded() }
        }
    }

    private func pick(theme: AdmThemeDef) {
        guard theme.id != draftTheme.id else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        draftTheme = theme
        refresh()
    }

    private func pick(font: AdmFontDef) {
        guard font.id != draftFont.id else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        draftFont = font
        refresh()
    }

    private var changed: Bool { draftTheme.id != AdmThemes.current.id || draftFont.id != AdmFonts.current.id }

    private func refresh() {
        let accent = UIColor(admHex: draftTheme.accent)
        themeCards.forEach { $0.value.setOn($0.key == draftTheme.id) }
        fontCards.forEach { $0.value.setOn($0.key == draftFont.id, accent: accent) }
        var c: UIButton.Configuration
        if #available(iOS 26.0, *) { c = .prominentGlass() } else { c = .filled() }
        c.cornerStyle = .fixed
        c.background.cornerRadius = AdmMetric.buttonR
        c.baseBackgroundColor = changed ? accent : accent.withAlphaComponent(0.45)
        c.baseForegroundColor = .white
        c.attributedTitle = AttributedString("적용", attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 17, weight: .semibold)]))
        applyButton.configuration = c
        applyButton.isUserInteractionEnabled = changed
        applyButton.accessibilityTraits = changed ? .button : [.button, .notEnabled]
    }

    private func apply() {
        guard changed else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        AdmThemes.set(draftTheme)
        AdmFonts.set(draftFont)
        let label = "\(draftTheme.name) 테마 · \(draftFont.name) 글꼴"
        let scene = sceneDelegate   // 닫힌 뒤엔 창이 없어 미리 잡아 둔다
        dismiss(animated: true) {
            scene?.reloadAdmin(reopenTheme: true)
            OLToast.show("적용했어요", kind: .success, description: label)
        }
    }
}

/// 테마 카드: 세로 그림(r12) + 이름. 고르면 강조색 테두리 + 체크
private final class LookThemeCard: UIControl {
    private let image = UIImageView()
    private let ring = UIView()
    private let check = UIImageView(image: UIImage(systemName: "checkmark.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .bold)))
    private let name = UILabel()
    private let theme: AdmThemeDef

    init(theme: AdmThemeDef) {
        self.theme = theme
        super.init(frame: .zero)
        isAccessibilityElement = true
        accessibilityLabel = "\(theme.name) 테마"
        image.image = UIImage(named: "Theme-\(theme.id)") ?? Self.fallback(theme)
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        image.layer.cornerRadius = 12
        image.layer.cornerCurve = .continuous
        image.backgroundColor = UIColor(admHex: theme.soft)
        ring.layer.cornerRadius = 15
        ring.layer.cornerCurve = .continuous
        ring.layer.borderWidth = 3
        ring.layer.borderColor = UIColor(admHex: theme.accent).cgColor
        check.tintColor = .white
        check.backgroundColor = UIColor(admHex: theme.accent)
        check.layer.cornerRadius = 11
        check.clipsToBounds = true
        name.text = theme.name
        name.font = .systemFont(ofSize: 14, weight: .regular)
        name.textColor = AdmTheme.ink
        [ring, image, check, name].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            $0.isUserInteractionEnabled = false
            addSubview($0)
        }
        NSLayoutConstraint.activate([
            image.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            image.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 3),
            image.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -3),
            image.heightAnchor.constraint(equalTo: image.widthAnchor, multiplier: 5 / 3),
            ring.topAnchor.constraint(equalTo: image.topAnchor, constant: -3),
            ring.leadingAnchor.constraint(equalTo: image.leadingAnchor, constant: -3),
            ring.trailingAnchor.constraint(equalTo: image.trailingAnchor, constant: 3),
            ring.bottomAnchor.constraint(equalTo: image.bottomAnchor, constant: 3),
            check.topAnchor.constraint(equalTo: image.topAnchor, constant: 8),
            check.trailingAnchor.constraint(equalTo: image.trailingAnchor, constant: -8),
            check.widthAnchor.constraint(equalToConstant: 22),
            check.heightAnchor.constraint(equalToConstant: 22),
            name.topAnchor.constraint(equalTo: ring.bottomAnchor, constant: 7),
            name.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 3),
            name.trailingAnchor.constraint(equalTo: trailingAnchor),
            name.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        setOn(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func setOn(_ on: Bool) {
        ring.isHidden = !on
        check.isHidden = !on
        name.font = .systemFont(ofSize: 14, weight: on ? .semibold : .regular)
        accessibilityTraits = on ? [.button, .selected] : .button
    }

    override var isHighlighted: Bool {
        didSet { UIView.animate(withDuration: 0.16) { self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.96, y: 0.96) : .identity } }
    }

    /// 그림이 아직 없을 때: 테마 그라데이션 + 둥근 빛
    static func fallback(_ t: AdmThemeDef) -> UIImage {
        let size = CGSize(width: 300, height: 500)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [UIColor(admHex: t.soft).cgColor, UIColor(admHex: t.grad[0]).cgColor, UIColor(admHex: t.grad[2]).cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.55, 1])!
            ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            UIColor.white.withAlphaComponent(0.28).setFill()
            UIBezierPath(ovalIn: CGRect(x: 60, y: 140, width: 180, height: 180)).fill()
        }
    }
}

/// 글꼴 카드: 회색 판(r16)에 그 글꼴로 쓴 이름. 고르면 강조색 테두리
private final class LookFontCard: UIControl {
    private let label = UILabel()
    private let font: AdmFontDef

    init(font: AdmFontDef) {
        self.font = font
        super.init(frame: .zero)
        backgroundColor = AdmTheme.fill
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        isAccessibilityElement = true
        accessibilityLabel = "\(font.name) 글꼴"
        label.text = font.name
        label.font = AdmFonts.custom(26, font) ?? UIFont.adm_systemFont(ofSize: 26, weight: .medium)
        label.textColor = AdmTheme.ink
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        label.isUserInteractionEnabled = false
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 112),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func setOn(_ on: Bool, accent: UIColor) {
        layer.borderWidth = on ? 3 : 0
        layer.borderColor = accent.cgColor
        accessibilityTraits = on ? [.button, .selected] : .button
    }

    override var isHighlighted: Bool {
        didSet { UIView.animate(withDuration: 0.16) { self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.96, y: 0.96) : .identity } }
    }
}
