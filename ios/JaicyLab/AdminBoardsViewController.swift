import UIKit

// 팀 어드민 계정(/admin/clients) · 메모(/admin/phrases) · 견적함(/admin/quotes) 네이티브판.

// MARK: - 계정

private struct AdmAccount {
    let id: Int
    let clientId: Int
    let category: String
    let label: String
    let username: String?
    let password: String

    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0
        clientId = j["client_id"].int ?? 0
        category = j["category"].text ?? "etc"
        label = j["label"].text ?? "기타"
        username = j["username"].text
        password = j["password"].str
    }
}

private struct AdmClient {
    let id: Int
    let name: String
    let accounts: [AdmAccount]

    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0
        name = j["name"].str
        accounts = j["accounts"].array.map(AdmAccount.init)
    }
}

private struct AdmAccountCategory {
    let key: String
    let label: String
    init(_ j: AdmJSON) {
        key = j["key"].str
        label = j["label"].str
    }
}

final class AdminClientsViewController: AdmTableController, UISearchResultsUpdating {
    private var clients: [AdmClient] = []
    private var categories: [AdmAccountCategory] = []
    private var query = ""
    private var revealed = Set<Int>()

    private var shown: [AdmClient] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return clients }
        return clients.filter { c in
            c.name.lowercased().contains(q) || c.accounts.contains { ($0.username ?? "").lowercased().contains(q) || $0.label.lowercased().contains(q) }
        }
    }

    init() {
        super.init(title: "계정")
        navigationItem.largeTitleDisplayMode = .always
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationController?.navigationBar.prefersLargeTitles = true
        tableView.register(AdmAccountCell.self, forCellReuseIdentifier: AdmAccountCell.id)
        tableView.register(UITableViewHeaderFooterView.self, forHeaderFooterViewReuseIdentifier: "client")
        navigationItem.rightBarButtonItem = AdmTheme.iconButton("AdmPlus", label: "클라이언트 추가", target: self, action: #selector(addClient))
        let search = UISearchController(searchResultsController: nil)
        search.searchResultsUpdater = self
        search.obscuresBackgroundDuringPresentation = false
        search.searchBar.placeholder = "클라이언트·아이디 검색"
        search.searchBar.searchTextField.backgroundColor = AdmTheme.surface
        search.searchBar.searchTextField.textColor = AdmTheme.ink
        search.searchBar.tintColor = AdmTheme.brand
        navigationItem.searchController = search
        navigationItem.hidesSearchBarWhenScrolling = true
    }

    override func reload() async throws {
        let json = try await AdmAPI.call("GET", "clients")
        clients = json["clients"].array.map(AdmClient.init)
        categories = json["categories"].array.map(AdmAccountCategory.init)
        applyEmpty()
        tableView.reloadData()
    }

    func updateSearchResults(for searchController: UISearchController) {
        query = searchController.searchBar.text ?? ""
        applyEmpty()
        tableView.reloadData()
    }

    private func applyEmpty() {
        if clients.isEmpty { showEmpty("아직 클라이언트가 없어요.\n오른쪽 위 + 로 추가해 보세요.") }
        else if shown.isEmpty { showEmpty("검색 결과가 없어요.") }
        else { showEmpty(nil) }
    }

    private func label(for key: String) -> String {
        categories.first { $0.key == key }?.label ?? key
    }

    // MARK: 동작

    @objc private func addClient() {
        OLPopup.prompt("클라이언트 추가", message: nil, fields: [OLPopup.Field("이름 (예: 아이언치과)")], confirm: "추가", cancel: "취소", from: self, onCancel: nil) { [weak self] values in
            let name = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            self?.admRun("추가했어요", { try await AdmAPI.call("POST", "clients", body: ["name": name]) }, then: { self?.refresh(silent: true) })
        }
    }

    private func clientMenu(_ c: AdmClient) {
        OLPopup.menu(c.name, message: "계정 \(c.accounts.count)개", items: [
            OLPopup.MenuItem("계정 추가", symbol: "plus") { [weak self] in self?.addAccount(to: c) },
            OLPopup.MenuItem("이름 바꾸기", symbol: "pencil") { [weak self] in
                OLPopup.prompt("이름 바꾸기", message: nil, fields: [OLPopup.Field("이름", text: c.name)], confirm: "저장", cancel: "취소", from: self, onCancel: nil) { values in
                    let name = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    guard !name.isEmpty else { return }
                    self?.admRun(nil, { try await AdmAPI.call("PATCH", "clients/\(c.id)", body: ["name": name]) }, then: { self?.refresh(silent: true) })
                }
            },
            OLPopup.MenuItem("클라이언트 삭제", symbol: "trash", destructive: true) { [weak self] in
                self?.admConfirmDelete("\(c.name)을(를) 지울까요?", message: "안의 계정 \(c.accounts.count)개도 같이 지워져요. 되돌릴 수 없어요.") {
                    self?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "clients/\(c.id)") }, then: { self?.refresh(silent: true) })
                }
            },
        ], cancel: "닫기", from: self)
    }

    private func chooseCategory(title: String, current: String?, then: @escaping (String) -> Void) {
        let items = categories.map { cat in
            OLPopup.MenuItem(cat.label + (cat.key == current ? " ✓" : "")) { then(cat.key) }
        }
        guard !items.isEmpty else { return then("etc") }
        OLPopup.menu(title, message: "계정 종류를 골라 주세요.", items: items, cancel: "취소", from: self)
    }

    private func addAccount(to c: AdmClient) {
        chooseCategory(title: "\(c.name) · 계정 추가", current: nil) { [weak self] key in
            guard let self else { return }
            OLPopup.prompt(self.label(for: key), message: c.name, fields: [
                OLPopup.Field("아이디", contentType: .username),
                OLPopup.Field("비밀번호", secure: true, contentType: .password),
            ], confirm: "추가", cancel: "취소", from: self, onCancel: nil) { values in
                let body: [String: Any] = ["category": key, "username": values.first ?? "", "password": values.count > 1 ? values[1] : ""]
                self.admRun("추가했어요", { try await AdmAPI.call("POST", "clients/\(c.id)/accounts", body: body) }, then: { self.refresh(silent: true) })
            }
        }
    }

    private func accountMenu(_ a: AdmAccount) {
        var items: [OLPopup.MenuItem] = []
        if let user = a.username {
            items.append(OLPopup.MenuItem("아이디 복사", symbol: "doc.on.doc") {
                UIPasteboard.general.string = user
                OLToast.show("아이디를 복사했어요", kind: .success)
            })
        }
        if !a.password.isEmpty {
            items.append(OLPopup.MenuItem("비밀번호 복사", symbol: "key") {
                UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: a.password]], options: [.expirationDate: Date().addingTimeInterval(120)])
                OLToast.show("비밀번호를 복사했어요", kind: .success, description: "2분 뒤 클립보드에서 지워져요.")
            })
            let shown = revealed.contains(a.id)
            items.append(OLPopup.MenuItem(shown ? "비밀번호 가리기" : "비밀번호 보기", symbol: shown ? "eye.slash" : "eye") { [weak self] in
                self?.toggleReveal(a.id)
            })
        }
        items.append(OLPopup.MenuItem("고치기", symbol: "pencil") { [weak self] in self?.editAccount(a) })
        items.append(OLPopup.MenuItem("계정 삭제", symbol: "trash", destructive: true) { [weak self] in
            self?.admConfirmDelete("계정을 지울까요?", message: [a.label, a.username].compactMap { $0 }.joined(separator: " · ")) {
                self?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "accounts/\(a.id)") }, then: { self?.refresh(silent: true) })
            }
        })
        OLPopup.menu(a.label, message: a.username, items: items, cancel: "닫기", from: self)
    }

    private func toggleReveal(_ id: Int) {
        if revealed.contains(id) { revealed.remove(id) } else { revealed.insert(id) }
        tableView.reloadData()
    }

    private func editAccount(_ a: AdmAccount) {
        chooseCategory(title: "계정 종류", current: a.category) { [weak self] key in
            guard let self else { return }
            OLPopup.prompt(self.label(for: key), message: "비밀번호를 비우면 지워져요.", fields: [
                OLPopup.Field("아이디", text: a.username, contentType: .username),
                OLPopup.Field("비밀번호", text: a.password, secure: true, contentType: .password),
            ], confirm: "저장", cancel: "취소", from: self, onCancel: nil) { values in
                let body: [String: Any] = ["category": key, "username": values.first ?? "", "password": values.count > 1 ? values[1] : ""]
                self.admRun("저장했어요", { try await AdmAPI.call("PATCH", "accounts/\(a.id)", body: body) }, then: { self.refresh(silent: true) })
            }
        }
    }

    // MARK: 표

    override func numberOfSections(in tableView: UITableView) -> Int { shown.count }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { shown[section].accounts.count + 1 }

    override func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let c = shown[section]
        let header = tableView.dequeueReusableHeaderFooterView(withIdentifier: "client") ?? UITableViewHeaderFooterView(reuseIdentifier: "client")
        header.contentView.subviews.forEach { $0.removeFromSuperview() }
        var config = UIButton.Configuration.plain()
        config.title = c.name
        config.image = AdmTheme.icon("AdmBuilding")
        config.imagePadding = 8
        config.baseForegroundColor = AdmTheme.ink
        config.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attrs in
            var a = attrs
            a.font = AdmType.headline
            return a
        }
        config.preferredSymbolConfigurationForImage = nil
        let title = UIButton(configuration: config)
        title.contentHorizontalAlignment = .leading
        title.addAction(UIAction { [weak self] _ in self?.clientMenu(c) }, for: .touchUpInside)
        var more = UIButton.Configuration.plain()
        more.image = AdmTheme.icon("AdmDots")
        more.baseForegroundColor = AdmTheme.inkMuted
        let dots = UIButton(configuration: more)
        dots.accessibilityLabel = "\(c.name) 메뉴"
        dots.addAction(UIAction { [weak self] _ in self?.clientMenu(c) }, for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [title, dots])
        stack.axis = .horizontal
        stack.translatesAutoresizingMaskIntoConstraints = false
        header.contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: header.contentView.topAnchor, constant: section == 0 ? 4 : AdmMetric.sectionGap - 6),
            stack.bottomAnchor.constraint(equalTo: header.contentView.bottomAnchor, constant: 0),
            stack.leadingAnchor.constraint(equalTo: header.contentView.leadingAnchor, constant: AdmMetric.side + 4),
            stack.trailingAnchor.constraint(equalTo: header.contentView.trailingAnchor, constant: -(AdmMetric.side + 4)),
        ])
        return header
    }

    override func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat { UITableView.automaticDimension }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let c = shown[indexPath.section]
        guard indexPath.row < c.accounts.count else { return actionCell(indexPath, "계정 추가") }
        let a = c.accounts[indexPath.row]
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmAccountCell.id, for: indexPath)) as! AdmAccountCell
        cell.configure(label: label(for: a.category), username: a.username, password: a.password, revealed: revealed.contains(a.id))
        cell.onEye = { [weak self] in self?.toggleReveal(a.id) }
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let c = shown[indexPath.section]
        if indexPath.row < c.accounts.count { accountMenu(c.accounts[indexPath.row]) } else { addAccount(to: c) }
    }

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let c = shown[indexPath.section]
        guard indexPath.row < c.accounts.count else { return nil }
        let a = c.accounts[indexPath.row]
        let delete = UIContextualAction(style: .destructive, title: "삭제") { [weak self] _, _, done in
            done(false)
            self?.admConfirmDelete("계정을 지울까요?", message: [a.label, a.username].compactMap { $0 }.joined(separator: " · ")) {
                self?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "accounts/\(a.id)") }, then: { self?.refresh(silent: true) })
            }
        }
        let copy = UIContextualAction(style: .normal, title: "비번 복사") { _, _, done in
            done(true)
            guard !a.password.isEmpty else { return OLToast.show("비밀번호가 없어요", kind: .info) }
            UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: a.password]], options: [.expirationDate: Date().addingTimeInterval(120)])
            OLToast.show("비밀번호를 복사했어요", kind: .success, description: "2분 뒤 클립보드에서 지워져요.")
        }
        copy.backgroundColor = AdmTheme.brandSoft
        return UISwipeActionsConfiguration(actions: [delete, copy])
    }
}

