import UIKit

/// 팀원 회원가입(네이티브, 원라인 로그인과 같은 톤) — 이름·아이디·비밀번호로 신청하면 '승인 대기'로 저장되고,
/// 어드민 설정 › 팀원 승인에서 승인되면 그 아이디로 로그인할 수 있다.
final class AdminSignupViewController: UIViewController, UITextFieldDelegate, UIGestureRecognizerDelegate {
    private typealias Palette = AdminLoginViewController.Palette

    /// 신청 성공 → 로그인 화면 아이디 칸 채우기
    var onApplied: ((String) -> Void)?

    private let scroll = UIScrollView()
    private let back = AdminLoginViewController.makeGlassBack()
    private let nameField = OLField(label: "이름", placeholder: "이름(예: 홍길동)", secure: false)
    private let idField = OLField(label: "아이디", placeholder: "아이디(영문·숫자 4~20자)", secure: false)
    private let pwField = OLField(label: "비밀번호", placeholder: "비밀번호(8자 이상)", secure: true)
    private let pw2Field = OLField(label: "비밀번호 확인", placeholder: "비밀번호 확인", secure: true)
    private let errorRow = UIStackView()
    private let errorLabel = UILabel()
    private let submit = OLSubmitButton(title: "가입 신청")
    private var stack: UIStackView!
    private var loading = false { didSet { submit.setLoading(loading, title: loading ? "신청 중..." : "가입 신청") } }

    init() {
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var preferredStatusBarStyle: UIStatusBarStyle { .darkContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        overrideUserInterfaceStyle = .light

        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.keyboardDismissMode = .interactive
        scroll.alwaysBounceVertical = true
        view.addSubview(scroll)
        back.addTarget(self, action: #selector(goBack), for: .touchUpInside)
        back.accessibilityLabel = "뒤로"
        view.addSubview(back)

        let title = UILabel()
        title.text = "팀원 회원가입"
        title.font = .systemFont(ofSize: 26, weight: .bold)
        title.textColor = Palette.strong
        let sub = UILabel()
        sub.text = "신청하면 관리자가 확인한 뒤 승인해요.\n승인되면 이 아이디로 팀 어드민에 로그인할 수 있어요."
        sub.font = .systemFont(ofSize: 15)
        sub.textColor = Palette.gray
        sub.numberOfLines = 0

        nameField.textField.textContentType = .name
        idField.textField.textContentType = .username
        idField.textField.keyboardType = .asciiCapable
        pwField.textField.textContentType = .newPassword
        pw2Field.textField.textContentType = .newPassword
        let fields = [nameField, idField, pwField, pw2Field]
        for (i, f) in fields.enumerated() {
            f.textField.delegate = self
            f.textField.returnKeyType = i == fields.count - 1 ? .go : .next
            f.textField.addTarget(self, action: #selector(textChanged), for: .editingChanged)
        }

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

        submit.addTarget(self, action: #selector(submitTapped), for: .touchUpInside)

        stack = UIStackView(arrangedSubviews: [title, sub, nameField, idField, pwField, pw2Field, errorRow, submit])
        stack.axis = .vertical
        stack.spacing = 12
        stack.setCustomSpacing(8, after: title)
        stack.setCustomSpacing(32, after: sub)
        stack.setCustomSpacing(16, after: pw2Field)
        stack.setCustomSpacing(16, after: errorRow)
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        let width = stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32)
        width.priority = .defaultHigh
        NSLayoutConstraint.activate([
            back.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            back.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            scroll.topAnchor.constraint(equalTo: back.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.centerXAnchor.constraint(equalTo: scroll.frameLayoutGuide.centerXAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 460),
            width,
        ])

        let tap = UITapGestureRecognizer(target: self, action: #selector(endEditing))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        view.addGestureRecognizer(tap)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if (nameField.textField.text ?? "").isEmpty { nameField.textField.becomeFirstResponder() }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let hit = touch.view else { return true }
        return !(hit is UIControl || [nameField, idField, pwField, pw2Field].contains { hit.isDescendant(of: $0) })
    }

    @objc private func endEditing() { view.endEditing(true) }
    @objc private func goBack() { navigationController?.popViewController(animated: true) }
    @objc private func textChanged() { if !errorRow.isHidden { setError(nil) } }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        let fields = [nameField, idField, pwField, pw2Field]
        if let i = fields.firstIndex(where: { $0.textField === textField }), i < fields.count - 1 {
            fields[i + 1].textField.becomeFirstResponder()
        } else {
            submitTapped()
        }
        return false
    }

    private func setError(_ message: String?) {
        errorLabel.text = message
        UIView.animate(withDuration: 0.2) {
            self.errorRow.isHidden = message == nil
            self.view.layoutIfNeeded()
        }
    }

    @objc private func submitTapped() {
        guard !loading else { return }
        let name = nameField.textField.text?.trimmingCharacters(in: .whitespaces) ?? ""
        let loginId = idField.textField.text?.trimmingCharacters(in: .whitespaces) ?? ""
        let pw = pwField.textField.text ?? ""
        let pw2 = pw2Field.textField.text ?? ""
        if name.isEmpty { setError("이름을 입력해 주세요."); nameField.textField.becomeFirstResponder(); return }
        if loginId.range(of: "^[A-Za-z0-9][A-Za-z0-9._-]{3,19}$", options: .regularExpression) == nil {
            setError("아이디는 영문·숫자 4~20자로 만들어 주세요."); idField.textField.becomeFirstResponder(); return
        }
        if pw.count < 8 { setError("비밀번호는 8자 이상으로 만들어 주세요."); pwField.textField.becomeFirstResponder(); return }
        if pw != pw2 { setError("비밀번호가 서로 달라요."); pw2Field.textField.becomeFirstResponder(); return }
        setError(nil)
        view.endEditing(true)
        loading = true
        Task {
            do {
                try await AdminSession.signUp(loginId: loginId, password: pw, name: name)
                loading = false
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                OLPopup.alert("가입 신청을 보냈어요", message: "관리자가 승인하면 \(loginId)(으)로 로그인할 수 있어요.", from: self) { [weak self] in
                    self?.onApplied?(loginId)
                    self?.navigationController?.popViewController(animated: true)
                }
            } catch {
                loading = false
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                setError((error as? LocalizedError)?.errorDescription ?? "가입 신청을 하지 못했어요.")
            }
        }
    }
}
