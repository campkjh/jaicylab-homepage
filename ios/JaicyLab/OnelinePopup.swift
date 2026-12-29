import UIKit

/// iOS 26부터는 시스템 알림창·고르기 창(애플 리퀴드 글래스)으로 뜬다(사장 261229 "흉내 말고 네이티브로"). 아래 카드는 iOS 25 이하에서만 쓴다.
/// 앱의 모든 팝업(확인창·알림·입력창·고르기 목록)과 토스트는 이 두 타입으로만 띄운다.
/// 팝업 = 원라인 네이티브 카드 팝업(onelineCard, NativeSheet.swift) 그대로:
///   바깥 살짝 어둡게(검정 28% · 다크 45%) · 가운데 유리 판(iOS 26 Liquid Glass + 흰 10%, 그 전 = 얇은 흐림) r34 · 너비 = 화면 −24(최대 416)
///   · 판 안 8pt 테두리로 흰 카드 r26(다크 #232428) · 제목 17 굵게 · 설명 17 회색 · 단추 52·r16(보조 = 연한 파랑 #ECF2FE/파란 글,
///   주 = 원라인 로그인 그라데이션, 위험 = 빨강 #FF4D4D) · 입력칸 = #F2F4F6 r14 · 바깥 누르면 닫힘(취소로 처리) · 자판이 뜨면 자판 위 가운데.
///   나타남 = 유리가 맺히며 카드와 함께 아래 28pt 에서 0.96 → 1 튕겨 오름 · 닫힘 = 0.2초 아래로 살짝 내려가며 걷힘.
/// 토스트 = 원라인 유리 알약(NativeToast.swift) 그대로: 안전영역 바로 아래 + 8 · 종류 아이콘 20 · 글 15 · 설명 13 · 한 번에 하나 ·
///   제자리 위 14pt 에서 맺히며 튕김 · 위로 쏙 0.22초 · 누르거나 위로 밀면 닫힘 · 2초(오류 3초).
enum OLPopup {
    struct Button {
        enum Role { case normal, primary, destructive, cancel }
        let title: String
        let role: Role
        let action: (() -> Void)?

        init(_ title: String, role: Role = .normal, action: (() -> Void)? = nil) {
            self.title = title
            self.role = role
            self.action = action
        }
    }

    struct Field {
        let placeholder: String
        let text: String?
        let secure: Bool
        let keyboard: UIKeyboardType
        let contentType: UITextContentType?

        init(_ placeholder: String, text: String? = nil, secure: Bool = false, keyboard: UIKeyboardType = .default, contentType: UITextContentType? = nil) {
            self.placeholder = placeholder
            self.text = text
            self.secure = secure
            self.keyboard = keyboard
            self.contentType = contentType
        }
    }

    struct MenuItem {
        let title: String
        let symbol: String?
        let destructive: Bool
        let action: () -> Void

        init(_ title: String, symbol: String? = nil, destructive: Bool = false, action: @escaping () -> Void) {
            self.title = title
            self.symbol = symbol
            self.destructive = destructive
            self.action = action
        }
    }

    /// 제목·설명·단추(둘까지는 가로 나란히 · cancel 은 왼쪽, 셋부터는 세로)
    static func show(_ title: String, message: String? = nil, buttons: [Button], from vc: UIViewController? = nil) {
        open(.init(title: title, message: message, buttons: buttons), from: vc)
    }

    /// 단추 하나짜리 알림
    static func alert(_ title: String, message: String? = nil, button: String = "확인", from vc: UIViewController? = nil, then: (() -> Void)? = nil) {
        show(title, message: message, buttons: [Button(button, role: .primary, action: then)], from: vc)
    }

    /// 취소 / 확인(destructive 면 지우기 같은 위험 동작)
    static func confirm(_ title: String, message: String? = nil, confirm: String = "확인", cancel: String = "취소", destructive: Bool = false,
                        from vc: UIViewController? = nil, onCancel: (() -> Void)? = nil, onConfirm: @escaping () -> Void) {
        show(title, message: message, buttons: [
            Button(cancel, role: .cancel, action: onCancel),
            Button(confirm, role: destructive ? .destructive : .primary, action: onConfirm),
        ], from: vc)
    }

