import AuthenticationServices
import SafariServices
import UIKit

/// 마이 탭(네이티브). 로그인(카카오·Apple) / 관심 지원사업 / 문의 내역 / 바로가기 / 팀원 어드민 / 로그아웃·탈퇴.
final class MyViewController: UITableViewController, Reselectable {
    private enum Row {
        case login
        case profile(MemberInfo)
        case saved(SavedProgram)
        case savedEmpty
        case inquiry(InquiryItem)
        case inquiryEmpty
        case link(String, String, () -> Void)
        case signOut
        case delete
    }

    private struct Section {
        var title: String?
        var footer: String?
        var rows: [Row]
    }

    private var sections: [Section] = []
    private var saved: [SavedProgram] = []
    private var inquiries: [InquiryItem] = []
    private var busy = false

    init() {
        super.init(style: .insetGrouped)
        title = "마이"
        navigationItem.largeTitleDisplayMode = .always
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationController?.navigationBar.prefersLargeTitles = true
        tableView.backgroundColor = Site.background
        tableView.register(LoginCell.self, forCellReuseIdentifier: "login")
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        refreshControl = UIRefreshControl()
        refreshControl?.addTarget(self, action: #selector(pulled), for: .valueChanged)
        NotificationCenter.default.addObserver(self, selector: #selector(authChanged), name: .jlAuthChanged, object: nil)
        rebuild()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.navigationBar.overrideUserInterfaceStyle = .dark
        loadLists()
    }

    func reselect() {
        tableView.setContentOffset(CGPoint(x: 0, y: -tableView.adjustedContentInset.top), animated: true)
    }

    // MARK: 데이터

    @objc private func pulled() {
        Task {
            await AuthManager.shared.refresh()
            await fetchLists()
            refreshControl?.endRefreshing()
        }
    }

    @objc private func authChanged() {
        if !AuthManager.shared.isLoggedIn { saved = []; inquiries = [] }
        rebuild()
        loadLists()
    }

    private func loadLists() { Task { await fetchLists() } }

    private func fetchLists() async {
        guard AuthManager.shared.isLoggedIn else { return }
        async let s: SavedResponse? = try? API.request("/api/member/saved")
        async let i: InquiriesResponse? = try? API.request("/api/member/inquiries")
        let (savedRes, inquiryRes) = await (s, i)
        if let savedRes { saved = savedRes.items }
        if let inquiryRes { inquiries = inquiryRes.items }
        rebuild()
    }

    private func rebuild() {
        let auth = AuthManager.shared
        var out: [Section] = []
        if auth.isLoggedIn {
            if let member = auth.member { out.append(Section(title: nil, footer: nil, rows: [.profile(member)])) }
            out.append(Section(title: "관심 지원사업", footer: nil, rows: saved.isEmpty ? [.savedEmpty] : saved.map { .saved($0) }))
            out.append(Section(title: "문의 내역", footer: nil, rows: inquiries.isEmpty ? [.inquiryEmpty] : inquiries.map { .inquiry($0) }))
        } else {
            out.append(Section(title: nil, footer: "로그인하면 관심 지원사업을 저장하고, 보낸 문의를 다시 볼 수 있어요.", rows: [.login]))
        }
        out.append(Section(title: "바로가기", footer: nil, rows: [
            .link("자가견적 내 보기", "square.grid.3x3.square", { [weak self] in self?.tabs?.select(.estimate) }),
            .link("프로젝트 문의하기", "bubble.left.and.bubble.right", { [weak self] in self?.tabs?.select(.contact) }),
            .link("개발 가이드", "book", { [weak self] in self?.pushWeb("/guides", title: "개발 가이드") }),
            .link("개인정보처리방침", "hand.raised", { [weak self] in self?.pushWeb("/privacy", title: "개인정보처리방침") }),
        ]))
        out.append(Section(title: "팀원", footer: "제이씨랩 팀원 전용 어드민이에요. 팀 계정으로 로그인해요.", rows: [
            .link("팀원 어드민", "person.badge.key", { [weak self] in self?.openAdmin() }),
        ]))
        if auth.isLoggedIn {
            out.append(Section(title: nil, footer: versionText, rows: [.signOut, .delete]))
        } else if var last = out.popLast() {
            last.footer = (last.footer ?? "") + "\n\n" + versionText
            out.append(last)
        }
        sections = out
        tableView.reloadData()
    }

    private var versionText: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return "제이씨랩 \(v) (\(b))"
    }

    private var tabs: MainTabBarController? { tabBarController as? MainTabBarController }

    /// 이미 팀 계정으로 로그인돼 있으면 바로 어드민 탭바로, 아니면 어드민 로그인 화면을 띄운다
    /// (로그인이 끝나면 WebTabViewController 가 어드민 탭바로 바꾼다).
    private func openAdmin() {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            if (try? await AdminSession.me()) != nil {
                sceneDelegate?.enterAdmin()
            } else {
                navigationController?.pushViewController(WebTabViewController(path: "/admin", title: "팀 어드민", kind: .admin), animated: true)
            }
        }
    }

