import AVFoundation
import UIKit

/// 팀 어드민 로그인(네이티브) — 원라인 로그인 화면(onelinesolution.kr/login 모바일)을 그대로 옮겼다.
/// 위 50% = 영상 히어로(흰색으로 녹아드는 아래 끝, 왼쪽 위 유리 뒤로 단추 + 그 옆 로고) ·
/// 둥근 입력칸(초점 파란 2px 테두리·위로 뜨는 라벨·눈 단추) · 파란 방사+선형 그라데이션 로그인 단추 · Face ID 단추(켜 둔 경우) ·
/// 안내 줄 · 맨 아래 검은 유리 '홈페이지' 알약과 작은 링크. 등장은 영상 페이드·줌 → 요소가 70ms 간격으로 떠오른다.
/// 성공하면 서버가 준 jl_admin 쿠키를 웹뷰 저장소에 넣고 "환영합니다 ○○님" 뒤 어드민 탭바로 바꾼다.
final class AdminLoginViewController: UIViewController, UITextFieldDelegate, UIGestureRecognizerDelegate {
    // 원라인 로그인 색(토스 회색 계열)
    enum Palette {
        static let ink = UIColor(rgb: 0x333D4B)
        static let strong = UIColor(rgb: 0x191F28)
        static let gray = UIColor(rgb: 0x6B7684)
        static let placeholder = UIColor(rgb: 0x8B95A1)
        static let faint = UIColor(rgb: 0xB0B8C1)
        static let blue = UIColor(rgb: 0x3182F6)
        static let red = UIColor(rgb: 0xF04452)
        static let weak = UIColor(rgb: 0xF2F4F6)
        static let heroBack = UIColor(rgb: 0xEBEBEE)
        static let ring = UIColor(red: 0, green: 27 / 255, blue: 55 / 255, alpha: 0.1)
        static let logo = UIColor(rgb: 0x202632)
        static let glass = UIColor(red: 17 / 255, green: 22 / 255, blue: 30 / 255, alpha: 1)
    }

    private let scroll = UIScrollView()
    private let content = UIView()
    private let hero = HeroVideoView()
    private let logo = UIImageView(image: UIImage(named: "LaunchLogo")?.withRenderingMode(.alwaysTemplate))
    private let back = AdminLoginViewController.makeGlassBack()
    private let field = OLField(label: "비밀번호", placeholder: "비밀번호")
    private let errorRow = UIStackView()
    private let errorLabel = UILabel()
    private let submit = OLSubmitButton(title: "로그인")
    private let faceButton = UIButton(type: .system)
    private var form: UIStackView!
    private var didAutoFace = false
    private let links = UIButton(type: .system)
    private let mini = UIStackView()
    private var miniBottom: NSLayoutConstraint!
    private var rising: [UIView] = []
    private var didIntro = false
    private weak var savedPopDelegate: UIGestureRecognizerDelegate?
    private var loading = false {
        didSet { submit.setLoading(loading, title: loading ? "로그인 중..." : "로그인") }
    }