    /// 글칸 입력(여러 칸) — 확인을 누르면 칸 순서대로 값을 돌려준다
    static func prompt(_ title: String, message: String? = nil, fields: [Field], confirm: String = "확인", cancel: String = "취소",
                       from vc: UIViewController? = nil, onCancel: (() -> Void)? = nil, onSubmit: @escaping ([String]) -> Void) {
        var spec = OLCardController.Spec(title: title, message: message, buttons: [
            Button(cancel, role: .cancel, action: onCancel),
            Button(confirm, role: .primary),
        ])
        spec.fields = fields
        spec.onSubmit = onSubmit
        open(spec, from: vc)
    }

    /// 고르기 목록 — 카드 안 줄 목록(아이콘 + 글) + 아래 취소
    static func menu(_ title: String?, message: String? = nil, items: [MenuItem], cancel: String = "취소", from vc: UIViewController? = nil) {
        var spec = OLCardController.Spec(title: title, message: message, buttons: [Button(cancel, role: .cancel)])
        spec.items = items
        open(spec, from: vc)
    }

    private static func open(_ spec: OLCardController.Spec, from vc: UIViewController?) {
        if #available(iOS 26.0, *) { present(system(spec), from: vc) } else { present(OLCardController(spec: spec), from: vc) }
    }

    private static func system(_ spec: OLCardController.Spec) -> UIAlertController {
        let sheet = UIAlertController(title: spec.title, message: spec.message, preferredStyle: spec.items.isEmpty ? .alert : .actionSheet)
        for f in spec.fields {
            sheet.addTextField { t in
                t.placeholder = f.placeholder
                t.text = f.text
                t.isSecureTextEntry = f.secure
                t.keyboardType = f.keyboard
                t.textContentType = f.contentType
                t.clearButtonMode = .whileEditing
            }
        }
        for item in spec.items {
            sheet.addAction(UIAlertAction(title: item.title, style: item.destructive ? .destructive : .default) { _ in item.action() })
        }
        for b in spec.buttons {
            let action = UIAlertAction(title: b.title, style: b.role == .cancel ? .cancel : b.role == .destructive ? .destructive : .default) { [weak sheet] _ in
                if b.role != .cancel, let submit = spec.onSubmit { submit(sheet?.textFields?.map { $0.text ?? "" } ?? []) } else { b.action?() }
            }
            sheet.addAction(action)
            if b.role == .primary { sheet.preferredAction = action }
        }
        return sheet
    }

    static func present(_ controller: UIViewController, from vc: UIViewController?) {
        var host = vc ?? topViewController()
        // 이미 무언가를 띄운 화면이면 그 맨 위에서 띄운다(카드 위 카드 포함)
        while let next = host?.presentedViewController, !next.isBeingDismissed { host = next }
        guard let host else { return }
        if let pop = controller.popoverPresentationController {
            // 누른 단추·줄에서 펼친다(모르면 화면 아래 가운데)
            pop.sourceView = host.view
            pop.sourceRect = OLTouchSpy.source(in: host.view) ?? CGRect(x: host.view.bounds.midX, y: host.view.bounds.maxY - 40, width: 1, height: 1)
        }
        // 팝업 밝기 = 띄운 화면 밝기(창은 고객 화면 때문에 다크 고정 — 라이트 어드민·로그인 위에서 검은 팝업이 뜨던 것)
        if controller.overrideUserInterfaceStyle == .unspecified {
            controller.overrideUserInterfaceStyle = host.traitCollection.userInterfaceStyle == .light ? .light : .dark
        }
        host.duoFit(controller)   // 듀오 두 칸이면 그 칸 안에서만
        host.present(controller, animated: !(controller is OLCardController))
    }

    static func topViewController() -> UIViewController? {
        var top = keyWindow()?.rootViewController
        if let duo = top as? DuoRootViewController { top = duo.popupHost }   // 듀오 두 칸이면 마지막에 손댄 칸
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }

    static func keyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        return scene?.windows.first { $0.isKeyWindow } ?? scene?.windows.first
    }
}

