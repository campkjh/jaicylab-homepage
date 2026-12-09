import AuthenticationServices
import AVFoundation
import UIKit

/// 팀 어드민 로그인(네이티브) — 원라인 로그인 화면(onelinesolution.kr/login 모바일)을 그대로 옮겼다.
/// 위 50% = 영상 히어로(흰색으로 녹아드는 아래 끝, 왼쪽 위 유리 뒤로 단추 + 그 옆 로고) ·
/// 아이디·비밀번호 둥근 칸(초점 파란 2px 테두리·테두리를 끊고 올라앉는 라벨·눈 단추) · 파란 그라데이션 로그인 단추 ·
/// 보조 한 줄 [생체 로그인 | Apple | 카카오](원라인 .ol-login__alt) · "계정이 없으신가요? 회원가입" · 맨 아래 개인정보·문의.
/// 아이디 로그인 = 팀원 계정(승인돼야 통과) 또는 기존 팀 계정(아이디 = 이름). Apple·카카오 = 고객 로그인 → 팀원 연결(처음이면 승인 대기 신청).
/// 성공하면 jl_admin 쿠키를 웹뷰 저장소에 넣고 "환영합니다 ○○님" 뒤 어드민 탭바로 바꾼다.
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
        static let weakText = UIColor(rgb: 0x4E5968)
        static let heroBack = UIColor(rgb: 0xEBEBEE)
        static let ring = UIColor(red: 0, green: 27 / 255, blue: 55 / 255, alpha: 0.1)
        static let logo = UIColor(rgb: 0x202632)
        static let kakao = UIColor(rgb: 0xFEE500)
    }

    private let scroll = UIScrollView()
    private let content = UIView()
    private let hero = HeroVideoView()
    private let logo = UIImageView(image: UIImage(named: "LaunchLogo")?.withRenderingMode(.alwaysTemplate))
    private let back = AdminLoginViewController.makeGlassBack()
    private let idField = OLField(label: "아이디", placeholder: "아이디", secure: false)
    private let pwField = OLField(label: "비밀번호", placeholder: "비밀번호", secure: true)
    private let errorRow = UIStackView()
    private let errorLabel = UILabel()
    private let submit = OLSubmitButton(title: "로그인")
    private let bioButton = UIButton(type: .system)
    private let appleButton = UIButton(type: .system)
    private let kakaoButton = UIButton(type: .system)
    private let altRow = UIStackView()
    private let links = UIButton(type: .system)
    private let mini = UIStackView()
    private var form: UIStackView!
    private var miniBottom: NSLayoutConstraint!
    private var rising: [UIView] = []
    private var didIntro = false
    private var didAutoFace = false
    private weak var savedPopDelegate: UIGestureRecognizerDelegate?
    private var loading = false {
        didSet {
            submit.setLoading(loading, title: loading ? "로그인 중..." : "로그인")
            [bioButton, appleButton, kakaoButton].forEach { $0.isEnabled = !loading }
        }
    }

    /// 회원가입 화면에서 신청한 아이디를 채워 넣을 때
    var prefillId: String?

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

        logo.tintColor = Palette.logo
        logo.contentMode = .scaleAspectFit
        logo.accessibilityLabel = "제이씨랩"
        back.accessibilityLabel = "뒤로"
        back.addTarget(self, action: #selector(goBack), for: .touchUpInside)

        // 아이디 · 비밀번호
        idField.textField.textContentType = .username
        idField.textField.keyboardType = .asciiCapable
        idField.textField.returnKeyType = .next
        idField.textField.delegate = self
        idField.textField.text = prefillId ?? UserDefaults.standard.string(forKey: Self.lastIdKey)
        idField.refresh()
        pwField.textField.textContentType = .password
        pwField.textField.returnKeyType = .go
        pwField.textField.delegate = self
        [idField, pwField].forEach { $0.textField.addTarget(self, action: #selector(textChanged), for: .editingChanged) }

        // 오류 줄(원라인 .ol-login__error — 빨간 점 + 14)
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

        // 보조 한 줄: [생체 로그인(약한 단추 · 남는 폭)] [Apple] [카카오]
        var bio = UIButton.Configuration.filled()
        bio.baseBackgroundColor = Palette.weak
        bio.baseForegroundColor = Palette.weakText
        bio.image = UIImage(systemName: BiometricLogin.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .medium))
        bio.imagePadding = 8
        bio.attributedTitle = AttributedString("생체 로그인", attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 17, weight: OLFont.w560), .kern: -0.19]))
        bio.cornerStyle = .fixed
        bio.background.cornerRadius = 17
        bioButton.configuration = bio
        bioButton.accessibilityLabel = "\(BiometricLogin.name)로 로그인"
        bioButton.addTarget(self, action: #selector(bioTapped), for: .touchUpInside)

        appleButton.configuration = Self.squareConfig(background: .black, foreground: .white,
                                                      image: UIImage(systemName: "apple.logo", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)))
        appleButton.accessibilityLabel = "Apple로 로그인"
        appleButton.addTarget(self, action: #selector(appleTapped), for: .touchUpInside)
        kakaoButton.configuration = Self.squareConfig(background: Palette.kakao, foreground: UIColor(white: 0, alpha: 0.85), image: KakaoSymbol.image(size: 22))
        kakaoButton.accessibilityLabel = "카카오로 로그인"
        kakaoButton.addTarget(self, action: #selector(kakaoTapped), for: .touchUpInside)

        altRow.axis = .horizontal
        altRow.spacing = 8
        altRow.addArrangedSubview(bioButton)
        altRow.addArrangedSubview(appleButton)
        altRow.addArrangedSubview(kakaoButton)
        altRow.heightAnchor.constraint(equalToConstant: 48).isActive = true
        squareWidths = [appleButton.widthAnchor.constraint(equalToConstant: 48), kakaoButton.widthAnchor.constraint(equalToConstant: 48)]
        bioButton.setContentHuggingPriority(.defaultLow, for: .horizontal)
        layoutAltRow()

        // "계정이 없으신가요? 회원가입"(원라인 .ol-login__signup)
        let line = NSMutableAttributedString(string: "계정이 없으신가요? ", attributes: [
            .font: UIFont.systemFont(ofSize: 15), .foregroundColor: Palette.gray, .kern: -0.16,
        ])
        line.append(NSAttributedString(string: "회원가입", attributes: [
            .font: UIFont.systemFont(ofSize: 15, weight: OLFont.w560), .foregroundColor: Palette.blue, .kern: -0.16,
        ]))
        links.setAttributedTitle(line, for: .normal)
        links.addTarget(self, action: #selector(openSignup), for: .touchUpInside)

        // 맨 아래: 개인정보 · 문의하기
        let privacy = MiniLinkButton(title: "개인정보", image: "LoginShield")
        privacy.addTarget(self, action: #selector(openPrivacy), for: .touchUpInside)
        let contact = MiniLinkButton(title: "문의하기", image: "LoginChat")
        contact.addTarget(self, action: #selector(openContact), for: .touchUpInside)
        [privacy, contact].forEach { mini.addArrangedSubview($0) }
        mini.alignment = .center
        mini.spacing = 4

        let form = UIStackView(arrangedSubviews: [idField, pwField, errorRow, submit, altRow, links])
        form.axis = .vertical
        form.setCustomSpacing(12, after: idField)
        form.setCustomSpacing(16, after: pwField)
        form.setCustomSpacing(16, after: errorRow)
        form.setCustomSpacing(8, after: submit)
        form.setCustomSpacing(14, after: altRow)
        self.form = form

        [hero, logo, back, form, mini].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview($0)
        }

        let fill = content.heightAnchor.constraint(equalTo: view.heightAnchor)
        fill.priority = .defaultLow
        let formWidth = form.widthAnchor.constraint(equalTo: content.widthAnchor, constant: -48)
        formWidth.priority = .defaultHigh
        let heroHeight = hero.heightAnchor.constraint(equalTo: view.heightAnchor, multiplier: 0.42)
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

            form.topAnchor.constraint(equalTo: hero.bottomAnchor, constant: 24),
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
        rising = [idField, pwField, submit, altRow, links, mini]
        hero.alpha = 0
        logo.alpha = 0
        rising.forEach { $0.alpha = 0; $0.transform = CGAffineTransform(translationX: 0, y: 18) }
        back.alpha = 0
        back.transform = CGAffineTransform(translationX: 0, y: 10).scaledBy(x: 0.86, y: 0.86)
    }

    private static let lastIdKey = "JaicyLabAdminLastId"
    private var squareWidths: [NSLayoutConstraint] = []

    /// 생체 인증이 있으면 [생체 로그인(남는 폭) | Apple 48 | 카카오 48], 없으면 [Apple | 카카오] 반씩 + 글(원라인: 생체가 없으면 QR 이 한 줄을 다 씀)
    private func layoutAltRow() {
        let bio = BiometricLogin.isAvailable
        bioButton.isHidden = !bio
        squareWidths.forEach { $0.isActive = bio }
        altRow.distribution = bio ? .fill : .fillEqually
        let font = UIFont.systemFont(ofSize: 17, weight: OLFont.w560)
        appleButton.configuration?.attributedTitle = bio ? nil : AttributedString("Apple", attributes: AttributeContainer([.font: font]))
        kakaoButton.configuration?.attributedTitle = bio ? nil : AttributedString("카카오", attributes: AttributeContainer([.font: font]))
        appleButton.configuration?.imagePadding = 6
        kakaoButton.configuration?.imagePadding = 6
    }

    private static func squareConfig(background: UIColor, foreground: UIColor, image: UIImage?) -> UIButton.Configuration {
        var c = UIButton.Configuration.filled()
        c.baseBackgroundColor = background
        c.baseForegroundColor = foreground
        c.image = image
        c.cornerStyle = .fixed
        c.background.cornerRadius = 17
        c.contentInsets = .zero
        return c
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        miniBottom.constant = -(8 + view.safeAreaInsets.bottom)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        hero.play()
        layoutAltRow()
        if let prefillId {
            idField.textField.text = prefillId
            idField.refresh()
            self.prefillId = nil
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // 머리를 숨겨도 왼쪽 끝 밀어서 뒤로 가기가 되게
        if let pop = navigationController?.interactivePopGestureRecognizer {
            savedPopDelegate = pop.delegate
            pop.delegate = self
        }
        intro()
        // 생체 로그인을 켜 뒀으면 화면이 뜨자마자 한 번 얼굴을 확인한다(취소하면 아이디·비밀번호로)
        if BiometricLogin.isEnabled, !didAutoFace {
            didAutoFace = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let self, self.viewIfLoaded?.window != nil, self.presentedViewController == nil else { return }
                self.faceLogin()
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.interactivePopGestureRecognizer?.delegate = savedPopDelegate
        if navigationController?.topViewController is AdminSignupViewController == false {
            navigationController?.setNavigationBarHidden(false, animated: animated)
        }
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

    @objc private func openContact() {
        let tabs = tabBarController as? MainTabBarController
        navigationController?.popToRootViewController(animated: false)
        tabs?.select(.contact)
    }

    @objc private func openPrivacy() {
        navigationController?.pushViewController(WebTabViewController(path: "/privacy", title: "개인정보처리방침", kind: .pushed), animated: true)
    }

    @objc private func openSignup() {
        view.endEditing(true)
        let signup = AdminSignupViewController()
        signup.onApplied = { [weak self] loginId in self?.prefillId = loginId }
        navigationController?.pushViewController(signup, animated: true)
    }

    @objc private func textChanged() {
        if !errorRow.isHidden { setError(nil) }
    }

    @objc private func keyboardWillShow() {
        // 자판 위로 로그인 단추와 보조 줄이 보이게 올린다
        DispatchQueue.main.async {
            self.view.layoutIfNeeded()
            let target = self.altRow.convert(self.altRow.bounds, to: self.scroll).insetBy(dx: 0, dy: -12)
            self.scroll.scrollRectToVisible(target, animated: true)
        }
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField === idField.textField {
            pwField.textField.becomeFirstResponder()
        } else {
            submitTapped()
        }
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
        return !(hit is UIControl || hit.isDescendant(of: idField) || hit.isDescendant(of: pwField))
    }

    private func setError(_ message: String?) {
        errorLabel.text = message
        form.setCustomSpacing(message == nil ? 16 : 12, after: pwField)
        UIView.animate(withDuration: 0.2) {
            self.errorRow.isHidden = message == nil
            self.errorRow.alpha = message == nil ? 0 : 1
            self.view.layoutIfNeeded()
        }
    }

    // MARK: 아이디·비밀번호

    @objc private func submitTapped() {
        guard !loading else { return }
        let id = idField.textField.text?.trimmingCharacters(in: .whitespaces) ?? ""
        let password = pwField.textField.text?.trimmingCharacters(in: .whitespaces) ?? ""
        guard !id.isEmpty else {
            setError("아이디를 입력해 주세요.")
            idField.textField.becomeFirstResponder()
            return
        }
        guard !password.isEmpty else {
            setError("비밀번호를 입력해 주세요.")
            pwField.textField.becomeFirstResponder()
            return
        }
        setError(nil)
        loading = true
        Task {
            do {
                let name = try await AdminSession.login(id: id, password: password)
                UserDefaults.standard.set(id, forKey: Self.lastIdKey)
                view.endEditing(true)
                offerBiometric(id: id, password: password) { [weak self] in self?.succeed(name) }
            } catch {
                fail(error)
            }
        }
    }

    // MARK: 생체 로그인

    @objc private func bioTapped() {
        guard BiometricLogin.isEnabled else {
            OLPopup.alert("\(BiometricLogin.name)로 로그인",
                          message: "아이디·비밀번호로 한 번 로그인하면 다음부터 \(BiometricLogin.name)로 바로 로그인할 수 있어요.", from: self)
            return
        }
        faceLogin()
    }

    /// 얼굴 확인 → 키체인 아이디·비밀번호 → 같은 로그인 API
    private func faceLogin() {
        guard !loading else { return }
        view.endEditing(true)
        setError(nil)
        Task {
            let credential: BiometricLogin.Credential
            do {
                credential = try await BiometricLogin.unlock()
            } catch BiometricLogin.Failure.cancelled {
                return
            } catch {
                setError(error.localizedDescription)
                return
            }
            loading = true
            do {
                let name = try await AdminSession.login(id: credential.id, password: credential.password)
                succeed(name)
            } catch {
                if (error as? APIError)?.status == 401 {
                    // 비밀번호가 바뀌었다 → 보관한 것을 지우고, 새로 로그인하면 다시 켤지 묻는다
                    BiometricLogin.turnOff()
                    BiometricLogin.asked = false
                    fail(APIError.http(401, "비밀번호가 바뀌었어요. 아이디·비밀번호로 다시 로그인해 주세요."))
                    pwField.textField.becomeFirstResponder()
                } else {
                    fail(error)
                }
            }
        }
    }

    /// 아이디 로그인 성공 뒤: 생체 로그인을 켜 뒀으면 새 값으로 조용히 바꿔 넣고, 아직 안 물었으면 한 번 묻는다
    private func offerBiometric(id: String, password: String, then next: @escaping () -> Void) {
        if BiometricLogin.isEnabled {
            BiometricLogin.save(id: id, password: password)
            next()
            return
        }
        guard BiometricLogin.isAvailable, !BiometricLogin.asked else { next(); return }
        BiometricLogin.asked = true
        OLPopup.confirm("다음부터 \(BiometricLogin.name)로 로그인할까요?",
                        message: "아이디·비밀번호는 이 기기에만 잠가 두고, 얼굴을 확인해야만 꺼내 써요. 마이페이지에서 언제든 끌 수 있어요.",
                        confirm: "사용하기", cancel: "나중에", from: self, onCancel: next) {
            BiometricLogin.save(id: id, password: password)
            next()
        }
    }

    // MARK: Apple · 카카오

    @objc private func appleTapped() {
        social { window in try await AuthManager.shared.signInWithApple(from: window) }
    }

    @objc private func kakaoTapped() {
        social { window in try await AuthManager.shared.signInWithKakao(from: window) }
    }

    /// 고객 로그인(Apple·카카오)으로 회원 토큰 → 팀원 세션. 처음이면 승인 대기 신청이 만들어진다.
    private func social(_ signIn: @escaping (UIWindow?) async throws -> Void) {
        guard !loading else { return }
        view.endEditing(true)
        setError(nil)
        Task {
            do {
                try await signIn(view.window)
                guard let token = AuthManager.token else { throw APIError.http(0, "로그인 정보를 받지 못했어요.") }
                loading = true
                let name = try await AdminSession.social(memberToken: token)
                succeed(name)
            } catch is CancellationError {
                loading = false
            } catch let error as ASAuthorizationError where error.code == .canceled {
                loading = false
            } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
                loading = false
            } catch {
                fail(error)
            }
        }
    }

    // MARK: 결과

    private func succeed(_ name: String) {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        view.endEditing(true)
        AdminPush.didLogin()
        showWelcome(name)
    }

    private func fail(_ error: Error) {
        loading = false
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        if let pending = error as? AdminSession.PendingApproval {
            OLPopup.alert("승인을 기다리고 있어요", message: pending.message, from: self)
            return
        }
        setError((error as? LocalizedError)?.errorDescription ?? "로그인하지 못했어요. 잠시 후 다시 시도해 주세요.")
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

/// 흰 바탕 · 모서리 17 · 1px 옅은 테두리, 초점이면 파란 2px. 값이 있거나 초점이면 테두리를 끊고 라벨이 올라앉는다.
/// 테두리는 CALayer.border 대신 맨 아래 CAShapeLayer 로 그린다 — layer.border 는 하위 뷰 위에 그려져 라벨을 가로질렀다.
final class OLField: UIView {
    let textField = UITextField()
    private let ring = CAShapeLayer()
    private let label = OLFloatLabel()
    private let eye = UIButton(type: .system)
    private let secure: Bool
    private var editingNow = false
    private var ringWidth: CGFloat = 1

    init(label text: String, placeholder: String, secure: Bool) {
        self.secure = secure
        super.init(frame: .zero)
        backgroundColor = .white
        layer.cornerRadius = 17
        layer.cornerCurve = .continuous
        ring.fillColor = UIColor.clear.cgColor
        ring.strokeColor = AdminLoginViewController.Palette.ring.cgColor
        ring.lineWidth = 1
        layer.addSublayer(ring)

        textField.font = .systemFont(ofSize: 17)
        textField.textColor = AdminLoginViewController.Palette.ink
        textField.tintColor = AdminLoginViewController.Palette.blue
        textField.defaultTextAttributes[.kern] = -0.19
        textField.isSecureTextEntry = secure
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
        eye.setImage(UIImage(named: "LoginEye"), for: .normal)
        eye.accessibilityLabel = "비밀번호 보기"
        eye.addTarget(self, action: #selector(toggleSecure), for: .touchUpInside)
        eye.isHidden = !secure

        [textField, eye, label].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            addSubview($0)
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 48),
            textField.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            textField.trailingAnchor.constraint(equalTo: secure ? eye.leadingAnchor : trailingAnchor, constant: secure ? 0 : -16),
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

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ring.frame = bounds
        ring.path = ringPath(width: ringWidth)
        CATransaction.commit()
    }

    private func ringPath(width: CGFloat) -> CGPath {
        UIBezierPath(roundedRect: bounds.insetBy(dx: width / 2, dy: width / 2), cornerRadius: 17 - width / 2).cgPath
    }

    @objc private func focus() { textField.becomeFirstResponder() }
    @objc private func began() { editingNow = true; refresh() }
    @objc private func ended() { editingNow = false; refresh() }
    @objc private func changed() { refresh() }

    @objc private func toggleSecure() {
        textField.isSecureTextEntry.toggle()
        eye.setImage(UIImage(named: textField.isSecureTextEntry ? "LoginEye" : "LoginEyeOff"), for: .normal)
        eye.accessibilityLabel = textField.isSecureTextEntry ? "비밀번호 보기" : "비밀번호 가리기"
        if let text = textField.text, textField.isFirstResponder {
            textField.text = nil
            textField.insertText(text)
        }
    }

    func refresh() {
        let up = editingNow || !(textField.text ?? "").isEmpty
        let color = (editingNow ? AdminLoginViewController.Palette.blue : AdminLoginViewController.Palette.ring).cgColor
        let width: CGFloat = editingNow ? 2 : 1
        let path = ringPath(width: width)
        let anim = CAAnimationGroup()
        let c = CABasicAnimation(keyPath: "strokeColor"); c.fromValue = ring.strokeColor; c.toValue = color
        let w = CABasicAnimation(keyPath: "lineWidth"); w.fromValue = ring.lineWidth; w.toValue = width
        let p = CABasicAnimation(keyPath: "path"); p.fromValue = ring.path; p.toValue = path
        anim.animations = [c, w, p]
        anim.duration = 0.2
        ring.add(anim, forKey: "ring")
        ringWidth = width
        ring.strokeColor = color
        ring.lineWidth = width
        ring.path = path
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

// MARK: - 유리 뒤로 · 작은 링크 · 카카오 기호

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
        config.image = UIImage(named: "LoginBack")?.withRenderingMode(.alwaysTemplate)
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

/// 원라인 .ol-login-mini__link: 회색 작은 아이콘 + 13pt 글, 누르면 옅은 회색 바탕
final class MiniLinkButton: UIButton {
    init(title: String, image: String) {
        super.init(frame: .zero)
        var config = UIButton.Configuration.plain()
        config.image = UIImage(named: image)?.withRenderingMode(.alwaysTemplate).resized(to: 14)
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

extension UIImage {
    /// 정사각 크기로 다시 그린 템플릿(아이콘 칸 크기 맞춤)
    func resized(to side: CGFloat) -> UIImage {
        let r = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        return r.image { _ in draw(in: CGRect(x: 0, y: 0, width: side, height: side)) }.withRenderingMode(renderingMode)
    }
}

/// 카카오 로그인 기호(말풍선) — 카카오 디자인 가이드: 노랑 #FEE500 바탕 위 검정 85% 말풍선
enum KakaoSymbol {
    static func image(size: CGFloat) -> UIImage {
        let r = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return r.image { _ in
            let w = size, h = size
            let bubble = UIBezierPath(ovalIn: CGRect(x: 0, y: h * 0.08, width: w, height: h * 0.74))
            let tail = UIBezierPath()
            tail.move(to: CGPoint(x: w * 0.27, y: h * 0.68))
            tail.addLine(to: CGPoint(x: w * 0.21, y: h * 0.94))
            tail.addLine(to: CGPoint(x: w * 0.45, y: h * 0.76))
            tail.close()
            bubble.append(tail)
            UIColor.black.setFill()
            bubble.fill()
        }.withRenderingMode(.alwaysTemplate)
    }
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
