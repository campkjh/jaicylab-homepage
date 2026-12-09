import UIKit
import WebKit

/// 팀 어드민 로그인(네이티브). 원라인 로그인 화면 어법:
/// 검은 바탕 · 왼쪽 위 워드마크 · 밑줄 입력칸(초점이 오면 파란 줄이 그어지고 위에 파란 라벨) ·
/// 숨 쉬는 파란 그라데이션 단추 · 차례로 떠오르는 등장 · 로그인 뒤 "환영합니다 ○○님".
/// 성공하면 서버가 준 jl_admin 쿠키를 웹뷰 저장소에 넣고 어드민 탭바로 바꾼다.
final class AdminLoginViewController: UIViewController, UITextFieldDelegate, UIGestureRecognizerDelegate {
    static let blue = UIColor(red: 0x29 / 255, green: 0x79 / 255, blue: 0xFF / 255, alpha: 1)
    static let deepBlue = UIColor(red: 0x15 / 255, green: 0x65 / 255, blue: 0xC0 / 255, alpha: 1)
    static let red = UIColor(red: 0xF8 / 255, green: 0x71 / 255, blue: 0x71 / 255, alpha: 1)

    private let brand = UIStackView()
    private let form = UIStackView()
    private let footer = UILabel()
    private let field = UnderlineField(label: "비밀번호", placeholder: "팀 계정 비밀번호")
    private let errorRow = UIStackView()
    private let errorLabel = UILabel()
    private let button = BreathingButton(title: "로그인")
    private var entrance: [(UIView, CGFloat, TimeInterval)] = []
    private var didAnimateIn = false
    private var loading = false {
        didSet { button.setLoading(loading, title: loading ? "로그인 중..." : "로그인") }
    }