/// 마지막에 손댄 자리만 적어 둔다(누르기를 가로채지 않는다) — 시스템 메뉴가 누른 곳에서 펼쳐지게
final class OLTouchSpy: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private static weak var target: UIView?

    static func attach(to window: UIWindow?) {
        guard let window, !(window.gestureRecognizers ?? []).contains(where: { $0 is OLTouchSpy }) else { return }
        let spy = OLTouchSpy()
        spy.cancelsTouchesInView = false
        spy.delaysTouchesEnded = false
        spy.delegate = spy
        window.addGestureRecognizer(spy)
    }

    static func source(in view: UIView) -> CGRect? {
        guard let target, target.window != nil, target.window === view.window else { return nil }
        let rect = target.convert(target.bounds, to: view).intersection(view.bounds)
        return rect.isEmpty ? nil : rect
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        var v = touches.first?.view
        while let now = v, !(now is UIControl), !(now is UITableViewCell), !(now is UICollectionViewCell) { v = now.superview }
        Self.target = v ?? touches.first?.view
        state = .failed
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

// MARK: - 강조색(어드민 테마가 바꿔 끼운다 — 없으면 원라인 파랑)

enum OLAccent {
    /// 주 단추 그라데이션 3점 + 빛(밝은 점). nil = 원라인 파랑
    static var gradient: (colors: [UInt32], glow: UInt32)?
    /// 약한 단추 글자색(라이트) — nil = #4880EC
    static var tint: UInt32?
}

// MARK: - 카드 색·치수(원라인 SheetStyle 의 카드 값)

private enum OLCard {
    static let background = UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: 0x232428) : .white }
    static let field = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.08) : UIColor(rgb: 0xF2F4F6) }
    static let softBackground = UIColor { trait in
        let tint = OLAccent.tint ?? 0x4880EC
        return trait.userInterfaceStyle == .dark ? UIColor(rgb: tint, alpha: 0.2) : (OLAccent.tint == nil ? UIColor(rgb: 0xECF2FE) : UIColor(rgb: tint, alpha: 0.1))
    }
    static let softText = UIColor { trait in
        guard let tint = OLAccent.tint else { return trait.userInterfaceStyle == .dark ? UIColor(rgb: 0x8DB4F7) : UIColor(rgb: 0x4880EC) }
        return trait.userInterfaceStyle == .dark ? UIColor(rgb: tint).mixed(with: .white, 0.35) : UIColor(rgb: tint)
    }
    static let red = UIColor(rgb: 0xFF4D4D)
    static let radius: CGFloat = 26
    static let buttonHeight: CGFloat = 52
    static let buttonRadius: CGFloat = 16
    static let fieldRadius: CGFloat = 14

    static func font(_ size: CGFloat, _ weight: UIFont.Weight, max: CGFloat) -> UIFont {
        UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: size, weight: weight), maximumPointSize: max)
    }
}

// MARK: - 카드 팝업

final class OLCardController: UIViewController, UITextFieldDelegate, UIGestureRecognizerDelegate {
    struct Spec {
        var title: String?
        var message: String?
        var buttons: [OLPopup.Button]
        var fields: [OLPopup.Field] = []
        var items: [OLPopup.MenuItem] = []
        /// 입력창 — 취소가 아닌 단추를 누르면 칸 값들을 넘긴다
        var onSubmit: (([String]) -> Void)?

        init(title: String?, message: String?, buttons: [OLPopup.Button]) {
            self.title = title
            self.message = message
            self.buttons = buttons
        }
    }

    private let spec: Spec
    private let dim = UIView()
    private let scroll = UIScrollView()
    private let panel = UIVisualEffectView(effect: nil)
    private let cards = UIStackView()
    private var textFields: [UITextField] = []
    private var shown = false
    private var finished = false
    private var keyboardVisible = false