/// 계정 한 줄: 종류 칩 · 아이디 · 비밀번호(가림/보기)
final class AdmAccountCell: UITableViewCell {
    static let id = "AdmAccountCell"
    private let chip = AdmChipLabel()
    private let user = UILabel()
    private let pass = UILabel()
    private let eye = UIButton(type: .system)
    var onEye: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        user.font = AdmType.headline
        user.textColor = AdmTheme.ink
        pass.font = .monospacedSystemFont(ofSize: AdmType.sub.pointSize, weight: .regular)
        pass.textColor = AdmTheme.inkSoft
        eye.tintColor = AdmTheme.inkMuted
        eye.addAction(UIAction { [weak self] _ in self?.onEye?() }, for: .touchUpInside)
        let texts = UIStackView(arrangedSubviews: [user, pass])
        texts.axis = .vertical
        texts.spacing = 3
        let row = UIStackView(arrangedSubviews: [chip, texts, eye])
        row.axis = .horizontal
        row.spacing = 10
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 11),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -11),
            row.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            eye.widthAnchor.constraint(equalToConstant: 36),
            eye.heightAnchor.constraint(equalToConstant: 36),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(label: String, username: String?, password: String, revealed: Bool) {
        chip.apply(label, tone: AdmTheme.tone("gray"))
        user.text = username ?? "아이디 없음"
        user.textColor = username == nil ? AdmTheme.inkMuted : AdmTheme.ink
        if password.isEmpty {
            pass.text = "비밀번호 없음"
            eye.isHidden = true
        } else {
            pass.text = revealed ? password : String(repeating: "•", count: min(max(password.count, 6), 12))
            eye.isHidden = false
            eye.setImage(AdmTheme.icon(revealed ? "AdmEyeOff" : "AdmEye"), for: .normal)
            eye.accessibilityLabel = revealed ? "비밀번호 가리기" : "비밀번호 보기"
        }
    }
}

