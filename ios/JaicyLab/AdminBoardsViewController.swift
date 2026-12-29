import UIKit
import WebKit

// 팀 어드민 견적함(/admin/quotes) 네이티브판.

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
    private static let filters: [(key: String, title: String)] = [("all", "전체"), ("new", "신규"), ("contacted", "연락함"), ("done", "완료")]
    private let chips = AdmChipBar(titles: AdminQuotesViewController.filters.map(\.title))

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
        // 위 = 칩 줄(사장 261209 "견적함 탭 부분을 칩으로") — 상태별 수는 칩 글 뒤에
        chips.onSelect = { [weak self] i in
            guard let self else { return }
            self.filter = Self.filters[i].key
            self.applyEmpty()
            self.tableView.reloadData()
        }
        let holder = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 52))
        chips.frame = holder.bounds.insetBy(dx: 0, dy: 6)
        chips.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        holder.addSubview(chips)
        tableView.tableHeaderView = holder
    }

    override func reload() async throws {
        let json = try await AdmAPI.call("GET", "quotes")
        quotes = json["quotes"].array.map(AdmQuote.init)
        canPreview = json["canPreview"].bool
        let fresh = quotes.filter { $0.status == "new" }.count
        navigationController?.tabBarItem.badgeValue = fresh > 0 ? "\(fresh)" : nil
        chips.setCounts(Self.filters.map { f in f.key == "all" ? quotes.count : quotes.filter { $0.status == f.key }.count })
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
            navigationController?.pushViewController(SitePreviewViewController(path: "/medinity/site/\(quote.id)"), animated: true)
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

// MARK: - 만들어진 홈페이지 미리보기

/// 메디니티 견적으로 만들어 본 병원 홈페이지. 보는 것 자체가 웹사이트라 앱에서 유일하게 웹으로 띄운다(로그인 표를 이 창에만 넣어 연다).
final class SitePreviewViewController: UIViewController, WKNavigationDelegate {
    private let path: String
    private let web: WKWebView = {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()   // 닫으면 로그인도 함께 사라진다
        return WKWebView(frame: .zero, configuration: c)
    }()
    private let spinner = UIActivityIndicatorView(style: .medium)

    init(path: String) {
        self.path = path
        super.init(nibName: nil, bundle: nil)
        title = "사이트 미리보기"
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        web.navigationDelegate = self
        web.allowsLinkPreview = false
        [web, spinner].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; view.addSubview($0) }
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            web.topAnchor.constraint(equalTo: safe.topAnchor),
            web.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            web.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            spinner.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: safe.centerYAnchor),
        ])
        load()
    }

    private func load() {
        spinner.startAnimating()
        Task {
            if let token = await AdminToken.read(), let host = Site.origin.host {
                var props: [HTTPCookiePropertyKey: Any] = [.domain: host, .path: "/", .name: "jl_admin", .value: token, HTTPCookiePropertyKey("HttpOnly"): "TRUE"]
                if Site.origin.scheme == "https" { props[.secure] = "TRUE" }
                if let cookie = HTTPCookie(properties: props) { await web.configuration.websiteDataStore.httpCookieStore.setCookie(cookie) }
            }
            web.load(URLRequest(url: Site.url(path, localized: false)))
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url, action.targetFrame?.isMainFrame ?? true else { return decisionHandler(.allow) }
        if Site.isSite(url) {
            // 로그인이 풀려 로그인 화면으로 밀려나면 앱의 로그인 화면으로
            if url.path == "/admin/login" { sceneDelegate?.exitAdmin(openLogin: true); return decisionHandler(.cancel) }
            return decisionHandler(.allow)
        }
        UIApplication.shared.open(url)
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { spinner.stopAnimating() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }

    private func failed(_ error: Error) {
        spinner.stopAnimating()
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        OLPopup.confirm("미리보기를 열지 못했어요", confirm: "다시 시도", from: self) { [weak self] in self?.load() }
    }
}