    init(spec: Spec) {
        self.spec = spec
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    deinit { NotificationCenter.default.removeObserver(self) }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.accessibilityViewIsModal = true

        dim.backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0, alpha: 0.45) : UIColor(white: 0, alpha: 0.28) }
        dim.alpha = 0
        dim.frame = view.bounds
        dim.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(dim)

        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.backgroundColor = .clear
        scroll.alwaysBounceVertical = false
        scroll.showsVerticalScrollIndicator = false
        scroll.keyboardDismissMode = .interactive
        scroll.contentInsetAdjustmentBehavior = .never
        view.addSubview(scroll)

        let content = UIView()
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)

        panel.translatesAutoresizingMaskIntoConstraints = false
        if #available(iOS 26.0, *) {
            panel.cornerConfiguration = .corners(radius: .fixed(Double(OLCard.radius + 8)))
        } else {
            panel.layer.cornerRadius = OLCard.radius + 8
            panel.layer.cornerCurve = .continuous
            panel.clipsToBounds = true
        }
        content.addSubview(panel)
        cards.axis = .vertical
        cards.spacing = 8
        cards.translatesAutoresizingMaskIntoConstraints = false
        panel.contentView.addSubview(cards)

        let fillHeight = content.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor)
        fillHeight.priority = .defaultLow
        let fullWidth = panel.widthAnchor.constraint(equalTo: content.widthAnchor, constant: -24)
        fullWidth.priority = .defaultHigh
        let centered = panel.centerYAnchor.constraint(equalTo: content.centerYAnchor)
        centered.priority = .defaultHigh
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            // 좌우 = 안전 여백 안(아이폰 듀오: 화면 오른쪽 끝 세로 탭 막대·상태줄 띠에 카드가 가리지 않게)
            scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            content.heightAnchor.constraint(greaterThanOrEqualTo: scroll.frameLayoutGuide.heightAnchor),
            fillHeight,
            panel.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            panel.widthAnchor.constraint(lessThanOrEqualToConstant: 416),
            panel.widthAnchor.constraint(lessThanOrEqualTo: content.widthAnchor, constant: -24),
            fullWidth,
            panel.topAnchor.constraint(greaterThanOrEqualTo: content.topAnchor, constant: 12),
            panel.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -12),
            centered,
            cards.topAnchor.constraint(equalTo: panel.contentView.topAnchor, constant: 8),
            cards.bottomAnchor.constraint(equalTo: panel.contentView.bottomAnchor, constant: -8),
            cards.leadingAnchor.constraint(equalTo: panel.contentView.leadingAnchor, constant: 8),
            cards.trailingAnchor.constraint(equalTo: panel.contentView.trailingAnchor, constant: -8),
        ])

        buildCards()

        let tap = UITapGestureRecognizer(target: self, action: #selector(backgroundTapped(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        view.addGestureRecognizer(tap)

        NotificationCenter.default.addObserver(self, selector: #selector(keyboardShown), name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardHidden), name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    // MARK: 내용

    private func makeCard() -> UIStackView {
        let card = UIStackView()
        card.axis = .vertical
        card.spacing = 12
        card.isLayoutMarginsRelativeArrangement = true
        card.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 22, leading: 20, bottom: 20, trailing: 20)
        card.backgroundColor = OLCard.background
        card.layer.cornerRadius = OLCard.radius
        card.layer.cornerCurve = .continuous
        card.clipsToBounds = true
        return card
    }

    private func buildCards() {
        let card = makeCard()
        cards.addArrangedSubview(card)

        let header = UIStackView()
        header.axis = .vertical
        header.spacing = 4
        if let title = spec.title, !title.isEmpty {
            let label = UILabel()
            label.text = title
            label.font = OLCard.font(17, .bold, max: 22)
            label.textColor = .label
            label.numberOfLines = 0
            label.accessibilityTraits = .header
            header.addArrangedSubview(label)
        }
        if let message = spec.message, !message.isEmpty {
            let label = UILabel()
            label.text = message
            label.font = OLCard.font(17, .regular, max: 22)
            label.textColor = .secondaryLabel
            label.numberOfLines = 0
            header.addArrangedSubview(label)
        }
        if !header.arrangedSubviews.isEmpty {
            card.addArrangedSubview(header)
            card.setCustomSpacing(16, after: header)
        }

        // 입력칸
        for (i, f) in spec.fields.enumerated() {
            let field = OLCardField()
            field.placeholder = f.placeholder
            field.text = f.text
            field.isSecureTextEntry = f.secure
            field.keyboardType = f.keyboard
            field.textContentType = f.contentType
            field.returnKeyType = i == spec.fields.count - 1 ? .done : .next
            field.delegate = self
            card.addArrangedSubview(field)
            textFields.append(field)
        }
        if let last = textFields.last { card.setCustomSpacing(16, after: last) }

        // 고르기 목록
        if !spec.items.isEmpty {
            let list = UIStackView()
            list.axis = .vertical
            list.spacing = 2
            for (i, item) in spec.items.enumerated() {
                let row = OLMenuRow(item: item)
                row.tag = i
                row.addTarget(self, action: #selector(rowTapped(_:)), for: .touchUpInside)
                list.addArrangedSubview(row)
            }
            card.addArrangedSubview(list)
            card.setCustomSpacing(12, after: list)
        }

        // 단추 — 취소는 왼쪽, 둘까지는 가로 · 셋부터 세로
        let ordered = spec.buttons.filter { $0.role == .cancel } + spec.buttons.filter { $0.role != .cancel }
        let row = UIStackView()
        row.axis = ordered.count > 2 ? .vertical : .horizontal
        row.spacing = 8
        row.distribution = .fillEqually
        for button in ordered {
            let view = OLCardButton(button)
            view.addTarget(self, action: #selector(buttonTapped(_:)), for: .touchUpInside)
            row.addArrangedSubview(view)
        }
        if !ordered.isEmpty { card.addArrangedSubview(row) }
    }

    // MARK: 나타남 · 닫힘

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard !shown else { return }
        shown = true
        cards.alpha = 0
        panel.transform = CGAffineTransform(translationX: 0, y: 28).scaledBy(x: 0.96, y: 0.96)
        UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            self.dim.alpha = 1
            self.panel.effect = Self.backdropEffect()
            self.cards.alpha = 1
        }
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.84, initialSpringVelocity: 0, options: [.allowUserInteraction]) {
            self.panel.transform = .identity
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        textFields.first?.becomeFirstResponder()
    }

    private static func backdropEffect() -> UIVisualEffect {
        if #available(iOS 26.0, *) {
            let glass = UIGlassEffect(style: .regular)
            glass.tintColor = UIColor.white.withAlphaComponent(0.1)
            return glass
        }
        return UIBlurEffect(style: .systemThinMaterial)
    }

    /// 걷고 나서 동작을 부른다(다음 팝업이 바로 뜰 수 있게)
    private func finish(_ then: (() -> Void)?) {
        guard !finished else { return }
        finished = true
        view.endEditing(true)
        view.isUserInteractionEnabled = false
        let close = { [weak self] in
            guard let self else { then?(); return }
            if self.presentingViewController != nil {
                self.dismiss(animated: false) { then?() }
            } else {
                then?()
            }
        }
        guard view.window != nil, !UIAccessibility.isReduceMotionEnabled else { close(); return }
        UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseIn, .beginFromCurrentState]) {
            self.dim.alpha = 0
            self.panel.effect = nil
            self.cards.alpha = 0
            self.panel.transform = CGAffineTransform(translationX: 0, y: 16).scaledBy(x: 0.97, y: 0.97)
        } completion: { _ in close() }
    }

    private func values() -> [String] { textFields.map { $0.text ?? "" } }

    @objc private func buttonTapped(_ sender: OLCardButton) {
        let button = sender.model
        if button.role != .cancel, let submit = spec.onSubmit {
            let v = values()
            finish { submit(v) }
        } else {
            finish(button.action)
        }
    }

    @objc private func rowTapped(_ sender: UIControl) {
        let item = spec.items[sender.tag]
        UISelectionFeedbackGenerator().selectionChanged()
        finish(item.action)
    }

    /// 바깥 누름 = 취소 단추(없고 단추가 하나뿐이면 그 단추 — 알림 '확인')
    @objc private func backgroundTapped(_ g: UITapGestureRecognizer) {
        guard !finished else { return }
        if panel.bounds.contains(g.location(in: panel)) || keyboardVisible {
            view.endEditing(true)
            return
        }
        if let cancel = spec.buttons.first(where: { $0.role == .cancel }) {
            finish(cancel.action)
        } else if spec.buttons.count == 1, spec.onSubmit == nil {
            finish(spec.buttons[0].action)
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        !(touch.view is UIControl)
    }

    @objc private func keyboardShown() { keyboardVisible = true }
    @objc private func keyboardHidden() { keyboardVisible = false }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if let i = textFields.firstIndex(of: textField), i < textFields.count - 1 {
            textFields[i + 1].becomeFirstResponder()
        } else if let submit = spec.onSubmit {
            let v = values()
            finish { submit(v) }
        }
        return false
    }

    override func accessibilityPerformEscape() -> Bool {
        if let cancel = spec.buttons.first(where: { $0.role == .cancel }) { finish(cancel.action); return true }
        return false
    }
}