// MARK: - 견적함(메디니티 견적 요청)

struct AdmQuote {
    let id: Int
    let title: String?
    let clinic: String?
    let contact: String?
    let phone: String?
    let email: String?
    let memo: String?
    let referenceURL: String?
    let selections: [(label: String, price: Int)]
    let subtotal: Int
    let total: Int
    let status: String
    let reqStatus: String?
    let dev: [(label: String, value: String)]
    let createdAt: String

    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0
        title = j["title"].text
        clinic = j["clinic_name"].text
        contact = j["contact_name"].text
        phone = j["phone"].text
        email = j["email"].text
        memo = j["memo"].text
        referenceURL = j["reference_url"].text
        selections = j["selections"].array.map { ($0["label"].str, $0["price"].int ?? 0) }
        subtotal = j["subtotal"].int ?? 0
        total = j["total"].int ?? 0
        status = j["status"].text ?? "new"
        reqStatus = j["req_status"].text
        let d = j["dev"]
        let fields: [(String, String)] = [
            ("구글 아이디", "googleId"), ("구글 비번", "googlePw"), ("네이버 아이디", "naverId"), ("네이버 비번", "naverPw"),
            ("카드번호", "cardNumber"), ("유효기간", "cardExpiry"), ("CVC", "cardCvc"), ("사업자번호", "bizNumber"), ("주소", "address"), ("대표자", "ceo"),
        ]
        dev = fields.compactMap { label, key in d[key].text.map { (label, $0) } }
        createdAt = j["created_at"].str
    }

    var displayTitle: String { title ?? clinic ?? contact ?? "견적 요청 #\(id)" }

    static let statuses: [(key: String, label: String, tone: String)] = [("new", "신규", "sky"), ("contacted", "연락함", "amber"), ("done", "완료", "green")]
    static let reqStatuses: [String: (label: String, tone: String)] = [
        "inquiry": ("견적 문의", "slate"), "requested": ("개발 의뢰", "indigo"), "done": ("개발 완료", "green"),
    ]

    var statusChip: (String, AdmTheme.Tone) {
        let s = Self.statuses.first { $0.key == status } ?? Self.statuses[0]
        return (s.label, AdmTheme.tone(s.tone))
    }

    var reqChip: (String, AdmTheme.Tone)? {
        guard let reqStatus, let r = Self.reqStatuses[reqStatus] else { return nil }
        return (r.label, AdmTheme.tone(r.tone))
    }

    var dateLabel: String {
        guard createdAt.count >= 16 else { return createdAt }
        return "\(AdmTheme.dayLabel(String(createdAt.prefix(10)))) \(createdAt.dropFirst(11).prefix(5))"
    }
}