    init() {
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    deinit { NotificationCenter.default.removeObserver(self) }

    override var preferredStatusBarStyle: UIStatusBarStyle { .darkContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        overrideUserInterfaceStyle = .light

        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.alwaysBounceVertical = false
        scroll.keyboardDismissMode = .interactive
        scroll.showsVerticalScrollIndicator = false
        scroll.backgroundColor = .white
        view.addSubview(scroll)
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)

        // 히어로: 영상 + 로고 + 유리 뒤로 단추
        logo.tintColor = Palette.logo
        logo.contentMode = .scaleAspectFit
        logo.accessibilityLabel = "제이씨랩"
        back.accessibilityLabel = "뒤로"
        back.addTarget(self, action: #selector(goBack), for: .touchUpInside)

        // 입력칸
        field.textField.delegate = self
        field.textField.returnKeyType = .go
        field.textField.addTarget(self, action: #selector(textChanged), for: .editingChanged)

        // 오류 줄
        let dot = UIView()
        dot.backgroundColor = Palette.red
        dot.layer.cornerRadius = 3
        dot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([dot.widthAnchor.constraint(equalToConstant: 6), dot.heightAnchor.constraint(equalToConstant: 6)])
        errorLabel.font = .systemFont(ofSize: 14)
        errorLabel.textColor = Palette.red
        errorLabel.numberOfLines = 0
        errorRow.addArrangedSubview(dot)
        errorRow.addArrangedSubview(errorLabel)
        errorRow.spacing = 8
        errorRow.alignment = .center
        errorRow.isHidden = true
        errorRow.alpha = 0

        submit.addTarget(self, action: #selector(submitTapped), for: .touchUpInside)

        // 원라인 약한 단추(#F2F4F6) 자리에 Face ID 로그인
        var face = UIButton.Configuration.filled()
        face.baseBackgroundColor = Palette.weak
        face.baseForegroundColor = UIColor(rgb: 0x4E5968)
        face.image = UIImage(systemName: BiometricLogin.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .medium))
        face.imagePadding = 8
        face.attributedTitle = AttributedString("\(BiometricLogin.name)로 로그인", attributes: AttributeContainer([
            .font: UIFont.systemFont(ofSize: 17, weight: OLFont.w560), .kern: -0.19,
        ]))
        face.cornerStyle = .fixed
        face.background.cornerRadius = 17
        faceButton.configuration = face
        faceButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        faceButton.addTarget(self, action: #selector(faceLogin), for: .touchUpInside)

        // 안내 줄: "팀원이 아니신가요? 고객 화면으로"
        let line = NSMutableAttributedString(string: "팀원이 아니신가요? ", attributes: [
            .font: UIFont.systemFont(ofSize: 15), .foregroundColor: Palette.gray, .kern: -0.16,
        ])
        line.append(NSAttributedString(string: "고객 화면으로", attributes: [
            .font: UIFont.systemFont(ofSize: 15, weight: OLFont.w560), .foregroundColor: Palette.blue, .kern: -0.16,
        ]))
        links.setAttributedTitle(line, for: .normal)
        links.addTarget(self, action: #selector(goBack), for: .touchUpInside)

        // 맨 아래: 검은 유리 '홈페이지' 알약 + 개인정보 + 문의하기
        let home = GlassPillButton(title: "홈페이지")
        home.addTarget(self, action: #selector(goHome), for: .touchUpInside)
        let privacy = MiniLinkButton(title: "개인정보", symbol: "shield")
        privacy.addTarget(self, action: #selector(openPrivacy), for: .touchUpInside)
        let contact = MiniLinkButton(title: "문의하기", symbol: "doc.text")
        contact.addTarget(self, action: #selector(openContact), for: .touchUpInside)
        [home, privacy, contact].forEach { mini.addArrangedSubview($0) }
        mini.alignment = .center
        mini.spacing = 4
        mini.setCustomSpacing(8, after: home)

        let form = UIStackView(arrangedSubviews: [field, errorRow, submit, faceButton, links])
        form.axis = .vertical
        form.setCustomSpacing(12, after: field)
        form.setCustomSpacing(16, after: errorRow)
        form.setCustomSpacing(14, after: faceButton)
        self.form = form
        refreshFaceButton()

        [hero, logo, back, form, mini].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview($0)
        }

        let fill = content.heightAnchor.constraint(equalTo: view.heightAnchor)
        fill.priority = .defaultLow
        let formWidth = form.widthAnchor.constraint(equalTo: content.widthAnchor, constant: -48)
        formWidth.priority = .defaultHigh
        let heroHeight = hero.heightAnchor.constraint(equalTo: view.heightAnchor, multiplier: 0.5)
        heroHeight.priority = .required - 1
        miniBottom = mini.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -8)

        // 자판이 올라오면 스크롤 칸이 자판 위까지로 줄고, 내용은 화면 높이를 유지해 위로 밀어 볼 수 있다
        if #available(iOS 17.0, *) { view.keyboardLayoutGuide.usesBottomSafeArea = false }
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            content.heightAnchor.constraint(greaterThanOrEqualTo: view.heightAnchor),
            fill,

            hero.topAnchor.constraint(equalTo: content.topAnchor),
            hero.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            hero.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            heroHeight,
            hero.heightAnchor.constraint(greaterThanOrEqualToConstant: 140),

            // 왼쪽 위: 유리 뒤로 단추 → 그 옆에 jaicy 로고
            back.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            back.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            logo.centerYAnchor.constraint(equalTo: back.centerYAnchor),
            logo.leadingAnchor.constraint(equalTo: back.trailingAnchor, constant: 12),
            logo.heightAnchor.constraint(equalToConstant: 22),
            logo.widthAnchor.constraint(equalToConstant: 86),

            form.topAnchor.constraint(equalTo: hero.bottomAnchor, constant: 32),
            form.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            form.widthAnchor.constraint(lessThanOrEqualToConstant: 460),
            formWidth,

            mini.topAnchor.constraint(greaterThanOrEqualTo: form.bottomAnchor, constant: 24),
            mini.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            miniBottom,
        ])

        let tap = UITapGestureRecognizer(target: self, action: #selector(endEditing))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        view.addGestureRecognizer(tap)

        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillShow), name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(resumeVideo), name: UIApplication.didBecomeActiveNotification, object: nil)

        // 등장 준비(원라인 is-pre): 영상·떠오를 요소를 숨겨 둔다
        rising = [field, submit, faceButton, links, mini]
        hero.alpha = 0
        logo.alpha = 0
        rising.forEach { $0.alpha = 0; $0.transform = CGAffineTransform(translationX: 0, y: 18) }
        back.alpha = 0
        back.transform = CGAffineTransform(translationX: 0, y: 10).scaledBy(x: 0.86, y: 0.86)
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        miniBottom.constant = -(8 + view.safeAreaInsets.bottom)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        hero.play()
        refreshFaceButton()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // 머리를 숨겨도 왼쪽 끝 밀어서 뒤로 가기가 되게
        if let pop = navigationController?.interactivePopGestureRecognizer {
            savedPopDelegate = pop.delegate
            pop.delegate = self
        }
        intro()
        // Face ID 를 켜 뒀으면 화면이 뜨자마자 한 번 얼굴을 확인한다(취소하면 비밀번호로)
        if BiometricLogin.isEnabled, !didAutoFace {
            didAutoFace = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let self, self.viewIfLoaded?.window != nil else { return }
                self.faceLogin()
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.interactivePopGestureRecognizer?.delegate = savedPopDelegate
        navigationController?.setNavigationBarHidden(false, animated: animated)
        hero.pause()
    }

    /// 원라인 is-intro: 영상 1.3s 페이드 + 2.4s 줌아웃, 요소는 0.26s 뒤 70ms 간격으로 0.9s 떠오름, 유리 단추는 0.52s 뒤
    private func intro() {
        guard !didIntro else { return }
        didIntro = true
        let expo = UICubicTimingParameters(controlPoint1: CGPoint(x: 0.16, y: 1), controlPoint2: CGPoint(x: 0.3, y: 1))
        let soft = UICubicTimingParameters(controlPoint1: CGPoint(x: 0.22, y: 1), controlPoint2: CGPoint(x: 0.36, y: 1))

        hero.setZoom(1.08)
        let fade = UIViewPropertyAnimator(duration: 1.3, timingParameters: soft)
        fade.addAnimations { self.hero.alpha = 1; self.logo.alpha = 1 }
        fade.startAnimation()
        let zoom = UIViewPropertyAnimator(duration: 2.4, timingParameters: expo)
        zoom.addAnimations { self.hero.setZoom(1) }
        zoom.startAnimation()

        for (i, item) in rising.enumerated() {
            let a = UIViewPropertyAnimator(duration: 0.9, timingParameters: expo)
            a.addAnimations { item.alpha = 1; item.transform = .identity }
            a.startAnimation(afterDelay: 0.26 + Double(i) * 0.07)
        }
        let glass = UIViewPropertyAnimator(duration: 1, timingParameters: expo)
        glass.addAnimations { self.back.alpha = 1; self.back.transform = .identity }
        glass.startAnimation(afterDelay: 0.52)
    }

    // MARK: 동작

    @objc private func endEditing() { view.endEditing(true) }

    @objc private func resumeVideo() {
        if viewIfLoaded?.window != nil { hero.play() }
    }

    @objc private func goBack() {
        view.endEditing(true)
        navigationController?.popViewController(animated: true)
    }

    @objc private func goHome() {
        let tabs = tabBarController as? MainTabBarController
        navigationController?.popToRootViewController(animated: false)
        tabs?.select(.home)
    }

    @objc private func openContact() {
        let tabs = tabBarController as? MainTabBarController
        navigationController?.popToRootViewController(animated: false)
        tabs?.select(.contact)
    }

    @objc private func openPrivacy() {
        navigationController?.pushViewController(WebTabViewController(path: "/privacy", title: "개인정보처리방침", kind: .pushed), animated: true)
    }

    private func refreshFaceButton() {
        let on = BiometricLogin.isEnabled
        faceButton.isHidden = !on
        form?.setCustomSpacing(on ? 8 : 14, after: submit)
    }

    /// 얼굴 확인 → 키체인 비밀번호 → 같은 로그인 API
    @objc private func faceLogin() {
        guard !loading else { return }
        view.endEditing(true)
        setError(nil)
        Task {
            let password: String
            do {
                password = try await BiometricLogin.unlock()
            } catch BiometricLogin.Failure.cancelled {
                return
            } catch {
                refreshFaceButton()
                setError(error.localizedDescription)
                return
            }
            loading = true
            do {
                let name = try await AdminSession.login(password: password)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                showWelcome(name)
            } catch {
                loading = false
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                if (error as? APIError)?.status == 401 {
                    // 비밀번호가 바뀌었다 → 보관한 것을 지우고, 새 비밀번호로 로그인하면 다시 켤지 묻는다
                    BiometricLogin.turnOff()
                    BiometricLogin.asked = false
                    refreshFaceButton()
                    setError("비밀번호가 바뀌었어요. 새 비밀번호로 로그인해 주세요.")
                    field.textField.becomeFirstResponder()
                } else {
                    setError(error.localizedDescription)
                }
            }
        }
    }

    /// 비밀번호 로그인 성공 뒤: Face ID 를 켜 뒀으면 새 비밀번호로 조용히 바꿔 넣고, 아직 안 물었으면 한 번 묻는다
    private func offerBiometric(_ password: String, then next: @escaping () -> Void) {
        if BiometricLogin.isEnabled {
            BiometricLogin.save(password)
            next()
            return
        }
        guard BiometricLogin.isAvailable, !BiometricLogin.asked else { next(); return }
        BiometricLogin.asked = true
        let alert = UIAlertController(
            title: "다음부터 \(BiometricLogin.name)로 로그인할까요?",
            message: "비밀번호는 이 기기에만 잠가 두고, 얼굴을 확인해야만 꺼내 써요. 마이페이지에서 언제든 끌 수 있어요.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "나중에", style: .cancel) { _ in next() })
        alert.addAction(UIAlertAction(title: "사용하기", style: .default) { _ in
            BiometricLogin.save(password)
            next()
        })
        present(alert, animated: true)
    }

    @objc private func textChanged() {
        if !errorRow.isHidden { setError(nil) }
    }

    @objc private func keyboardWillShow() {
        // 자판 위로 로그인 단추와 안내 줄이 보이게 올린다
        DispatchQueue.main.async {
            self.view.layoutIfNeeded()
            let target = self.links.convert(self.links.bounds, to: self.scroll).insetBy(dx: 0, dy: -12)
            self.scroll.scrollRectToVisible(target, animated: true)
        }
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        submitTapped()
        return false
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === navigationController?.interactivePopGestureRecognizer {
            return (navigationController?.viewControllers.count ?? 0) > 1
        }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard gestureRecognizer !== navigationController?.interactivePopGestureRecognizer, let hit = touch.view else { return true }
        return !(hit is UIControl || hit.isDescendant(of: field))
    }

    private func setError(_ message: String?) {
        errorLabel.text = message
        UIView.animate(withDuration: 0.2) {
            self.errorRow.isHidden = message == nil
            self.errorRow.alpha = message == nil ? 0 : 1
            self.view.layoutIfNeeded()
        }
    }

    @objc private func submitTapped() {
        guard !loading else { return }
        let password = field.textField.text?.trimmingCharacters(in: .whitespaces) ?? ""
        guard !password.isEmpty else {
            setError("비밀번호를 입력해 주세요.")
            field.textField.becomeFirstResponder()
            return
        }
        setError(nil)
        loading = true
        Task {
            do {
                let name = try await AdminSession.login(password: password)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                view.endEditing(true)
                offerBiometric(password) { [weak self] in self?.showWelcome(name) }
            } catch {
                loading = false
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                setError((error as? LocalizedError)?.errorDescription ?? "로그인하지 못했어요. 잠시 후 다시 시도해 주세요.")
            }
        }
    }

    /// 원라인 로그인 뒤 연출: "환영합니다 / ○○님"(fade-in-up) + 가운데서 퍼지는 파란 줄(expand-line) → 어드민 탭바
    private func showWelcome(_ name: String) {
        let cover = UIView()
        cover.backgroundColor = .white
        cover.alpha = 0
        cover.translatesAutoresizingMaskIntoConstraints = false

        let hello = UILabel()
        hello.text = "환영합니다"
        hello.font = .systemFont(ofSize: 18)
        hello.textColor = Palette.gray
        let who = UILabel()
        who.text = "\(name)님"
        who.font = .systemFont(ofSize: 42, weight: .heavy)
        who.textColor = Palette.strong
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

// MARK: - 글꼴 굵기(원라인 Pretendard 가변 굵기 근사)

enum OLFont {
    static let w470 = UIFont.Weight(0.08)
    static let w560 = UIFont.Weight(0.26)
}

extension UIColor {
    convenience init(rgb: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: alpha)
    }
}

// MARK: - 영상 히어로

/// 반복 재생하는 무음 영상(채움) + 첫 장면 그림(영상 준비 전) + 아래 끝을 흰색으로 녹이는 그라데이션.
private final class HeroVideoView: UIView {
    private let zoomBox = UIView()
    private let poster = UIImageView()
    private let playerView = PlayerView()
    private let fade = CAGradientLayer()
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var readyObservation: NSKeyValueObservation?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = AdminLoginViewController.Palette.heroBack
        clipsToBounds = true
        isAccessibilityElement = false

        zoomBox.translatesAutoresizingMaskIntoConstraints = false
        addSubview(zoomBox)
        poster.image = Bundle.main.path(forResource: "AdminLoginPoster", ofType: "jpg").flatMap(UIImage.init(contentsOfFile:))
        poster.contentMode = .scaleAspectFill
        poster.translatesAutoresizingMaskIntoConstraints = false
        // 그림 원래 크기(720×1280)가 히어로 높이를 밀어 늘리지 않게
        poster.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        poster.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        poster.setContentHuggingPriority(.defaultLow, for: .vertical)
        zoomBox.addSubview(poster)
        playerView.translatesAutoresizingMaskIntoConstraints = false
        playerView.alpha = 0
        zoomBox.addSubview(playerView)
        NSLayoutConstraint.activate([
            zoomBox.topAnchor.constraint(equalTo: topAnchor),
            zoomBox.bottomAnchor.constraint(equalTo: bottomAnchor),
            zoomBox.leadingAnchor.constraint(equalTo: leadingAnchor),
            zoomBox.trailingAnchor.constraint(equalTo: trailingAnchor),
            poster.topAnchor.constraint(equalTo: zoomBox.topAnchor),
            poster.bottomAnchor.constraint(equalTo: zoomBox.bottomAnchor),
            poster.leadingAnchor.constraint(equalTo: zoomBox.leadingAnchor),
            poster.trailingAnchor.constraint(equalTo: zoomBox.trailingAnchor),
            playerView.topAnchor.constraint(equalTo: zoomBox.topAnchor),
            playerView.bottomAnchor.constraint(equalTo: zoomBox.bottomAnchor),
            playerView.leadingAnchor.constraint(equalTo: zoomBox.leadingAnchor),
            playerView.trailingAnchor.constraint(equalTo: zoomBox.trailingAnchor),
        ])

        // 원라인 .ol-login-video__fade (앱 모드): 80% 투명 → 92% 흰 60% → 100% 흰색
        let white = UIColor.white
        fade.colors = [white.withAlphaComponent(0).cgColor, white.withAlphaComponent(0.6).cgColor, white.cgColor]
        fade.locations = [0.8, 0.92, 1]
        layer.addSublayer(fade)

        guard let url = Bundle.main.url(forResource: "AdminLoginHero", withExtension: "mp4") else { return }
        let item = AVPlayerItem(url: url)
        let queue = AVQueuePlayer()
        queue.isMuted = true
        queue.preventsDisplaySleepDuringVideoPlayback = false
        queue.allowsExternalPlayback = false
        looper = AVPlayerLooper(player: queue, templateItem: item)
        player = queue
        playerView.playerLayer.player = queue
        playerView.playerLayer.videoGravity = .resizeAspectFill
        readyObservation = playerView.playerLayer.observe(\.isReadyForDisplay, options: [.new]) { [weak self] layer, _ in
            guard layer.isReadyForDisplay else { return }
            DispatchQueue.main.async { UIView.animate(withDuration: 0.3) { self?.playerView.alpha = 1 } }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.frame = bounds
        CATransaction.commit()
    }

    func setZoom(_ scale: CGFloat) { zoomBox.transform = CGAffineTransform(scaleX: scale, y: scale) }
    func play() { player?.play() }
    func pause() { player?.pause() }
}

private final class PlayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

// MARK: - 원라인 입력칸

/// 흰 바탕 · 모서리 17 · 1px 옅은 테두리, 초점이면 파란 2px. 값이 있거나 초점이면 테두리 위에 라벨이 뜬다.
final class OLField: UIView {
    let textField = UITextField()
    private let label = OLFloatLabel()
    private let eye = UIButton(type: .system)
    private var editingNow = false

    init(label text: String, placeholder: String) {
        super.init(frame: .zero)
        backgroundColor = .white
        layer.cornerRadius = 17
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = AdminLoginViewController.Palette.ring.cgColor

        textField.font = .systemFont(ofSize: 17)
        textField.textColor = AdminLoginViewController.Palette.ink
        textField.tintColor = AdminLoginViewController.Palette.blue
        textField.defaultTextAttributes[.kern] = -0.19
        textField.isSecureTextEntry = true
        textField.textContentType = .password
        textField.autocapitalizationType = .none
        textField.autocorrectionType = .no
        textField.spellCheckingType = .no
        textField.keyboardAppearance = .light
        textField.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [
            .foregroundColor: AdminLoginViewController.Palette.placeholder, .kern: -0.19,
        ])
        textField.addTarget(self, action: #selector(began), for: .editingDidBegin)
        textField.addTarget(self, action: #selector(ended), for: .editingDidEnd)
        textField.addTarget(self, action: #selector(changed), for: .editingChanged)

        label.text = text
        label.font = .systemFont(ofSize: 12, weight: OLFont.w470)
        label.textColor = AdminLoginViewController.Palette.gray
        label.backgroundColor = .white
        label.layer.cornerRadius = 4
        label.clipsToBounds = true
        label.alpha = 0
        label.transform = CGAffineTransform(translationX: 0, y: 6)

        eye.tintColor = AdminLoginViewController.Palette.faint
        eye.setImage(UIImage(systemName: "eye", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17)), for: .normal)
        eye.accessibilityLabel = "비밀번호 보기"
        eye.addTarget(self, action: #selector(toggleSecure), for: .touchUpInside)

        [textField, eye, label].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            addSubview($0)
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 48),
            textField.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            textField.trailingAnchor.constraint(equalTo: eye.leadingAnchor),
            textField.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            textField.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
            eye.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            eye.centerYAnchor.constraint(equalTo: centerYAnchor),
            eye.widthAnchor.constraint(equalToConstant: 40),
            eye.heightAnchor.constraint(equalToConstant: 40),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            label.centerYAnchor.constraint(equalTo: topAnchor),
        ])
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(focus)))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    @objc private func focus() { textField.becomeFirstResponder() }
    @objc private func began() { editingNow = true; refresh() }
    @objc private func ended() { editingNow = false; refresh() }
    @objc private func changed() { refresh() }

    @objc private func toggleSecure() {
        textField.isSecureTextEntry.toggle()
        let name = textField.isSecureTextEntry ? "eye" : "eye.slash"
        eye.setImage(UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17)), for: .normal)
        eye.accessibilityLabel = textField.isSecureTextEntry ? "비밀번호 보기" : "비밀번호 가리기"
        if let text = textField.text, textField.isFirstResponder {
            textField.text = nil
            textField.insertText(text)
        }
    }

    private func refresh() {
        let up = editingNow || !(textField.text ?? "").isEmpty
        let color = (editingNow ? AdminLoginViewController.Palette.blue : AdminLoginViewController.Palette.ring).cgColor
        let width: CGFloat = editingNow ? 2 : 1
        let a = CABasicAnimation(keyPath: "borderColor")
        a.fromValue = layer.borderColor
        a.toValue = color
        let b = CABasicAnimation(keyPath: "borderWidth")
        b.fromValue = layer.borderWidth
        b.toValue = width
        let group = CAAnimationGroup()
        group.animations = [a, b]
        group.duration = 0.2
        layer.add(group, forKey: "ring")
        layer.borderColor = color
        layer.borderWidth = width
        UIView.animate(withDuration: 0.18, delay: 0, options: [.beginFromCurrentState]) {
            self.label.alpha = up ? 1 : 0
            self.label.transform = up ? .identity : CGAffineTransform(translationX: 0, y: 6)
            self.label.textColor = self.editingNow ? AdminLoginViewController.Palette.blue : AdminLoginViewController.Palette.gray
        }
    }
}

/// 좌우 4pt 여백이 있는 라벨(테두리를 끊고 올라앉는 입력칸 라벨)
private final class OLFloatLabel: UILabel {
    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: s.width + 8, height: 16)
    }
    override func drawText(in rect: CGRect) { super.drawText(in: rect.insetBy(dx: 4, dy: 0)) }
}