// MARK: - 카드 단추 · 입력칸 · 목록 줄

private final class OLCardButton: UIControl {
    let model: OLPopup.Button
    private let label = UILabel()

    init(_ model: OLPopup.Button) {
        self.model = model
        super.init(frame: .zero)
        layer.cornerRadius = OLCard.buttonRadius
        layer.cornerCurve = .continuous
        clipsToBounds = true
        switch model.role {
        case .primary:
            let g = OLCtaGradientView()
            g.frame = bounds
            g.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(g)
            label.textColor = .white
        case .destructive:
            backgroundColor = OLCard.red
            label.textColor = .white
        case .normal, .cancel:
            backgroundColor = OLCard.softBackground
            label.textColor = OLCard.softText
        }
        label.text = model.title
        label.font = OLCard.font(17, .bold, max: 22)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.75
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: OLCard.buttonHeight),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        isAccessibilityElement = true
        accessibilityLabel = model.title
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: isHighlighted ? 0.08 : 0.2, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                self.alpha = self.isHighlighted ? 0.75 : 1
                self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.97, y: 0.97) : .identity
            }
        }
    }
}

/// 원라인 카드 주 단추 그라데이션(SheetCtaGradientView) — 100° 파랑 + 왼쪽 아래 빛
private final class OLCtaGradientView: UIView {
    private let linear = CAGradientLayer()
    private let glow = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        func c(_ rgb: UInt32, _ a: CGFloat = 1) -> CGColor { UIColor(rgb: rgb, alpha: a).cgColor }
        let g = OLAccent.gradient
        backgroundColor = UIColor(rgb: g?.colors.last ?? 0x4880EC)
        linear.colors = (g?.colors ?? [0x5C92F2, 0x4B83EE, 0x4880EC]).map { c($0) }
        linear.locations = [0, 0.34, 1]
        linear.startPoint = CGPoint(x: 0, y: 0.41)
        linear.endPoint = CGPoint(x: 1, y: 0.59)
        glow.type = .radial
        let glowRGB = g?.glow ?? 0x7AAAFA
        glow.colors = [c(g?.glow ?? 0x80B0FB, 0.95), c(glowRGB, 0.6), c(glowRGB, 0)]
        glow.locations = [0, 0.45, 1]
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        layer.addSublayer(linear)
        layer.addSublayer(glow)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        linear.frame = bounds
        let rx = bounds.width * 0.42, ry = bounds.height * 1.7
        glow.frame = CGRect(x: bounds.width * 0.06 - rx, y: bounds.height - ry, width: rx * 2, height: ry * 2)
        CATransaction.commit()
    }
}