    init() {
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        // 워드마크: JAICY 로고 + Team_Admin
        let logo = UIImageView(image: UIImage(named: "LaunchLogo")?.withRenderingMode(.alwaysTemplate))
        logo.tintColor = .white
        logo.contentMode = .scaleAspectFit
        logo.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([logo.heightAnchor.constraint(equalToConstant: 22), logo.widthAnchor.constraint(equalToConstant: 86)])
        let tag = UILabel()
        tag.text = "Team_Admin"
        tag.font = .systemFont(ofSize: 14)
        tag.textColor = UIColor(white: 1, alpha: 0.4)
        brand.addArrangedSubview(logo)
        brand.addArrangedSubview(tag)
        brand.axis = .horizontal
        brand.spacing = 8
        brand.alignment = .center
        brand.isAccessibilityElement = true
        brand.accessibilityLabel = "제이씨랩 팀 어드민"

        // 제목
        let title = UILabel()
        title.text = "관리자 로그인"
        title.font = .systemFont(ofSize: 28, weight: .bold)
        title.textColor = .white
        let subtitle = UILabel()
        subtitle.text = "프로젝트와 클라이언트 정보를 관리해요"
        subtitle.font = .systemFont(ofSize: 15)
        subtitle.textColor = UIColor(white: 1, alpha: 0.4)
        let heading = UIStackView(arrangedSubviews: [title, subtitle])
        heading.axis = .vertical
        heading.spacing = 4

        // 안내 띠
        let info = UIImageView(image: UIImage(systemName: "info.circle", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .medium)))
        info.tintColor = Self.blue
        info.setContentHuggingPriority(.required, for: .horizontal)
        let infoText = UILabel()
        infoText.text = "제이씨랩 팀원만 로그인할 수 있어요. 비밀번호는 대표에게 받아 주세요."
        infoText.font = .systemFont(ofSize: 13)
        infoText.textColor = UIColor(white: 1, alpha: 0.4)
        infoText.numberOfLines = 0
        let notice = UIStackView(arrangedSubviews: [info, infoText])
        notice.alignment = .top
        notice.spacing = 8
        notice.isLayoutMarginsRelativeArrangement = true
        notice.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12)
        notice.backgroundColor = UIColor(white: 1, alpha: 0.05)
        notice.layer.cornerRadius = 4

        // 입력칸
        field.textField.delegate = self
        field.textField.returnKeyType = .go
        field.textField.addTarget(self, action: #selector(textChanged), for: .editingChanged)

        // 오류 줄: 빨간 점 + 글
        let dot = UIView()
        dot.backgroundColor = Self.red
        dot.layer.cornerRadius = 3
        dot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([dot.widthAnchor.constraint(equalToConstant: 6), dot.heightAnchor.constraint(equalToConstant: 6)])
        errorLabel.font = .systemFont(ofSize: 14)
        errorLabel.textColor = Self.red
        errorLabel.numberOfLines = 0
        errorRow.addArrangedSubview(dot)
        errorRow.addArrangedSubview(errorLabel)
        errorRow.alignment = .center
        errorRow.spacing = 8
        errorRow.isLayoutMarginsRelativeArrangement = true
        errorRow.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16)
        errorRow.isHidden = true

        button.addTarget(self, action: #selector(submit), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 52).isActive = true

        form.axis = .vertical
        form.spacing = 0
        [heading, notice, field, errorRow, button].forEach { form.addArrangedSubview($0) }
        form.setCustomSpacing(32, after: heading)
        form.setCustomSpacing(16, after: notice)
        form.setCustomSpacing(12, after: field)
        form.setCustomSpacing(24, after: errorRow)

        footer.text = "인가된 관리자만 접근할 수 있어요.\nCopyright© JAICYLAB. All right reserved."
        footer.numberOfLines = 0
        footer.font = .systemFont(ofSize: 13)
        footer.textColor = UIColor(white: 1, alpha: 0.25)
        footer.setLineSpacing(4)

        [brand, form, footer].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }

        let safe = view.safeAreaLayoutGuide
        let space = UILayoutGuide()
        view.addLayoutGuide(space)
        let centered = form.centerYAnchor.constraint(equalTo: space.centerYAnchor)
        centered.priority = .defaultLow
        let width = form.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -48)
        width.priority = .defaultHigh
        NSLayoutConstraint.activate([
            brand.topAnchor.constraint(equalTo: safe.topAnchor, constant: 8),
            brand.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 24),

            footer.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 24),
            footer.trailingAnchor.constraint(lessThanOrEqualTo: safe.trailingAnchor, constant: -24),
            footer.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -12),

            space.topAnchor.constraint(equalTo: brand.bottomAnchor),
            space.bottomAnchor.constraint(equalTo: footer.topAnchor),

            form.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            form.widthAnchor.constraint(lessThanOrEqualToConstant: 400),
            width,
            centered,
            form.topAnchor.constraint(greaterThanOrEqualTo: brand.bottomAnchor, constant: 16),
            // 자판이 올라오면 단추가 자판 위에 보이도록 밀어 올린다
            form.bottomAnchor.constraint(lessThanOrEqualTo: view.keyboardLayoutGuide.topAnchor, constant: -20),
        ])

        // 빈 곳을 누르면 자판을 닫는다(입력칸·단추 위 터치는 건드리지 않는다)
        let tap = UITapGestureRecognizer(target: self, action: #selector(endEditing))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        view.addGestureRecognizer(tap)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboard(_:)), name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboard(_:)), name: UIResponder.keyboardWillHideNotification, object: nil)

        // 등장: 워드마크는 위에서, 나머지는 아래에서 차례로
        entrance = [(brand, -16, 0), (heading, 16, 0.1), (notice, 16, 0.15), (field, 16, 0.2), (button, 16, 0.3), (footer, 16, 0.5)]
        for (item, dy, _) in entrance {
            item.alpha = 0
            item.transform = CGAffineTransform(translationX: 0, y: dy)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.navigationBar.overrideUserInterfaceStyle = .dark
        button.startBreathing()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didAnimateIn else { return }
        didAnimateIn = true
        for (item, _, delay) in entrance {
            UIView.animate(withDuration: 0.7, delay: delay, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: [.allowUserInteraction]) {
                item.alpha = 1
                item.transform = .identity
            }
        }
    }

    // MARK: 동작

    @objc private func endEditing() { view.endEditing(true) }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let hit = touch.view else { return true }
        return !(hit.isDescendant(of: field) || hit.isDescendant(of: button))
    }

    @objc private func textChanged() {
        if !errorRow.isHidden { setError(nil) }
    }

    @objc private func keyboard(_ note: Notification) {
        let showing = note.name == UIResponder.keyboardWillShowNotification
        UIView.animate(withDuration: 0.25) { self.footer.alpha = showing ? 0 : 1 }
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        submit()
        return false
    }

    private func setError(_ message: String?) {
        errorLabel.text = message
        UIView.animate(withDuration: 0.2) {
            self.errorRow.isHidden = message == nil
            self.errorRow.alpha = message == nil ? 0 : 1
            self.form.layoutIfNeeded()
        }
        field.isError = message != nil
    }

    @objc private func submit() {
        guard !loading else { return }
        let password = field.textField.text?.trimmingCharacters(in: .whitespaces) ?? ""
        guard !password.isEmpty else {
            setError("비밀번호를 입력해 주세요.")
            field.shake()
            return
        }
        setError(nil)
        loading = true
        Task {
            do {
                let name = try await AdminSession.login(password: password)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                view.endEditing(true)
                showWelcome(name)
            } catch {
                loading = false
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                setError((error as? LocalizedError)?.errorDescription ?? "로그인하지 못했어요. 잠시 후 다시 시도해 주세요.")
                field.shake()
            }
        }
    }

    /// 원라인 로그인 뒤 연출: "환영합니다 / ○○님" + 가운데서 퍼지는 파란 줄 → 어드민 탭바
    private func showWelcome(_ name: String) {
        let cover = UIView()
        cover.backgroundColor = .black
        cover.alpha = 0
        cover.translatesAutoresizingMaskIntoConstraints = false

        let hello = UILabel()
        hello.text = "환영합니다"
        hello.font = .systemFont(ofSize: 18)
        hello.textColor = UIColor(white: 1, alpha: 0.5)
        let who = UILabel()
        who.text = "\(name)님"
        who.font = .systemFont(ofSize: 42, weight: .heavy)
        who.textColor = .white
        who.adjustsFontSizeToFitWidth = true
        who.minimumScaleFactor = 0.6
        let words = UIStackView(arrangedSubviews: [hello, who])
        words.axis = .vertical
        words.alignment = .center
        words.spacing = 8
        words.alpha = 0
        words.transform = CGAffineTransform(translationX: 0, y: 20)

        let line = GradientLine()
        line.translatesAutoresizingMaskIntoConstraints = false
        let lineWidth = line.widthAnchor.constraint(equalToConstant: 0)

        let column = UIStackView(arrangedSubviews: [words, line])
        column.axis = .vertical
        column.alignment = .center
        column.spacing = 24
        column.translatesAutoresizingMaskIntoConstraints = false
        cover.addSubview(column)

        let host: UIView = navigationController?.view ?? view
        host.addSubview(cover)
        NSLayoutConstraint.activate([
            cover.topAnchor.constraint(equalTo: host.topAnchor),
            cover.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            cover.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            cover.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            column.centerXAnchor.constraint(equalTo: cover.centerXAnchor),
            column.centerYAnchor.constraint(equalTo: cover.centerYAnchor, constant: -20),
            column.leadingAnchor.constraint(greaterThanOrEqualTo: cover.leadingAnchor, constant: 24),
            line.heightAnchor.constraint(equalToConstant: 2),
            lineWidth,
        ])
        host.layoutIfNeeded()

        UIView.animate(withDuration: 0.3) { cover.alpha = 1 }
        UIView.animate(withDuration: 0.8, delay: 0.15, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: []) {
            words.alpha = 1
            words.transform = .identity
        }
        lineWidth.constant = 200
        UIView.animate(withDuration: 1, delay: 0.5, options: [.curveEaseOut]) { host.layoutIfNeeded() }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { [weak self] in
            self?.sceneDelegate?.enterAdmin()
            // 고객 화면으로 돌아왔을 때 로그인 화면이 남지 않게
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                cover.removeFromSuperview()
                self?.navigationController?.popToRootViewController(animated: false)
            }
        }
    }
}