// MARK: - 원라인 로그인 단추

/// 높이 52 · 모서리 16 · 파란 선형(100°) 위에 왼쪽 아래에서 번지는 밝은 방사 그라데이션. 누르면 살짝 어둡고 작아진다.
final class OLSubmitButton: UIControl {
    private let base = CAGradientLayer()
    private let glow = CAGradientLayer()
    private let dim = UIView()
    private let label = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)

    init(title: String) {
        super.init(frame: .zero)
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        clipsToBounds = true
        backgroundColor = UIColor(rgb: 0x4880EC)

        // linear-gradient(100deg, #5c92f2 0%, #4b83ee 34%, #4880ec 100%)
        base.colors = [UIColor(rgb: 0x5C92F2).cgColor, UIColor(rgb: 0x4B83EE).cgColor, UIColor(rgb: 0x4880EC).cgColor]
        base.locations = [0, 0.34, 1]
        base.startPoint = CGPoint(x: 0, y: 0.41)
        base.endPoint = CGPoint(x: 1, y: 0.59)
        layer.addSublayer(base)
        // radial-gradient(42% 170% at 6% 100%, #80b0fbf2 0%, #7aaafa99 45%, #7aaafa00 100%)
        glow.type = .radial
        glow.colors = [UIColor(rgb: 0x80B0FB, alpha: 0.95).cgColor, UIColor(rgb: 0x7AAAFA, alpha: 0.6).cgColor, UIColor(rgb: 0x7AAAFA, alpha: 0).cgColor]
        glow.locations = [0, 0.45, 1]
        glow.startPoint = CGPoint(x: 0.06, y: 1)
        glow.endPoint = CGPoint(x: 0.48, y: 2.7)
        layer.addSublayer(glow)

        dim.backgroundColor = UIColor(white: 0, alpha: 0.07)
        dim.alpha = 0
        dim.isUserInteractionEnabled = false
        dim.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dim)

        label.text = title
        label.font = .systemFont(ofSize: 17, weight: .bold)
        label.textColor = .white
        spinner.color = .white
        spinner.hidesWhenStopped = true
        let row = UIStackView(arrangedSubviews: [spinner, label])
        row.spacing = 8
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 52),
            dim.topAnchor.constraint(equalTo: topAnchor),
            dim.bottomAnchor.constraint(equalTo: bottomAnchor),
            dim.leadingAnchor.constraint(equalTo: leadingAnchor),
            dim.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.centerXAnchor.constraint(equalTo: centerXAnchor),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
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
        base.frame = bounds
        glow.frame = bounds
        CATransaction.commit()
    }

    func setLoading(_ loading: Bool, title: String) {
        label.text = title
        isEnabled = !loading
        if loading { spinner.startAnimating() } else { spinner.stopAnimating() }
    }

    @objc private func down() {
        UIView.animate(withDuration: 0.12, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.transform = CGAffineTransform(scaleX: 0.98, y: 0.98)
            self.dim.alpha = 1
        }
    }

    @objc private func up() {
        UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.transform = .identity
            self.dim.alpha = 0
        }
    }
}