/// 채움 바탕 입력칸(#F2F4F6 · r14 · 높이 50)
private final class OLCardField: UITextField {
    private let inset = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 10)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = OLCard.field
        layer.cornerRadius = OLCard.fieldRadius
        layer.cornerCurve = .continuous
        font = OLCard.font(17, .regular, max: 22)
        textColor = .label
        tintColor = UIColor(rgb: 0x3182F6)
        clearButtonMode = .whileEditing
        autocorrectionType = .no
        heightAnchor.constraint(equalToConstant: 50).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func textRect(forBounds bounds: CGRect) -> CGRect { bounds.inset(by: inset) }
    override func editingRect(forBounds bounds: CGRect) -> CGRect { bounds.inset(by: inset) }
    override func placeholderRect(forBounds bounds: CGRect) -> CGRect { bounds.inset(by: inset) }
}

/// 고르기 목록 한 줄 — 아이콘 22 + 글 17, 누르면 옅은 회색 칸(r14)
private final class OLMenuRow: UIControl {
    private let icon = UIImageView()
    private let label = UILabel()

    init(item: OLPopup.MenuItem) {
        super.init(frame: .zero)
        layer.cornerRadius = OLCard.fieldRadius
        layer.cornerCurve = .continuous
        label.text = item.title
        label.font = OLCard.font(17, .medium, max: 22)
        label.textColor = item.destructive ? OLCard.red : .label
        label.numberOfLines = 2
        icon.tintColor = item.destructive ? OLCard.red : .secondaryLabel
        icon.contentMode = .scaleAspectFit
        if let symbol = item.symbol {
            icon.image = UIImage(named: symbol)?.withRenderingMode(.alwaysTemplate)
                ?? UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .medium))
        }
        icon.isHidden = icon.image == nil
        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.spacing = 12
        stack.alignment = .center
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: 52),
            icon.widthAnchor.constraint(equalToConstant: 22),
            icon.heightAnchor.constraint(equalToConstant: 22),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -12),
            stack.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 10),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -10),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        isAccessibilityElement = true
        accessibilityLabel = item.title
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: isHighlighted ? 0.05 : 0.2) {
                self.backgroundColor = self.isHighlighted ? OLCard.field : .clear
            }
        }
    }
}

// MARK: - 유리 알약 토스트

enum OLToast {
    enum Kind { case success, error, info, warning, plain }

    private static var current: OLToastPill?
    private static var hideWork: DispatchWorkItem?