    private func pushWeb(_ path: String, title: String) {
        navigationController?.pushViewController(WebTabViewController(path: path, title: title, kind: .pushed), animated: true)
    }

    // MARK: 로그인·계정

    private func signIn(_ provider: String) {
        guard !busy else { return }
        busy = true
        let window = view.window
        Task {
            defer { busy = false }
            do {
                if provider == "apple" { try await AuthManager.shared.signInWithApple(from: window) }
                else { try await AuthManager.shared.signInWithKakao(from: window) }
            } catch is CancellationError {
            } catch let error as ASAuthorizationError where error.code == .canceled {
            } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            } catch {
                alert((error as? LocalizedError)?.errorDescription ?? "로그인하지 못했어요. 잠시 후 다시 시도해 주세요.")
            }
        }
    }

    private func confirmSignOut() {
        let sheet = UIAlertController(title: "로그아웃할까요?", message: nil, preferredStyle: .alert)
        sheet.addAction(UIAlertAction(title: "취소", style: .cancel))
        sheet.addAction(UIAlertAction(title: "로그아웃", style: .destructive) { _ in
            Task { await AuthManager.shared.signOut() }
        })
        present(sheet, animated: true)
    }

    private func confirmDelete() {
        let sheet = UIAlertController(
            title: "회원 탈퇴",
            message: "회원 정보와 관심 지원사업이 바로 삭제되고 되돌릴 수 없어요. 보낸 문의는 상담 기록으로 남지만 회원 계정과의 연결은 끊겨요.",
            preferredStyle: .alert)
        sheet.addAction(UIAlertAction(title: "취소", style: .cancel))
        sheet.addAction(UIAlertAction(title: "탈퇴하기", style: .destructive) { [weak self] _ in
            Task {
                do {
                    try await AuthManager.shared.deleteAccount()
                    self?.alert("탈퇴가 완료됐어요. 그동안 이용해 주셔서 감사합니다.")
                } catch {
                    self?.alert((error as? LocalizedError)?.errorDescription ?? "탈퇴하지 못했어요.")
                }
            }
        })
        present(sheet, animated: true)
    }

    private func alert(_ message: String) {
        let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "확인", style: .default))
        present(a, animated: true)
    }

    private func openProgram(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        let safari = SFSafariViewController(url: url)
        safari.preferredControlTintColor = .white
        safari.preferredBarTintColor = Site.background
        present(safari, animated: true)
    }

    // MARK: 표

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].rows.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { sections[section].title }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? { sections[section].footer }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let row = sections[indexPath.section].rows[indexPath.row]
        if case .login = row {
            let cell = tableView.dequeueReusableCell(withIdentifier: "login", for: indexPath) as! LoginCell
            cell.setKakaoVisible(AuthManager.shared.kakaoAvailable)
            cell.onKakao = { [weak self] in self?.signIn("kakao") }
            cell.onApple = { [weak self] in self?.signIn("apple") }
            return cell
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        var content = UIListContentConfiguration.subtitleCell()
        content.secondaryTextProperties.color = .secondaryLabel
        content.textProperties.numberOfLines = 2
        cell.accessoryType = .none
        cell.selectionStyle = .default
        switch row {
        case .login: break
        case .profile(let m):
            content = UIListContentConfiguration.subtitleCell()
            content.text = m.name.flatMap { $0.isEmpty ? nil : "\($0)님" } ?? "제이씨랩 회원님"
            content.textProperties.font = .systemFont(ofSize: 20, weight: .bold)
            content.secondaryText = ["\(m.providerLabel) 로그인", m.email].compactMap { $0 }.joined(separator: " · ")
            content.secondaryTextProperties.color = .secondaryLabel
            content.image = UIImage(systemName: "person.crop.circle.fill")
            content.imageProperties.tintColor = Site.brand
            content.imageProperties.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 40)
            content.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 14, leading: 0, bottom: 14, trailing: 0)
            cell.selectionStyle = .none
        case .saved(let p):
            content.text = p.title
            content.secondaryText = [DateText.dday(p.dday), p.org, DateText.period(p.startAt, p.endAt)].compactMap { $0 }.joined(separator: " · ")
            cell.accessoryType = .disclosureIndicator
        case .savedEmpty:
            content.text = "아직 저장한 지원사업이 없어요"
            content.secondaryText = "정부지원 탭에서 ♡ 를 눌러 모아 보세요"
            content.textProperties.color = .secondaryLabel
        case .inquiry(let q):
            content.text = [q.kind == "estimate" ? "견적 상담" : "프로젝트 문의", DateText.short(q.createdAt)].compactMap { $0 }.joined(separator: " · ")
            content.secondaryText = q.memo?.split(separator: "\n").first.map(String.init)
            content.secondaryTextProperties.numberOfLines = 2
            cell.selectionStyle = .none
        case .inquiryEmpty:
            content.text = "아직 보낸 문의가 없어요"
            content.secondaryText = "로그인한 채로 문의하면 여기에 남아요"
            content.textProperties.color = .secondaryLabel
        case .link(let title, let icon, _):
            content = UIListContentConfiguration.cell()
            content.text = title
            content.image = UIImage(systemName: icon)
            content.imageProperties.tintColor = .label
            cell.accessoryType = .disclosureIndicator
        case .signOut:
            content = UIListContentConfiguration.cell()
            content.text = "로그아웃"
        case .delete:
            content = UIListContentConfiguration.cell()
            content.text = "회원 탈퇴"
            content.textProperties.color = .systemRed
        }
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch sections[indexPath.section].rows[indexPath.row] {
        case .saved(let p): openProgram(p.url)
        case .savedEmpty: tabs?.select(.gov)
        case .inquiryEmpty: tabs?.select(.contact)
        case .link(_, _, let action): action()
        case .signOut: confirmSignOut()
        case .delete: confirmDelete()
        default: break
        }
    }

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard case .saved(let p) = sections[indexPath.section].rows[indexPath.row] else { return nil }
        let remove = UIContextualAction(style: .destructive, title: "삭제") { [weak self] _, _, done in
            Task {
                do {
                    try await AuthManager.shared.removeSaved(p.id)
                    self?.saved.removeAll { $0.id == p.id }
                    self?.rebuild()
                    done(true)
                } catch { done(false) }
            }
        }
        return UISwipeActionsConfiguration(actions: [remove])
    }
}