// MARK: - 유리 단추들

/// 뒤로 단추 — iOS 26 은 시스템 Liquid Glass(누르면 유리가 부풀고 빛남), 그 전은 밝은 유리(얇은 흐림 + 흰 테두리).
extension AdminLoginViewController {
    static func makeGlassBack() -> UIButton {
        var config: UIButton.Configuration
        if #available(iOS 26.0, *) {
            config = .glass()
        } else {
            config = .plain()
            config.background.visualEffect = UIBlurEffect(style: .systemUltraThinMaterialLight)
            config.background.strokeColor = UIColor(white: 1, alpha: 0.7)
            config.background.strokeWidth = 1
        }
        config.image = UIImage(systemName: "chevron.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold))
        config.baseForegroundColor = Palette.strong
        config.cornerStyle = .capsule
        config.contentInsets = .zero
        let button = UIButton(configuration: config)
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 44),
            button.heightAnchor.constraint(equalToConstant: 44),
        ])
        return button
    }
}

/// 원라인 .ol-login-mini__home: 높이 32 알약 · 어두운 유리(78%) · 흰 14 굵게
private final class GlassPillButton: UIControl {
    init(title: String) {
        super.init(frame: .zero)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.22
        layer.shadowRadius = 10
        layer.shadowOffset = CGSize(width: 0, height: 4)
        let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterialDark))
        blur.isUserInteractionEnabled = false
        blur.layer.cornerRadius = 16
        blur.clipsToBounds = true
        blur.contentView.backgroundColor = AdminLoginViewController.Palette.glass.withAlphaComponent(0.6)
        blur.layer.borderWidth = 1
        blur.layer.borderColor = UIColor(white: 1, alpha: 0.14).cgColor
        let label = UILabel()
        label.text = title
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.textColor = .white
        [blur, label].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; addSubview($0) }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 32),
            blur.topAnchor.constraint(equalTo: topAnchor),
            blur.bottomAnchor.constraint(equalTo: bottomAnchor),
            blur.leadingAnchor.constraint(equalTo: leadingAnchor),
            blur.trailingAnchor.constraint(equalTo: trailingAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = title
        addTarget(self, action: #selector(down), for: [.touchDown, .touchDragEnter])
        addTarget(self, action: #selector(up), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    @objc private func down() {
        UIView.animate(withDuration: 0.2, delay: 0, usingSpringWithDamping: 0.6, initialSpringVelocity: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.transform = CGAffineTransform(scaleX: 0.94, y: 0.94)
        }
    }

    @objc private func up() {
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.55, initialSpringVelocity: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.transform = .identity
        }
    }
}