    /// 유리 알약 토스트(안전영역 바로 아래) — 한 번에 하나, 새 것이 앞 것을 밀어낸다
    static func show(_ text: String, kind: Kind = .plain, description: String? = nil) {
        let work = {
            guard let host = OLPopup.keyWindow() else { return }
            if let old = current { hide(old, quick: true) }
            let pill = OLToastPill(text: text, description: description, kind: kind)
            pill.onDismiss = { [weak pill] quick in if let pill { hide(pill, quick: quick) } }
            pill.onHold = { hideWork?.cancel() }
            pill.onRelease = { [weak pill] in if let pill { schedule(pill, after: 2) } }
            // 밝은 화면이면 밝은 유리·검정 글, 어두운 화면이면 어두운 유리·흰 글
            pill.overrideUserInterfaceStyle = host.traitCollection.userInterfaceStyle == .dark ? .dark : .light
            pill.place(in: host)
            host.addSubview(pill)
            current = pill
            pill.enter()
            UIAccessibility.post(notification: .announcement, argument: pill.accessibilityLabel)
            schedule(pill, after: kind == .error ? 3 : 2)
        }
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }

    private static func schedule(_ pill: OLToastPill, after seconds: TimeInterval) {
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak pill] in if let pill { hide(pill, quick: false) } }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private static func hide(_ pill: OLToastPill, quick: Bool) {
        if current === pill { current = nil; hideWork?.cancel(); hideWork = nil }
        pill.leave(quick: quick)
    }
}

/// 알약 한 장 — iOS 26 UIGlassEffect(누름 반응 없음) · 그 전 = 얇은 흐림 + 머리카락 테두리 + 그림자
private final class OLToastPill: UIView {
    var onDismiss: ((Bool) -> Void)?
    var onHold: (() -> Void)?
    var onRelease: (() -> Void)?

    private let effectView = UIVisualEffectView(effect: nil)
    private let icon = UIImageView()
    private let title = UILabel()
    private let detail = UILabel()
    private var top: CGFloat = 0

    private static let padX: CGFloat = 16
    private static let padY: CGFloat = 12
    private static let iconSize: CGFloat = 20
    private static let gap: CGFloat = 10