// MARK: - 원라인 밑줄 입력칸

/// 초점이 오면 위에 파란 라벨이 뜨고, 밑줄 위로 파란 줄이 왼쪽부터 그어진다. 오른쪽 눈 단추로 보기/가리기.
final class UnderlineField: UIView {
    let textField = UITextField()
    private let label = UILabel()
    private let baseLine = UIView()
    private let focusLine = UIView()
    private let eye = UIButton(type: .system)
    private var isEditingNow = false

    var isError = false { didSet { refresh(animated: true) } }

    init(label text: String, placeholder: String) {
        super.init(frame: .zero)
        label.text = text
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = .clear

        textField.font = .systemFont(ofSize: 16)
        textField.textColor = .white
        textField.tintColor = AdminLoginViewController.blue
        textField.isSecureTextEntry = true
        textField.textContentType = .password
        textField.autocapitalizationType = .none
        textField.autocorrectionType = .no
        textField.spellCheckingType = .no
        textField.keyboardAppearance = .dark
        textField.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.foregroundColor: UIColor(white: 1, alpha: 0.3)])
        textField.addTarget(self, action: #selector(editingBegan), for: .editingDidBegin)
        textField.addTarget(self, action: #selector(editingEnded), for: .editingDidEnd)
        textField.addTarget(self, action: #selector(editingChanged), for: .editingChanged)

        eye.tintColor = UIColor(white: 1, alpha: 0.3)
        eye.setImage(UIImage(systemName: "eye", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15)), for: .normal)
        eye.accessibilityLabel = "비밀번호 보기"
        eye.addTarget(self, action: #selector(toggleSecure), for: .touchUpInside)

        baseLine.backgroundColor = UIColor(white: 1, alpha: 0.1)
        focusLine.backgroundColor = AdminLoginViewController.blue
        focusLine.layer.anchorPoint = CGPoint(x: 0, y: 0.5)
        focusLine.transform = CGAffineTransform(scaleX: 0.001, y: 1)
        focusLine.alpha = 0

        [label, textField, eye, baseLine].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            addSubview($0)
        }
        addSubview(focusLine) // 위치는 layoutSubviews 에서 직접(왼쪽 끝 기준으로 늘어난다)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),

            textField.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 2),
            textField.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            textField.trailingAnchor.constraint(equalTo: eye.leadingAnchor, constant: -4),
            textField.heightAnchor.constraint(equalToConstant: 40),

            eye.centerYAnchor.constraint(equalTo: textField.centerYAnchor),
            eye.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            eye.widthAnchor.constraint(equalToConstant: 40),
            eye.heightAnchor.constraint(equalToConstant: 40),

            baseLine.topAnchor.constraint(equalTo: textField.bottomAnchor, constant: 6),
            baseLine.leadingAnchor.constraint(equalTo: leadingAnchor),
            baseLine.trailingAnchor.constraint(equalTo: trailingAnchor),
            baseLine.heightAnchor.constraint(equalToConstant: 1),
            baseLine.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        // 라벨·여백을 눌러도 입력칸으로
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(focusField)))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        // anchorPoint x=0 → position 이 왼쪽 끝. 크기를 바꾸는 동안만 변형을 잠시 뗀다
        let t = focusLine.transform
        focusLine.transform = .identity
        focusLine.layer.position = CGPoint(x: 0, y: baseLine.frame.midY)
        focusLine.layer.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: 2)
        focusLine.transform = t
    }

    @objc private func focusField() { textField.becomeFirstResponder() }

    @objc private func editingBegan() { isEditingNow = true; refresh(animated: true) }
    @objc private func editingEnded() { isEditingNow = false; refresh(animated: true) }
    @objc private func editingChanged() { refresh(animated: true) }

    @objc private func toggleSecure() {
        textField.isSecureTextEntry.toggle()
        let name = textField.isSecureTextEntry ? "eye" : "eye.slash"
        eye.setImage(UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15)), for: .normal)
        eye.accessibilityLabel = textField.isSecureTextEntry ? "비밀번호 보기" : "비밀번호 가리기"
        // 보안 입력을 바꾸면 커서가 끝으로 안 가는 iOS 버릇을 바로잡는다
        if let text = textField.text, textField.isFirstResponder {
            textField.text = nil
            textField.insertText(text)
        }
    }

    private func refresh(animated: Bool) {
        let filled = !(textField.text ?? "").isEmpty
        let accent = isError ? AdminLoginViewController.red : AdminLoginViewController.blue
        let lineOn = isEditingNow || isError
        let changes = {
            self.label.textColor = (self.isEditingNow || filled || self.isError) ? accent : .clear
            self.focusLine.backgroundColor = accent
            self.focusLine.transform = lineOn ? .identity : CGAffineTransform(scaleX: 0.001, y: 1)
            self.focusLine.alpha = lineOn ? 1 : 0
        }
        if animated {
            UIView.animate(withDuration: 0.45, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: [.beginFromCurrentState], animations: changes)
        } else {
            changes()
        }
    }

    func shake() {
        let a = CAKeyframeAnimation(keyPath: "transform.translation.x")
        a.timingFunction = CAMediaTimingFunction(name: .easeOut)
        a.duration = 0.45
        a.values = [-10, 10, -8, 8, -4, 4, 0]
        layer.add(a, forKey: "shake")
    }
}