final class AdminQuotesViewController: AdmTableController {
    private var quotes: [AdmQuote] = []
    private var canPreview = false
    private var filter = "all"
    private let segment = UISegmentedControl(items: ["전체", "신규", "연락함", "완료"])

    private var shown: [AdmQuote] { filter == "all" ? quotes : quotes.filter { $0.status == filter } }

    init() {
        super.init(title: "견적함")
        navigationItem.largeTitleDisplayMode = .always
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationController?.navigationBar.prefersLargeTitles = true
        tableView.register(AdmRowCell.self, forCellReuseIdentifier: AdmRowCell.id)
        segment.selectedSegmentIndex = 0
        segment.selectedSegmentTintColor = AdmTheme.brandSoft
        segment.setTitleTextAttributes([.foregroundColor: AdmTheme.ink, .font: AdmType.chip], for: .normal)
        segment.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.filter = ["all", "new", "contacted", "done"][max(0, self.segment.selectedSegmentIndex)]
            self.applyEmpty()
            self.tableView.reloadData()
        }, for: .valueChanged)
        let holder = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 52))
        segment.translatesAutoresizingMaskIntoConstraints = false
        holder.addSubview(segment)
        NSLayoutConstraint.activate([
            segment.leadingAnchor.constraint(equalTo: holder.layoutMarginsGuide.leadingAnchor),
            segment.trailingAnchor.constraint(equalTo: holder.layoutMarginsGuide.trailingAnchor),
            segment.centerYAnchor.constraint(equalTo: holder.centerYAnchor),
        ])
        holder.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20)
        tableView.tableHeaderView = holder
    }

    override func reload() async throws {
        let json = try await AdmAPI.call("GET", "quotes")
        quotes = json["quotes"].array.map(AdmQuote.init)
        canPreview = json["canPreview"].bool
        let fresh = quotes.filter { $0.status == "new" }.count
        navigationController?.tabBarItem.badgeValue = fresh > 0 ? "\(fresh)" : nil
        applyEmpty()
        tableView.reloadData()
    }

    private func applyEmpty() {
        showEmpty(shown.isEmpty ? (quotes.isEmpty ? "아직 들어온 견적 요청이 없어요." : "이 상태의 견적이 없어요.") : nil)
    }

    private func setStatus(_ q: AdmQuote, _ status: String) {
        admRun(nil, { try await AdmAPI.call("PATCH", "quotes/\(q.id)", body: ["status": status]) }, then: { [weak self] in self?.refresh(silent: true) })
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { shown.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let q = shown[indexPath.row]
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
        var chips = [q.statusChip]
        if let r = q.reqChip { chips.append(r) }
        let sub = [q.contact, q.phone].compactMap { $0 }.joined(separator: " · ")
        cell.configure(title: q.displayTitle, sub: sub.isEmpty ? nil : sub, meta: "\(AdmTheme.won(q.total)) · \(q.dateLabel)", chips: chips)
        cell.accessoryView = AdmTheme.chevron()
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let detail = AdminQuoteDetailViewController(quote: shown[indexPath.row], canPreview: canPreview)
        detail.onChange = { [weak self] in self?.refresh(silent: true) }
        navigationController?.pushViewController(detail, animated: true)
    }

    override func tableView(_ tableView: UITableView, leadingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let q = shown[indexPath.row]
        let next = q.status == "new" ? ("contacted", "연락함") : (q.status == "contacted" ? ("done", "완료") : ("new", "신규로"))
        let action = UIContextualAction(style: .normal, title: next.1) { [weak self] _, _, done in
            done(true)
            self?.setStatus(q, next.0)
        }
        action.backgroundColor = AdmTheme.tone(next.0 == "done" ? "green" : (next.0 == "contacted" ? "amber" : "sky")).dot
        return UISwipeActionsConfiguration(actions: [action])
    }

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let q = shown[indexPath.row]
        let delete = UIContextualAction(style: .destructive, title: "삭제") { [weak self] _, _, done in
            done(false)
            self?.admConfirmDelete("견적 요청을 지울까요?", message: "\(q.displayTitle) · 되돌릴 수 없어요.") {
                self?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "quotes/\(q.id)") }, then: { self?.refresh(silent: true) })
            }
        }
        return UISwipeActionsConfiguration(actions: [delete])
    }
}