    init(text: String, description: String?, kind: OLToast.Kind) {
        super.init(frame: .zero)
        backgroundColor = .clear
        addSubview(effectView)
        if #unavailable(iOS 26.0) {
            effectView.clipsToBounds = true
            effectView.layer.cornerCurve = .continuous
            effectView.layer.borderWidth = 1 / UIScreen.main.scale
            layer.shadowColor = UIColor.black.cgColor
            layer.shadowOpacity = 0
            layer.shadowRadius = 14
            layer.shadowOffset = CGSize(width: 0, height: 4)
        }
        let content = effectView.contentView
        content.alpha = 0
        icon.contentMode = .scaleAspectFit
        if let (name, color) = Self.symbol(kind) {
            icon.image = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: Self.iconSize, weight: .semibold))
            icon.tintColor = color
        }
        icon.isHidden = icon.image == nil
        title.text = text
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        title.textColor = .label
        title.numberOfLines = 3
        detail.text = description
        detail.font = .systemFont(ofSize: 13)
        detail.textColor = .secondaryLabel
        detail.numberOfLines = 2
        detail.isHidden = (description ?? "").isEmpty
        [icon, title, detail].forEach { content.addSubview($0) }

        isAccessibilityElement = true
        accessibilityLabel = detail.isHidden ? text : "\(text), \(description ?? "")"
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(panned(_:))))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private static func symbol(_ kind: OLToast.Kind) -> (String, UIColor)? {
        switch kind {
        case .success: return ("checkmark.circle.fill", .systemGreen)
        case .error: return ("exclamationmark.circle.fill", .systemRed)
        case .info: return ("info.circle.fill", .systemBlue)
        case .warning: return ("exclamationmark.triangle.fill", .systemOrange)
        case .plain: return nil
        }
    }

    /// 크기·자리 — 안전영역 아래 8 · 가운데 · 화면 좌우 16 안 · 두 줄 넘으면 둥근 사각 r24
    func place(in host: UIView) {
        let maxWidth = max(160, host.bounds.width - 32)
        let iconW: CGFloat = icon.isHidden ? 0 : Self.iconSize + Self.gap
        let textMax = maxWidth - Self.padX * 2 - iconW
        let titleSize = title.sizeThatFits(CGSize(width: textMax, height: .greatestFiniteMagnitude))
        let detailSize = detail.isHidden ? .zero : detail.sizeThatFits(CGSize(width: textMax, height: .greatestFiniteMagnitude))
        let textW = min(textMax, ceil(max(titleSize.width, detailSize.width)))
        let textH = ceil(titleSize.height) + (detail.isHidden ? 0 : 2 + ceil(detailSize.height))
        let height = max(48, max(textH, icon.isHidden ? 0 : Self.iconSize) + Self.padY * 2)
        let width = min(maxWidth, Self.padX * 2 + iconW + textW)
        let capsule = textH <= 24
        let radius = capsule ? height / 2 : 24
        top = host.safeAreaInsets.top + 8
        frame = CGRect(x: (host.bounds.width - width) / 2, y: top, width: width, height: height)
        autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin]
        effectView.frame = bounds
        if #available(iOS 26.0, *) {
            effectView.cornerConfiguration = capsule ? .capsule() : .corners(radius: .fixed(24))
        } else {
            effectView.layer.cornerRadius = radius
            layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath
        }
        var x = Self.padX
        if !icon.isHidden {
            icon.frame = CGRect(x: x, y: (height - Self.iconSize) / 2, width: Self.iconSize, height: Self.iconSize)
            x += Self.iconSize + Self.gap
        }
        let textTop = (height - textH) / 2
        title.frame = CGRect(x: x, y: textTop, width: textW, height: ceil(titleSize.height))
        detail.frame = CGRect(x: x, y: textTop + ceil(titleSize.height) + 2, width: textW, height: ceil(detailSize.height))
    }

    private func applyBorder() {
        if #unavailable(iOS 26.0) {
            effectView.layer.borderColor = (traitCollection.userInterfaceStyle == .dark ? UIColor.white.withAlphaComponent(0.12) : UIColor.black.withAlphaComponent(0.08)).cgColor
        }
    }

    private func glass() -> UIVisualEffect {
        if #available(iOS 26.0, *) {
            let g = UIGlassEffect(style: .regular)
            g.isInteractive = false
            return g
        }
        return UIBlurEffect(style: .systemThinMaterial)
    }

    /// 들어오기 = 제자리 위 14pt 에서 유리가 맺히며 살짝 떨어져 튕김
    func enter() {
        applyBorder()
        let reduce = UIAccessibility.isReduceMotionEnabled
        transform = reduce ? .identity : CGAffineTransform(translationX: 0, y: -14).scaledBy(x: 0.9, y: 0.9)
        UIView.animate(withDuration: reduce ? 0 : 0.36, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0, options: [.allowUserInteraction]) {
            self.effectView.effect = self.glass()
            self.effectView.contentView.alpha = 1
            if #unavailable(iOS 26.0) { self.layer.shadowOpacity = 0.12 }
        }
        UIView.animate(withDuration: reduce ? 0 : 0.5, delay: 0, usingSpringWithDamping: 0.72, initialSpringVelocity: 0,
                       options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.transform = .identity
        }
    }

    /// 나가기 = 위로 쏙(0.22초 · 밀려날 때 0.16초)
    func leave(quick: Bool) {
        isUserInteractionEnabled = false
        guard !UIAccessibility.isReduceMotionEnabled else { removeFromSuperview(); return }
        UIView.animate(withDuration: quick ? 0.16 : 0.22, delay: 0, options: [.curveEaseIn, .beginFromCurrentState]) {
            self.effectView.effect = nil
            self.effectView.contentView.alpha = 0
            self.transform = CGAffineTransform(translationX: 0, y: -(self.top + self.bounds.height) * 0.7).scaledBy(x: 0.94, y: 0.94)
            self.alpha = 0
        } completion: { _ in self.removeFromSuperview() }
    }

    @objc private func tapped() { onDismiss?(false) }

    /// 위로 밀면 따라 올라가다 닫힘 · 아래로는 살짝만(고무줄)
    @objc private func panned(_ g: UIPanGestureRecognizer) {
        let dy = g.translation(in: superview).y
        switch g.state {
        case .began:
            onHold?()
        case .changed:
            transform = CGAffineTransform(translationX: 0, y: dy < 0 ? dy : dy * 0.2)
        case .ended, .cancelled, .failed:
            if dy < -12 || g.velocity(in: superview).y < -300 {
                onDismiss?(true)
            } else {
                UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                    self.transform = .identity
                }
                onRelease?()
            }
        default: break
        }
    }
}