// MARK: - 숨 쉬는 그라데이션 단추

/// #2979FF → #1565C0 → #2979FF 그라데이션이 3초 주기로 천천히 흐르고, 누르면 살짝 작아지며 빛줄기가 지나간다.
final class BreathingButton: UIControl {
    private let gradient = CAGradientLayer()
    private let shine = CAGradientLayer()
    private let label = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)

    init(title: String) {
        super.init(frame: .zero)
        clipsToBounds = true
        gradient.colors = [AdminLoginViewController.blue.cgColor, AdminLoginViewController.deepBlue.cgColor, AdminLoginViewController.blue.cgColor]
        gradient.startPoint = CGPoint(x: 0, y: 0)
        gradient.endPoint = CGPoint(x: 1, y: 1)
        layer.addSublayer(gradient)

        shine.colors = [UIColor(white: 1, alpha: 0).cgColor, UIColor(white: 1, alpha: 0.15).cgColor, UIColor(white: 1, alpha: 0).cgColor]
        shine.startPoint = CGPoint(x: 0, y: 0.5)
        shine.endPoint = CGPoint(x: 1, y: 0.5)
        layer.addSublayer(shine)

        label.text = title
        label.font = .systemFont(ofSize: 16, weight: .bold)
        label.textColor = .white
        spinner.color = .white
        spinner.hidesWhenStopped = true
        let row = UIStackView(arrangedSubviews: [spinner, label])
        row.spacing = 8
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([row.centerXAnchor.constraint(equalTo: centerXAnchor), row.centerYAnchor.constraint(equalTo: centerYAnchor)])

        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = title
        addTarget(self, action: #selector(down), for: [.touchDown, .touchDragEnter])
        addTarget(self, action: #selector(up), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // 2배 폭 그라데이션을 좌우로 흘려 background-position 200% 애니메이션을 흉내 낸다
        gradient.bounds = CGRect(x: 0, y: 0, width: bounds.width * 2, height: bounds.height)
        if gradient.animation(forKey: "breathe") == nil { gradient.position = CGPoint(x: bounds.width, y: bounds.midY) }
        shine.frame = CGRect(x: -bounds.width, y: 0, width: bounds.width, height: bounds.height)
        CATransaction.commit()
        if window != nil, gradient.animation(forKey: "breathe") == nil { startBreathing() }
    }

    func startBreathing() {
        guard bounds.width > 0 else { return }
        gradient.removeAnimation(forKey: "breathe")
        let a = CABasicAnimation(keyPath: "position.x")
        a.fromValue = bounds.width
        a.toValue = 0
        a.duration = 1.5
        a.autoreverses = true
        a.repeatCount = .infinity
        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        a.isRemovedOnCompletion = false
        gradient.add(a, forKey: "breathe")
    }

    override var isEnabled: Bool {
        didSet { alpha = isEnabled ? 1 : 0.5 }
    }

    func setLoading(_ loading: Bool, title: String) {
        label.text = title
        isEnabled = !loading
        alpha = 1
        if loading { spinner.startAnimating() } else { spinner.stopAnimating() }
    }

    @objc private func down() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        UIView.animate(withDuration: 0.12, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.transform = CGAffineTransform(scaleX: 0.97, y: 0.97)
        }
        let sweep = CABasicAnimation(keyPath: "position.x")
        sweep.fromValue = -bounds.width / 2
        sweep.toValue = bounds.width * 1.5
        sweep.duration = 0.7
        sweep.timingFunction = CAMediaTimingFunction(name: .easeOut)
        shine.add(sweep, forKey: "sweep")
    }

    @objc private func up() {
        UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.6, initialSpringVelocity: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.transform = .identity
        }
    }
}

/// 가운데가 파랗고 양 끝이 사라지는 2pt 줄(환영 화면)
private final class GradientLine: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    override init(frame: CGRect) {
        super.init(frame: frame)
        let g = layer as! CAGradientLayer
        g.colors = [UIColor.clear.cgColor, AdminLoginViewController.blue.cgColor, UIColor.clear.cgColor]
        g.startPoint = CGPoint(x: 0, y: 0.5)
        g.endPoint = CGPoint(x: 1, y: 0.5)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}

private extension UILabel {
    func setLineSpacing(_ spacing: CGFloat) {
        guard let text else { return }
        let style = NSMutableParagraphStyle()
        style.lineSpacing = spacing
        attributedText = NSAttributedString(string: text, attributes: [.paragraphStyle: style, .font: font as Any, .foregroundColor: textColor as Any])
    }
}