/// 원라인 .ol-login-mini__link: 회색 작은 아이콘 + 13pt 글, 누르면 옅은 회색 바탕
private final class MiniLinkButton: UIButton {
    init(title: String, symbol: String) {
        super.init(frame: .zero)
        var config = UIButton.Configuration.plain()
        config.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .regular))
        config.imagePadding = 6
        config.imageColorTransformer = UIConfigurationColorTransformer { _ in AdminLoginViewController.Palette.placeholder }
        config.attributedTitle = AttributedString(title, attributes: AttributeContainer([
            .font: UIFont.systemFont(ofSize: 13, weight: OLFont.w470),
            .foregroundColor: AdminLoginViewController.Palette.gray,
        ]))
        config.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)
        config.background.cornerRadius = 8
        configuration = config
        configurationUpdateHandler = { button in
            button.configuration?.background.backgroundColor = button.isHighlighted ? AdminLoginViewController.Palette.weak : .clear
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}

/// 가운데가 파랗고 양 끝이 사라지는 2pt 줄(환영 화면)
private final class GradientLine: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    override init(frame: CGRect) {
        super.init(frame: frame)
        let g = layer as! CAGradientLayer
        g.colors = [UIColor.clear.cgColor, AdminLoginViewController.Palette.blue.cgColor, UIColor.clear.cgColor]
        g.startPoint = CGPoint(x: 0, y: 0.5)
        g.endPoint = CGPoint(x: 1, y: 0.5)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}