final class AdminQuoteDetailViewController: AdmTableController {
    private enum Row {
        case info(String, String, String?)  // 이름, 값, 아이콘
        case status
        case selection(String, Int)
        case sum(String, Int)
        case memo(String)
        case dev(String, String)
        case reference
        case preview
        case delete
    }

    private var quote: AdmQuote
    private let canPreview: Bool
    var onChange: (() -> Void)?
    private var sections: [(String?, [Row])] = []

    init(quote: AdmQuote, canPreview: Bool) {
        self.quote = quote
        self.canPreview = canPreview
        super.init(title: "견적 #\(quote.id)")
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        rebuild()
    }

    override func reload() async throws {
        let json = try await AdmAPI.call("GET", "quotes")
        guard let fresh = json["quotes"].array.map(AdmQuote.init).first(where: { $0.id == quote.id }) else {
            OLToast.show("지워진 견적이에요", kind: .info)
            navigationController?.popViewController(animated: true)
            return
        }
        quote = fresh
        rebuild()
        tableView.reloadData()
    }

    private func rebuild() {
        var info: [Row] = [.info("병원", quote.clinic ?? "-", "AdmBuilding"), .info("담당자", quote.contact ?? "-", "AdmUser")]
        if let phone = quote.phone { info.append(.info("전화", phone, "AdmPhone")) }
        if let email = quote.email { info.append(.info("이메일", email, "AdmMail")) }
        info.append(.info("접수", quote.dateLabel, "AdmClock"))
        if quote.referenceURL != nil { info.append(.reference) }
        sections = [(quote.displayTitle, info), ("상태", [.status])]
        var items: [Row] = quote.selections.map { .selection($0.label, $0.price) }
        items.append(.sum("공급가", quote.subtotal))
        items.append(.sum("합계 (부가세 포함)", quote.total))
        sections.append(("견적 항목", items))
        if let memo = quote.memo { sections.append(("메모", [.memo(memo)])) }
        if !quote.dev.isEmpty { sections.append(("개발 의뢰 정보", quote.dev.map { .dev($0.label, $0.value) })) }
        var tail: [Row] = []
        if canPreview { tail.append(.preview) }
        tail.append(.delete)
        sections.append((nil, tail))
    }

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].1.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { sections[section].0 }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch sections[indexPath.section].1[indexPath.row] {
        case .info(let name, let value, let icon):
            let cell = listCell(indexPath, text: name, secondary: value, icon: icon, color: AdmTheme.inkSoft, subtitle: false)
            cell.selectionStyle = (name == "전화" || name == "이메일") ? .default : .none
            return cell
        case .status:
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: "value", for: indexPath))
            cell.contentView.subviews.filter { $0 is UISegmentedControl }.forEach { $0.removeFromSuperview() }
            cell.contentConfiguration = nil
            let seg = UISegmentedControl(items: AdmQuote.statuses.map(\.label))
            seg.selectedSegmentIndex = AdmQuote.statuses.firstIndex { $0.key == quote.status } ?? 0
            seg.selectedSegmentTintColor = AdmTheme.brandSoft
            seg.setTitleTextAttributes([.foregroundColor: AdmTheme.ink, .font: AdmType.chip], for: .normal)
            seg.addAction(UIAction { [weak self, weak seg] _ in
                guard let self, let i = seg?.selectedSegmentIndex, i >= 0 else { return }
                let key = AdmQuote.statuses[i].key
                self.admRun("'\(AdmQuote.statuses[i].label)'(으)로 바꿨어요", { try await AdmAPI.call("PATCH", "quotes/\(self.quote.id)", body: ["status": key]) }, then: {
                    self.onChange?()
                    self.refresh(silent: true)
                })
            }, for: .valueChanged)
            seg.translatesAutoresizingMaskIntoConstraints = false
            cell.contentView.addSubview(seg)
            NSLayoutConstraint.activate([
                seg.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 10),
                seg.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -10),
                seg.leadingAnchor.constraint(equalTo: cell.contentView.layoutMarginsGuide.leadingAnchor),
                seg.trailingAnchor.constraint(equalTo: cell.contentView.layoutMarginsGuide.trailingAnchor),
            ])
            cell.selectionStyle = .none
            return cell
        case .selection(let label, let price):
            let cell = listCell(indexPath, text: label, secondary: price == 0 ? "포함" : AdmTheme.won(price), color: AdmTheme.inkSoft, subtitle: false)
            cell.selectionStyle = .none
            return cell
        case .sum(let label, let value):
            let cell = listCell(indexPath, text: label, secondary: AdmTheme.won(value), color: AdmTheme.ink, subtitle: false)
            if var c = cell.contentConfiguration as? UIListContentConfiguration {
                c.secondaryTextProperties.color = AdmTheme.ink
                c.secondaryTextProperties.font = AdmType.digits(AdmType.headline)
                cell.contentConfiguration = c
            }
            cell.selectionStyle = .none
            return cell
        case .memo(let memo):
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath))
            var c = UIListContentConfiguration.cell()
            c.text = memo
            c.textProperties.color = AdmTheme.inkSoft
            c.textProperties.font = AdmType.sub
            cell.contentConfiguration = c
            cell.selectionStyle = .none
            return cell
        case .dev(let label, let value):
            let cell = listCell(indexPath, text: label, secondary: value, color: AdmTheme.inkSoft, subtitle: false)
            return cell
        case .reference:
            return actionCell(indexPath, "레퍼런스 링크 열기", icon: "AdmLink")
        case .preview:
            return actionCell(indexPath, "사이트 미리보기", icon: "AdmOpen")
        case .delete:
            return actionCell(indexPath, "견적 요청 삭제", icon: "AdmBin", color: AdmTheme.danger)
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch sections[indexPath.section].1[indexPath.row] {
        case .info(let name, let value, _):
            if name == "전화" {
                let digits = value.filter { $0.isNumber || $0 == "+" }
                OLPopup.menu(value, message: quote.contact, items: [
                    OLPopup.MenuItem("전화 걸기", symbol: "phone") {
                        if let url = URL(string: "tel://\(digits)") { UIApplication.shared.open(url) }
                    },
                    OLPopup.MenuItem("문자 보내기", symbol: "message") {
                        if let url = URL(string: "sms:\(digits)") { UIApplication.shared.open(url) }
                    },
                    OLPopup.MenuItem("번호 복사", symbol: "doc.on.doc") {
                        UIPasteboard.general.string = value
                        OLToast.show("번호를 복사했어요", kind: .success)
                    },
                ], cancel: "닫기", from: self)
            } else if name == "이메일" {
                OLPopup.menu(value, message: nil, items: [
                    OLPopup.MenuItem("메일 쓰기", symbol: "envelope") {
                        if let url = URL(string: "mailto:\(value)") { UIApplication.shared.open(url) }
                    },
                    OLPopup.MenuItem("주소 복사", symbol: "doc.on.doc") {
                        UIPasteboard.general.string = value
                        OLToast.show("주소를 복사했어요", kind: .success)
                    },
                ], cancel: "닫기", from: self)
            }
        case .dev(let label, let value):
            UIPasteboard.general.string = value
            OLToast.show("\(label)을(를) 복사했어요", kind: .success)
        case .reference:
            if let s = quote.referenceURL, let url = URL(string: s.hasPrefix("http") ? s : "https://\(s)") { UIApplication.shared.open(url) }
        case .preview:
            admOpenWeb("/medinity/site/\(quote.id)", title: "사이트 미리보기")
        case .delete:
            admConfirmDelete("견적 요청을 지울까요?", message: "\(quote.displayTitle) · 되돌릴 수 없어요.") { [weak self] in
                guard let self else { return }
                self.admRun("지웠어요", { try await AdmAPI.call("DELETE", "quotes/\(self.quote.id)") }, then: {
                    self.onChange?()
                    self.navigationController?.popViewController(animated: true)
                })
            }
        default:
            break
        }
    }
}