/// 로그아웃 상태의 로그인 칸 — 카카오(노란 단추) + Apple 공식 단추
final class LoginCell: UITableViewCell {
    var onKakao: (() -> Void)?
    var onApple: (() -> Void)?
    private let kakao = UIButton(type: .system)

    func setKakaoVisible(_ visible: Bool) { kakao.isHidden = !visible }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none

        let title = UILabel()
        title.text = "제이씨랩에 로그인"
        title.font = .systemFont(ofSize: 22, weight: .bold)
        let sub = UILabel()
        sub.text = "앱 개발 견적부터 정부지원사업까지 한 곳에서"
        sub.font = .systemFont(ofSize: 15)
        sub.textColor = .secondaryLabel
        sub.numberOfLines = 0

        kakao.configuration = Glass.bigButton(
            title: "카카오로 계속하기",
            image: UIImage(systemName: "message.fill"),
            background: UIColor(red: 0xFE / 255, green: 0xE5 / 255, blue: 0, alpha: 1),
            foreground: UIColor(white: 0, alpha: 0.85))
        kakao.isHidden = true
        kakao.addAction(UIAction { [weak self] _ in self?.onKakao?() }, for: .touchUpInside)

        let apple = ASAuthorizationAppleIDButton(type: .continue, style: .white)
        apple.cornerRadius = 16
        apple.addAction(UIAction { [weak self] _ in self?.onApple?() }, for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [title, sub, kakao, apple])
        stack.axis = .vertical
        stack.spacing = 10
        stack.setCustomSpacing(4, after: title)
        stack.setCustomSpacing(20, after: sub)
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 22),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -18),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -20),
            { let h = kakao.heightAnchor.constraint(equalToConstant: 54); h.priority = .init(999); return h }(),
            apple.heightAnchor.constraint(equalToConstant: 54),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}
