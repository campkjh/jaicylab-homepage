import UIKit

// 팀 어드민 워크스페이스(전부 네이티브) — 폴더로 관리하는 계약서 · 계정.
// 첫 화면 = 계약서 폴더 + 계정 폴더 → 폴더 안 목록 → 한 건. 고치면 그 칸만 바로 저장된다(저장 단추 없음).
// 데이터 = GET /api/admin/app/workspace 한 번(계정 폴더 = 웹 '계정'의 클라이언트 · 계약서 폴더 = contract_folders).

// MARK: - 모델

struct AdmWorkFolder {
    let id: Int
    let name: String
    let color: String
    /// 이모지 한 글자나 사진 주소
    let icon: String?

    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0
        name = j["name"].str
        color = j["color"].text ?? "blue"
        icon = j["icon"].text
    }
}

struct AdmWorkContract {
    let id: Int
    let folderId: Int?
    let title: String
    let company: String?
    let total: Int
    let signed: Bool
    let kindLabel: String
    let typeLabel: String
    let date: String

    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0
        folderId = j["folder_id"].int
        title = j["title"].str
        company = j["gap_company"].text
        total = j["total"].int ?? 0
        signed = j["status"].str == "signed"
        kindLabel = j["kind_label"].str
        typeLabel = j["type_label"].str
        date = j["contract_date"].text ?? j["created_at"].str
    }

    var name: String { company ?? (title.isEmpty ? "계약서 #\(id)" : title) }
}

struct AdmWorkAccount {
    let id: Int
    let folderId: Int
    let category: String
    let label: String
    let username: String?
    let password: String
    let url: String?
    let memo: String?

    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0
        folderId = j["client_id"].int ?? 0
        category = j["category"].text ?? "etc"
        label = j["label"].text ?? "기타"
        username = j["username"].text
        password = j["password"].str
        url = j["url"].text
        memo = j["memo"].text
    }
}

/// 워크스페이스 한 벌 — 화면들이 같이 쓰는 마지막 값(latest)을 먼저 그리고 새로 받아 바꾼다
struct AdmWork {
    var folders: [AdmWorkFolder]
    var contracts: [AdmWorkContract]
    var accountFolders: [AdmWorkFolder]
    var accounts: [AdmWorkAccount]
    var contacts: [AdmWorkContact]
    var categories: [(key: String, label: String)]

    static let tables: Set<String> = ["contract_folders", "contracts", "clients", "client_accounts", "client_contacts", "account_categories"]
    private(set) static var latest: AdmWork?

    init(_ j: AdmJSON) {
        folders = j["folders"].array.map(AdmWorkFolder.init)
        contracts = j["contracts"].array.map(AdmWorkContract.init)
        accountFolders = j["clients"].array.map(AdmWorkFolder.init)
        accounts = j["clients"].array.flatMap { $0["accounts"].array.map(AdmWorkAccount.init) }
        contacts = j["clients"].array.flatMap { $0["contacts"].array.map(AdmWorkContact.init) }
        categories = j["categories"].array.map { ($0["key"].str, $0["label"].str) }
    }

    @MainActor
    static func load() async throws -> AdmWork {
        let work = AdmWork(try await AdmAPI.call("GET", "workspace"))
        latest = work
        return work
    }

    /// 로그아웃·계정 전환 때 앞 사람 것이 남지 않게
    static func forget() { latest = nil }

    /// 내가 바꾼 것 — 떠 있는 다른 화면도 바로 다시 받게
    static func changed() {
        NotificationCenter.default.post(name: .admLiveChanged, object: nil, userInfo: ["tables": tables])
    }

    func contracts(in scope: AdmWorkScope) -> [AdmWorkContract] {
        switch scope {
        case .all: return contracts
        case .loose: return contracts.filter { $0.folderId == nil }
        case .folder(let id): return contracts.filter { $0.folderId == id }
        }
    }

    func accounts(in folder: Int) -> [AdmWorkAccount] { accounts.filter { $0.folderId == folder } }
    func contacts(in folder: Int) -> [AdmWorkContact] { contacts.filter { $0.folderId == folder } }
    func label(_ key: String, fallback: String) -> String { categories.first { $0.key == key }?.label ?? fallback }
}

enum AdmWorkScope: Equatable { case all, loose, folder(Int) }

// MARK: - 폴더 공통 동작(이름 · 색 · 삭제)

enum AdmFolderKind {
    case contract, account
    var path: String { self == .contract ? "contract-folders" : "clients" }

    static func swatch(_ color: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16)).image { _ in
            color.setFill()
            UIBezierPath(roundedRect: CGRect(x: 1, y: 1, width: 14, height: 14), cornerRadius: 5).fill()
        }.withRenderingMode(.alwaysOriginal)
    }

    func add(from host: UIViewController) {
        OLPopup.prompt(self == .contract ? "새 계약서 폴더" : "새 계정 폴더", message: nil, fields: [OLPopup.Field("폴더 이름")], confirm: "만들기", cancel: "취소", from: host, onCancel: nil) { [weak host] values in
            let name = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else { return }
            host?.admRun(nil, { try await AdmAPI.call("POST", path, body: ["name": name, "color": "blue"]) }, then: { AdmWork.changed() })
        }
    }

    /// 폴더 메뉴(길게 누르기 · 폴더 안 ···). onDelete = 지운 뒤 할 일(폴더 안이면 나가기)
    func menu(_ f: AdmWorkFolder, count: Int, from host: UIViewController, onDelete: (() -> Void)? = nil) -> UIMenu {
        let rename = UIAction(title: "이름 바꾸기", image: UIImage(systemName: "pencil")) { [weak host] _ in
            OLPopup.prompt("이름 바꾸기", message: nil, fields: [OLPopup.Field("폴더 이름", text: f.name)], confirm: "저장", cancel: "취소", from: host, onCancel: nil) { values in
                let name = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard !name.isEmpty, name != f.name else { return }
                host?.admRun(nil, { try await AdmAPI.call("PATCH", "\(path)/\(f.id)", body: ["name": name]) }, then: { AdmWork.changed() })
            }
        }
        let colors = UIMenu(title: "색", image: UIImage(systemName: "paintpalette"), children: AdmTheme.colorChoices.map { c in
            UIAction(title: c.label, image: Self.swatch(AdmTheme.tone(c.key).dot), state: c.key == f.color ? .on : .off) { [weak host] _ in
                host?.admRun(nil, { try await AdmAPI.call("PATCH", "\(path)/\(f.id)", body: ["color": c.key]) }, then: { AdmWork.changed() })
            }
        })
        let delete = UIAction(title: "폴더 삭제", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak host] _ in
            confirmDelete(f, count: count, from: host, onDelete: onDelete)
        }
        let icon = self == .contract ? nil : AdmMark.menu(has: f.icon != nil, from: host) { [weak host] v in
            host?.admRun(nil, { try await AdmAPI.call("PATCH", "\(path)/\(f.id)", body: ["icon": v ?? ""]) }, then: { AdmWork.changed() })
        }
        return UIMenu(children: [rename, icon, colors, UIMenu(options: .displayInline, children: [delete])].compactMap { $0 })
    }

    func confirmDelete(_ f: AdmWorkFolder, count: Int, from host: UIViewController?, onDelete: (() -> Void)? = nil) {
        let people = self == .account ? AdmWork.latest?.contacts(in: f.id).count ?? 0 : 0
        let inside = [count > 0 ? "계정 \(count)개" : "", people > 0 ? "연락처 \(people)개" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
        let message: String? = self == .contract
            ? (count == 0 ? nil : "안의 계약서 \(count)개는 지워지지 않고 ‘폴더 없음’에 남아요.")
            : (inside.isEmpty ? nil : "안의 \(inside)도 같이 지워져요. 되돌릴 수 없어요.")
        host?.admConfirmDelete("‘\(f.name)’ 폴더를 지울까요?", message: message) { [weak host] in
            host?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "\(path)/\(f.id)") }, then: {
                onDelete?()
                AdmWork.changed()
            })
        }
    }
}

// MARK: - 계약서 · 계정 한 건 동작(목록 · 상세 공용)

enum AdmWorkActions {
    /// 새 계약서 → 상호만 적고 만든 뒤 바로 연다
    static func newContract(folder: Int?, from host: UIViewController) {
        OLPopup.prompt("새 계약서", message: nil, fields: [OLPopup.Field("고객 상호")], confirm: "만들기", cancel: "취소", from: host, onCancel: nil) { [weak host] values in
            let company = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            var id = 0
            host?.admRun(nil, {
                let json = try await AdmAPI.call("POST", "contracts", body: ["folder_id": folder ?? 0, "gap_company": company])
                id = json["contract"]["id"].int ?? 0
            }, then: {
                AdmWork.changed()
                host?.navigationController?.pushViewController(AdminContractViewController(contractId: id), animated: true)
            })
        }
    }

    /// 새 계정 → (폴더) → 종류 → 아이디·비밀번호
    static func newAccount(folder: AdmWorkFolder?, from host: UIViewController) {
        guard let work = AdmWork.latest else { return }
        guard let folder else {
            guard !work.accountFolders.isEmpty else { return AdmFolderKind.account.add(from: host) }
            OLPopup.menu("어느 폴더에 넣을까요?", message: nil, items: work.accountFolders.map { f in
                OLPopup.MenuItem(f.name) { [weak host] in if let host { newAccount(folder: f, from: host) } }
            }, cancel: "취소", from: host)
            return
        }
        let ask: (String, String) -> Void = { [weak host] key, label in
            OLPopup.prompt(label, message: folder.name, fields: [OLPopup.Field("아이디", contentType: .username), OLPopup.Field("비밀번호")], confirm: "추가", cancel: "취소", from: host, onCancel: nil) { values in
                let body: [String: Any] = ["category": key, "username": values.first ?? "", "password": values.count > 1 ? values[1] : ""]
                host?.admRun("추가했어요", { try await AdmAPI.call("POST", "clients/\(folder.id)/accounts", body: body) }, then: { AdmWork.changed() })
            }
        }
        guard !work.categories.isEmpty else { return ask("etc", "기타") }
        OLPopup.menu("계정 종류", message: nil, items: work.categories.map { c in OLPopup.MenuItem(c.label) { ask(c.key, c.label) } }, cancel: "취소", from: host)
    }

    /// 폴더 옮기기 메뉴(계약서)
    static func moveMenu(_ c: AdmWorkContract, from host: UIViewController) -> UIMenu {
        let folders = AdmWork.latest?.folders ?? []
        func item(_ title: String, _ image: UIImage?, _ id: Int?) -> UIAction {
            UIAction(title: title, image: image, state: c.folderId == id ? .on : .off) { [weak host] _ in
                host?.admRun(nil, { try await AdmAPI.call("PATCH", "contracts/\(c.id)", body: ["folder_id": id ?? 0]) }, then: { AdmWork.changed() })
            }
        }
        return UIMenu(title: "폴더 옮기기", image: UIImage(systemName: "folder"), children: folders.map { item($0.name, AdmFolderKind.swatch(AdmTheme.tone($0.color).dot), $0.id) } + [item("폴더 없음", nil, nil)])
    }

    static func contractMenu(_ c: AdmWorkContract, from host: UIViewController) -> UIMenu {
        UIMenu(children: [
            UIAction(title: c.signed ? "체결 해제" : "체결로 표시", image: UIImage(systemName: c.signed ? "arrow.uturn.backward" : "checkmark.seal")) { [weak host] _ in
                host?.admRun(nil, { try await AdmAPI.call("PATCH", "contracts/\(c.id)", body: ["status": c.signed ? "draft" : "signed"]) }, then: { AdmWork.changed() })
            },
            UIAction(title: "계약서 보기", image: UIImage(systemName: "doc.text")) { [weak host] _ in
                host?.navigationController?.pushViewController(AdminContractDocViewController(contractId: c.id, name: c.name), animated: true)
            },
            moveMenu(c, from: host),
            UIMenu(options: .displayInline, children: [
                UIAction(title: "삭제", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak host] _ in deleteContract(c.id, name: c.name, from: host) },
            ]),
        ])
    }

    static func deleteContract(_ id: Int, name: String, from host: UIViewController?, then: (() -> Void)? = nil) {
        host?.admConfirmDelete("계약서를 지울까요?", message: "\(name) · 되돌릴 수 없어요.") { [weak host] in
            host?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "contracts/\(id)") }, then: {
                then?()
                AdmWork.changed()
            })
        }
    }

    static func deleteAccount(_ a: AdmWorkAccount, from host: UIViewController?, then: (() -> Void)? = nil) {
        host?.admConfirmDelete("계정을 지울까요?", message: [a.label, a.username].compactMap { $0 }.joined(separator: " · ")) { [weak host] in
            host?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "accounts/\(a.id)") }, then: {
                then?()
                AdmWork.changed()
            })
        }
    }

    static func copyUser(_ a: AdmWorkAccount) {
        guard let user = a.username else { return OLToast.show("아이디가 없어요", kind: .info) }
        UIPasteboard.general.string = user
        OLToast.show("아이디를 복사했어요", kind: .success)
    }

    /// 비밀번호는 2분 뒤 클립보드에서 지워진다
    static func copyPassword(_ a: AdmWorkAccount) {
        guard !a.password.isEmpty else { return OLToast.show("비밀번호가 없어요", kind: .info) }
        UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: a.password]], options: [.expirationDate: Date().addingTimeInterval(120)])
        OLToast.show("비밀번호를 복사했어요", kind: .success)
    }

    static func open(_ link: String) {
        let s = link.contains("://") ? link : "https://\(link)"
        guard let url = URL(string: s), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return OLToast.show("주소를 열 수 없어요", kind: .warning) }
        UIApplication.shared.open(url)
    }

    static func accountMenu(_ a: AdmWorkAccount, from host: UIViewController) -> UIMenu {
        var items: [UIMenuElement] = [
            UIAction(title: "아이디 복사", image: UIImage(systemName: "doc.on.doc")) { _ in copyUser(a) },
            UIAction(title: "비밀번호 복사", image: UIImage(systemName: "key")) { _ in copyPassword(a) },
        ]
        if let url = a.url { items.append(UIAction(title: "사이트 열기", image: UIImage(systemName: "safari")) { _ in open(url) }) }
        items.append(UIMenu(title: "폴더 옮기기", image: UIImage(systemName: "folder"), children: (AdmWork.latest?.accountFolders ?? []).map { f in
            UIAction(title: f.name, image: AdmFolderKind.swatch(AdmTheme.tone(f.color).dot), state: f.id == a.folderId ? .on : .off) { [weak host] _ in
                guard f.id != a.folderId else { return }
                host?.admRun(nil, { try await AdmAPI.call("PATCH", "accounts/\(a.id)", body: ["client_id": f.id]) }, then: { AdmWork.changed() })
            }
        }))
        items.append(UIMenu(options: .displayInline, children: [
            UIAction(title: "삭제", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak host] _ in deleteAccount(a, from: host) },
        ]))
        return UIMenu(children: items)
    }
}

// MARK: - 공용 칸

extension AdmTableController {
    /// 폴더 줄: 색 폴더 그림(아이콘을 달았으면 그것) · 이름 · 오른쪽 개수 · 꺾쇠
    func folderCell(_ indexPath: IndexPath, name: String, count: Int, color: String?, icon: String = "AdmProject", mark: String? = nil) -> UITableViewCell {
        let cell = listCell(indexPath, text: name, secondary: "\(count)", icon: icon, subtitle: false)
        if var c = cell.contentConfiguration as? UIListContentConfiguration {
            c.imageProperties.tintColor = color.map { AdmTheme.tone($0).dot } ?? AdmTheme.inkMuted
            if let image = AdmMark.image(mark, loaded: { [weak self] in if self?.tableView.isDragging == false { self?.tableView.reloadData() } }) { c.image = image }
            c.secondaryTextProperties.font = AdmType.digits(AdmType.sub)
            c.textProperties.numberOfLines = 1
            c.prefersSideBySideTextAndSecondaryText = true
            cell.contentConfiguration = c
        }
        cell.accessoryView = AdmTheme.chevron()
        return cell
    }

    func contractCell(_ indexPath: IndexPath, _ c: AdmWorkContract) -> UITableViewCell {
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
        let status = c.signed ? ("체결", AdmTheme.tone("green")) : ("작성 중", AdmTheme.tone("amber"))
        let kind = [c.kindLabel, c.typeLabel].filter { !$0.isEmpty }.joined(separator: " ")
        cell.configure(title: c.name, sub: "\(AdmTheme.won(c.total)) · \(AdmTheme.dayLabel(c.date))", chips: [status] + (kind.isEmpty ? [] : [(kind, AdmTheme.tone("gray"))]))
        cell.accessoryView = AdmTheme.chevron()
        return cell
    }

    func contactCell(_ indexPath: IndexPath, _ c: AdmWorkContact, folder: String?, fresh: Bool = false) -> UITableViewCell {
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmContactCell.id, for: indexPath)) as! AdmContactCell
        cell.configure(c, folder: folder, fresh: fresh)
        return cell
    }

    func accountCell(_ indexPath: IndexPath, _ a: AdmWorkAccount, work: AdmWork, fresh: Bool = false) -> UITableViewCell {
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmAccountCell.id, for: indexPath)) as! AdmAccountCell
        cell.configure(label: work.label(a.category, fallback: a.label), username: a.username, password: a.password, fresh: fresh)
        cell.accessoryView = AdmTheme.chevron()
        return cell
    }

    /// 길게 누를 때·끌 때 들리는 모양 = 그 줄의 카드 폭(둥근 모서리) — 기본은 화면 끝까지 네모로 뜬다
    func liftShape(_ cell: UITableViewCell) -> UIPreviewParameters {
        let p = UIPreviewParameters()
        p.backgroundColor = AdmTheme.surface
        let safe = cell.safeAreaInsets
        p.visiblePath = UIBezierPath(roundedRect: CGRect(x: safe.left + AdmMetric.side, y: 0, width: cell.bounds.width - safe.left - safe.right - AdmMetric.side * 2, height: cell.bounds.height), cornerRadius: 16)
        return p
    }

    func rowMenu(_ indexPath: IndexPath, _ menu: UIMenu) -> UIContextMenuConfiguration {
        UIContextMenuConfiguration(identifier: indexPath as NSIndexPath, actionProvider: { _ in menu })
    }

    func liftPreview(_ configuration: UIContextMenuConfiguration) -> UITargetedPreview? {
        guard let ip = configuration.identifier as? NSIndexPath, let cell = tableView.cellForRow(at: ip as IndexPath), cell.window != nil else { return nil }
        return UITargetedPreview(view: cell, parameters: liftShape(cell))
    }

    func registerWorkCells() {
        tableView.register(AdmRowCell.self, forCellReuseIdentifier: AdmRowCell.id)
        tableView.register(AdmAccountCell.self, forCellReuseIdentifier: AdmAccountCell.id)
        tableView.register(AdmContactCell.self, forCellReuseIdentifier: AdmContactCell.id)
        tableView.register(AdmFieldCell.self, forCellReuseIdentifier: "field")
        tableView.register(AdmTextViewCell.self, forCellReuseIdentifier: "text")
        tableView.register(AdmTilesCell.self, forCellReuseIdentifier: "tiles")
    }
}

/// 계정 한 줄: 아이디 · 비밀번호 · 오른쪽 종류 칩(사장 261209: 비밀번호는 늘 그대로 보이고, 종류 칩은 정보 앞이 아니라 오른쪽 끝)
final class AdmAccountCell: UITableViewCell {
    static let id = "AdmAccountCell"
    private let chip = AdmChipLabel()
    private let user = UILabel()
    private let pass = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        user.font = AdmType.headline
        pass.font = .monospacedSystemFont(ofSize: AdmType.sub.pointSize, weight: .regular)
        pass.textColor = AdmTheme.inkSoft
        let texts = UIStackView(arrangedSubviews: [user, pass])
        texts.axis = .vertical
        texts.spacing = 3
        let row = UIStackView(arrangedSubviews: [texts, chip])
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
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(label: String, username: String?, password: String, fresh: Bool) {
        chip.apply(label, tone: AdmTheme.tone(fresh ? "blue" : "gray"))
        user.text = username ?? "아이디 없음"
        user.textColor = fresh ? AdmTheme.brand : username == nil ? AdmTheme.inkMuted : AdmTheme.ink
        pass.text = password.isEmpty ? "비밀번호 없음" : password
    }
}

/// 상세 맨 위 빠른 단추 줄(복사 · 열기 …) — 카드 없이 바탕에 바로
final class AdmTilesCell: UITableViewCell, AdmCardless {
    private let row = UIStackView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        row.axis = .horizontal
        row.spacing = 8
        row.distribution = .fillEqually
        row.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: contentView.topAnchor),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: contentView.safeAreaLayoutGuide.leadingAnchor, constant: AdmMetric.side),
            row.trailingAnchor.constraint(equalTo: contentView.safeAreaLayoutGuide.trailingAnchor, constant: -AdmMetric.side),
            row.heightAnchor.constraint(equalToConstant: 72).withPriority(.defaultHigh),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(_ tiles: [(title: String, icon: String, action: () -> Void)]) {
        row.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for t in tiles {
            var c = AdmGlass.config(t.title, icon: AdmGlass.symbol(t.icon, 18), radius: AdmMetric.cardRadius, side: 4)
            c.imagePlacement = .top
            c.imagePadding = 7
            row.addArrangedSubview(UIButton(configuration: c, primaryAction: UIAction { _ in t.action() }))
        }
    }
}

// MARK: - 첫 화면(탭)

final class AdminWorkspaceViewController: AdmTableController, UITableViewDragDelegate {
    private enum Row {
        case all(AdmFolderKind, Int)
        case folder(AdmFolderKind, AdmWorkFolder, Int)
        case loose(Int)
        case add(AdmFolderKind)
        case contract(AdmWorkContract)
        case account(AdmWorkAccount)
        case contact(AdmWorkContact)
    }

    private var work = AdmWork.latest
    private var sections: [(String, [Row])] = []
    private var query = ""

    init() {
        super.init(title: "워크스페이스")
        navigationItem.largeTitleDisplayMode = .always
        navigationItem.backButtonDisplayMode = .minimal
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var liveTables: Set<String>? { AdmWork.tables }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationController?.navigationBar.prefersLargeTitles = true
        registerWorkCells()
        tableView.dragInteractionEnabled = true   // 폴더를 길게 눌러 끌면 순서가 바뀐다
        tableView.dragDelegate = self
        let add = UIBarButtonItem(image: AdmTheme.icon("AdmPlus"), menu: UIMenu(children: [
            UIAction(title: "계약서", image: UIImage(systemName: "doc.badge.plus")) { [weak self] _ in if let self { AdmWorkActions.newContract(folder: nil, from: self) } },
            UIAction(title: "계정", image: UIImage(systemName: "person.badge.key")) { [weak self] _ in if let self { AdmWorkActions.newAccount(folder: nil, from: self) } },
            UIAction(title: "연락처", image: UIImage(systemName: "person.crop.circle.badge.plus")) { [weak self] _ in if let self { AdmWorkActions.newContact(folder: nil, from: self) } },
            UIMenu(options: .displayInline, children: [
                UIAction(title: "계약서 폴더", image: UIImage(systemName: "folder.badge.plus")) { [weak self] _ in if let self { AdmFolderKind.contract.add(from: self) } },
                UIAction(title: "계정 폴더", image: UIImage(systemName: "folder.badge.plus")) { [weak self] _ in if let self { AdmFolderKind.account.add(from: self) } },
            ]),
        ]))
        add.accessibilityLabel = "새로 만들기"
        navigationItem.rightBarButtonItem = add
        searchHead("계약서 · 계정 · 연락처 검색") { [weak self] text in
            self?.query = text.lowercased()
            self?.rebuild()
        }
        rebuild()
    }

    override func reload() async throws {
        work = try await AdmWork.load()
        rebuild()
    }

    private func rebuild() {
        guard let work else { return }
        if query.isEmpty {
            let loose = work.contracts(in: .loose).count
            sections = [
                ("계약서", [.all(.contract, work.contracts.count)]
                    + work.folders.map { f in .folder(.contract, f, work.contracts(in: .folder(f.id)).count) }
                    + (loose > 0 && !work.folders.isEmpty ? [.loose(loose)] : [])
                    + [.add(.contract)]),
                ("계정", [.all(.account, work.accounts.count)]
                    + work.accountFolders.map { f in .folder(.account, f, work.accounts(in: f.id).count) }
                    + [.add(.account)]),
            ]
            showEmpty(nil)
        } else {
            func hit(_ parts: String?...) -> Bool { parts.contains { $0?.lowercased().contains(query) ?? false } }
            let folders = work.folders.filter { hit($0.name) }.map { f in Row.folder(.contract, f, work.contracts(in: .folder(f.id)).count) }
                + work.accountFolders.filter { hit($0.name) }.map { f in Row.folder(.account, f, work.accounts(in: f.id).count) }
            let contracts = work.contracts.filter { hit($0.company, $0.title) }.map(Row.contract)
            let accounts = work.accounts.filter { hit($0.username, work.label($0.category, fallback: $0.label), $0.url, $0.memo) }.map(Row.account)
            let digits = query.filter(\.isNumber)
            let people = work.contacts.filter { hit($0.name, $0.role, $0.phone, $0.email, $0.memo) || (digits.count >= 3 && $0.phone.filter(\.isNumber).contains(digits)) }.map(Row.contact)
            sections = [("폴더", folders), ("연락처", people), ("계약서", contracts), ("계정", accounts)].filter { !$0.1.isEmpty }
            showEmpty(sections.isEmpty ? "검색 결과가 없어요." : nil, icon: "AdmSearch")
        }
        tableView.reloadData()
    }

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].1.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { sections[section].0 }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch sections[indexPath.section].1[indexPath.row] {
        case .all(let kind, let count): return folderCell(indexPath, name: kind == .contract ? "전체 계약서" : "전체 계정", count: count, color: nil, icon: kind == .contract ? "AdmContract" : "AdmLock")
        case .folder(_, let f, let count): return folderCell(indexPath, name: f.name, count: count, color: f.color, mark: f.icon)
        case .loose(let count): return folderCell(indexPath, name: "폴더 없음", count: count, color: nil, icon: "AdmTabFolderLine")
        case .add: return actionCell(indexPath, "새 폴더")
        case .contract(let c): return contractCell(indexPath, c)
        case .account(let a): return accountCell(indexPath, a, work: work!)
        case .contact(let c): return contactCell(indexPath, c, folder: work?.accountFolders.first { $0.id == c.folderId }?.name)
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let next: UIViewController
        switch sections[indexPath.section].1[indexPath.row] {
        case .all(let kind, _): next = kind == .contract ? AdminContractListViewController(scope: .all) : AdminAccountListViewController(folderId: nil)
        case .folder(let kind, let f, _): next = kind == .contract ? AdminContractListViewController(scope: .folder(f.id)) : AdminAccountListViewController(folderId: f.id)
        case .loose: next = AdminContractListViewController(scope: .loose)
        case .add(let kind): return kind.add(from: self)
        case .contract(let c): next = AdminContractViewController(contractId: c.id)
        case .account(let a): next = AdminAccountViewController(account: a)
        case .contact(let c): next = AdminContactViewController(contact: c)
        }
        navigationController?.pushViewController(next, animated: true)
    }

    override func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        let row = sections[indexPath.section].1[indexPath.row]
        let menu: UIMenu
        switch row {
        case .folder(let kind, let f, let count): menu = kind.menu(f, count: count, from: self)
        case .contract(let c): menu = AdmWorkActions.contractMenu(c, from: self)
        case .account(let a): menu = AdmWorkActions.accountMenu(a, from: self)
        case .contact(let c): menu = AdmWorkActions.contactMenu(c, from: self)
        default: return nil
        }
        return rowMenu(indexPath, menu)
    }

    override func tableView(_ tableView: UITableView, previewForHighlightingContextMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? { liftPreview(configuration) }
    override func tableView(_ tableView: UITableView, previewForDismissingContextMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? { liftPreview(configuration) }

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard case .folder(let kind, let f, let count) = sections[indexPath.section].1[indexPath.row] else { return nil }
        let delete = UIContextualAction(style: .destructive, title: "삭제") { [weak self] _, _, done in
            done(false)
            kind.confirmDelete(f, count: count, from: self)
        }
        return UISwipeActionsConfiguration(actions: [delete])
    }

    // MARK: 폴더 순서(길게 눌러 끌기)

    private func isFolder(_ ip: IndexPath) -> Bool {
        if query.isEmpty, case .folder = sections[ip.section].1[ip.row] { return true }
        return false
    }

    func tableView(_ tableView: UITableView, itemsForBeginning session: UIDragSession, at indexPath: IndexPath) -> [UIDragItem] {
        guard isFolder(indexPath) else { return [] }
        session.localContext = "folder"
        return [UIDragItem(itemProvider: NSItemProvider())]
    }

    func tableView(_ tableView: UITableView, dragPreviewParametersForRowAt indexPath: IndexPath) -> UIDragPreviewParameters? {
        guard let cell = tableView.cellForRow(at: indexPath) else { return nil }
        let shape = liftShape(cell), p = UIDragPreviewParameters()
        p.visiblePath = shape.visiblePath
        p.backgroundColor = shape.backgroundColor
        return p
    }

    func tableView(_ tableView: UITableView, dragSessionIsRestrictedToDraggingApplication session: UIDragSession) -> Bool { true }

    override func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool { isFolder(indexPath) }

    override func tableView(_ tableView: UITableView, targetIndexPathForMoveFromRowAt from: IndexPath, toProposedIndexPath to: IndexPath) -> IndexPath {
        let rows = sections[from.section].1.indices.filter { isFolder(IndexPath(row: $0, section: from.section)) }
        guard let first = rows.first, let last = rows.last else { return from }
        if to.section < from.section { return IndexPath(row: first, section: from.section) }
        if to.section > from.section { return IndexPath(row: last, section: from.section) }
        return IndexPath(row: min(last, max(first, to.row)), section: from.section)
    }

    override func tableView(_ tableView: UITableView, moveRowAt from: IndexPath, to: IndexPath) {
        guard from != to, from.section == to.section, case .folder(let kind, _, _) = sections[from.section].1[from.row] else { return }
        let row = sections[from.section].1.remove(at: from.row)
        sections[from.section].1.insert(row, at: to.row)
        let ids = sections[from.section].1.compactMap { r -> Int? in if case .folder(_, let f, _) = r { return f.id } else { return nil } }
        admRun(nil, { try await AdmAPI.call("POST", "\(kind.path)/order", body: ["ids": ids]) }, then: { AdmWork.changed() })
    }
}

// MARK: - 계약서 목록(폴더 안 · 전체 · 폴더 없음)

final class AdminContractListViewController: AdmTableController {
    private let scope: AdmWorkScope
    private var work = AdmWork.latest
    private var filter = 0   // 0 전체 · 1 작성 중 · 2 체결
    private let chips = AdmChipBar(titles: ["전체", "작성 중", "체결"])
    private var shown: [AdmWorkContract] = []

    init(scope: AdmWorkScope) {
        self.scope = scope
        super.init(title: nil)
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.backButtonDisplayMode = .minimal
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var liveTables: Set<String>? { AdmWork.tables }

    private var folder: AdmWorkFolder? {
        guard case .folder(let id) = scope else { return nil }
        return work?.folders.first { $0.id == id }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        registerWorkCells()
        chips.onSelect = { [weak self] i in
            self?.filter = i
            self?.rebuild()
        }
        let holder = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 52))
        chips.frame = holder.bounds.insetBy(dx: 0, dy: 6)
        chips.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        holder.addSubview(chips)
        tableView.tableHeaderView = holder
        rebuild()
    }

    override func reload() async throws {
        work = try await AdmWork.load()
        if case .folder = scope, folder == nil {   // 다른 사람이 폴더를 지웠다
            navigationController?.popViewController(animated: true)
            return
        }
        rebuild()
    }

    private func rebuild() {
        guard let work else { return }
        let all = work.contracts(in: scope)
        shown = filter == 0 ? all : all.filter { $0.signed == (filter == 2) }
        title = scope == .all ? "전체 계약서" : (folder?.name ?? "폴더 없음")
        let add = AdmTheme.iconButton("AdmPlus", label: "새 계약서", target: self, action: #selector(addContract))
        var items = [add]
        if let folder {
            let more = UIBarButtonItem(image: AdmTheme.icon("AdmDots"), menu: AdmFolderKind.contract.menu(folder, count: all.count, from: self) { [weak self] in
                self?.navigationController?.popViewController(animated: true)
            })
            more.accessibilityLabel = "폴더 메뉴"
            items.append(more)
        }
        navigationItem.rightBarButtonItems = items
        showEmpty(shown.isEmpty ? (all.isEmpty ? "아직 계약서가 없어요" : "이 상태의 계약서가 없어요") : nil, icon: "AdmContract")
        tableView.reloadData()
    }

    @objc private func addContract() {
        AdmWorkActions.newContract(folder: folder?.id, from: self)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { shown.count }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell { contractCell(indexPath, shown[indexPath.row]) }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        navigationController?.pushViewController(AdminContractViewController(contractId: shown[indexPath.row].id), animated: true)
    }

    override func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        let menu = AdmWorkActions.contractMenu(shown[indexPath.row], from: self)
        return rowMenu(indexPath, menu)
    }

    override func tableView(_ tableView: UITableView, previewForHighlightingContextMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? { liftPreview(configuration) }
    override func tableView(_ tableView: UITableView, previewForDismissingContextMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? { liftPreview(configuration) }

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let c = shown[indexPath.row]
        let delete = UIContextualAction(style: .destructive, title: "삭제") { [weak self] _, _, done in
            done(false)
            AdmWorkActions.deleteContract(c.id, name: c.name, from: self)
        }
        let sign = UIContextualAction(style: .normal, title: c.signed ? "체결 해제" : "체결") { [weak self] _, _, done in
            done(true)
            self?.admRun(nil, { try await AdmAPI.call("PATCH", "contracts/\(c.id)", body: ["status": c.signed ? "draft" : "signed"]) }, then: { AdmWork.changed() })
        }
        sign.backgroundColor = AdmTheme.tone(c.signed ? "gray" : "green").dot
        return UISwipeActionsConfiguration(actions: [delete, sign])
    }
}

// MARK: - 계정 목록(폴더 안 · 전체 = 폴더별 묶음)

/// 계정 표 — 화면은 AdminAccountListViewController(아래 AI 칸과 함께)
final class AdminAccountTable: AdmTableController {
    /// AI 가 방금 넣은 계정(강조)
    var fresh: Set<Int> = []
    private let folderId: Int?
    private enum Row { case contact(AdmWorkContact), account(AdmWorkAccount) }
    private var work = AdmWork.latest
    private var sections: [(String?, [Row])] = []
    /// AI 가 방금 넣은 연락처(강조)
    var met: Set<Int> = []

    init(folderId: Int?) {
        self.folderId = folderId
        super.init(title: nil)
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.backButtonDisplayMode = .minimal
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var liveTables: Set<String>? { AdmWork.tables }
    private var folder: AdmWorkFolder? { work?.accountFolders.first { $0.id == folderId } }

    override func viewDidLoad() {
        super.viewDidLoad()
        registerWorkCells()
        rebuild()
    }

    override func reload() async throws {
        work = try await AdmWork.load()
        if folderId != nil, folder == nil {
            navigationController?.popViewController(animated: true)
            return
        }
        rebuild()
        // 방금 넣은 줄이 보이게
        let new = fresh.union(met)
        guard !new.isEmpty, new != shown else { return }
        shown = new
        for (s, section) in sections.enumerated() {
            if let row = section.1.firstIndex(where: isFresh) {
                return tableView.scrollToRow(at: IndexPath(row: row, section: s), at: .middle, animated: true)
            }
        }
    }

    private var shown: Set<Int> = []
    private func isFresh(_ r: Row) -> Bool {
        switch r {
        case .contact(let c): return met.contains(c.id)
        case .account(let a): return fresh.contains(a.id)
        }
    }

    private func rebuild() {
        guard let work else { return }
        let people = (folderId == nil ? work.accountFolders : [folder].compactMap { $0 }).flatMap { work.contacts(in: $0.id) }.map(Row.contact)
        let accounts = (folderId == nil ? work.accountFolders : [folder].compactMap { $0 }).map { f in (folderId == nil ? f.name : people.isEmpty ? nil : "계정", work.accounts(in: f.id).map(Row.account)) }
        sections = ([("연락처", people)] + accounts).filter { !$0.1.isEmpty }
        title = folderId == nil ? "전체 계정" : folder?.name
        let add = UIBarButtonItem(image: AdmTheme.icon("AdmPlus"), menu: UIMenu(children: [
            UIAction(title: "계정", image: UIImage(systemName: "person.badge.key")) { [weak self] _ in if let self { AdmWorkActions.newAccount(folder: self.folder, from: self) } },
            UIAction(title: "연락처", image: UIImage(systemName: "person.crop.circle.badge.plus")) { [weak self] _ in if let self { AdmWorkActions.newContact(folder: self.folder, from: self) } },
        ]))
        add.accessibilityLabel = "새로 만들기"
        var items = [add]
        if let folder {
            let more = UIBarButtonItem(image: AdmTheme.icon("AdmDots"), menu: AdmFolderKind.account.menu(folder, count: work.accounts(in: folder.id).count, from: self) { [weak self] in
                self?.navigationController?.popViewController(animated: true)
            })
            more.accessibilityLabel = "폴더 메뉴"
            items.append(more)
        }
        navigationItem.rightBarButtonItems = items
        showEmpty(sections.isEmpty ? "아직 계정이 없어요" : nil, icon: "AdmLock")
        tableView.reloadData()
    }

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].1.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { sections[section].0 }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let row = sections[indexPath.section].1[indexPath.row]
        switch row {
        case .contact(let c): return contactCell(indexPath, c, folder: folderId == nil ? work?.accountFolders.first { $0.id == c.folderId }?.name : nil, fresh: isFresh(row))
        case .account(let a): return accountCell(indexPath, a, work: work!, fresh: isFresh(row))
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let next: UIViewController
        switch sections[indexPath.section].1[indexPath.row] {
        case .contact(let c): next = AdminContactViewController(contact: c)
        case .account(let a): next = AdminAccountViewController(account: a)
        }
        navigationController?.pushViewController(next, animated: true)
    }

    override func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        switch sections[indexPath.section].1[indexPath.row] {
        case .contact(let c): return rowMenu(indexPath, AdmWorkActions.contactMenu(c, from: self))
        case .account(let a): return rowMenu(indexPath, AdmWorkActions.accountMenu(a, from: self))
        }
    }

    override func tableView(_ tableView: UITableView, previewForHighlightingContextMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? { liftPreview(configuration) }
    override func tableView(_ tableView: UITableView, previewForDismissingContextMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? { liftPreview(configuration) }

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let row = sections[indexPath.section].1[indexPath.row]
        let delete = UIContextualAction(style: .destructive, title: "삭제") { [weak self] _, _, done in
            done(false)
            switch row {
            case .contact(let c): AdmWorkActions.deleteContact(c, from: self)
            case .account(let a): AdmWorkActions.deleteAccount(a, from: self)
            }
        }
        guard case .account(let a) = row else { return UISwipeActionsConfiguration(actions: [delete]) }
        let copy = UIContextualAction(style: .normal, title: "비번 복사") { _, _, done in
            done(true)
            AdmWorkActions.copyPassword(a)
        }
        copy.backgroundColor = .systemGray
        return UISwipeActionsConfiguration(actions: [delete, copy])
    }
}

// MARK: - 칸마다 바로 저장하는 상세 화면 바탕(계정 · 계약서)

/// 글 칸은 손을 떼면, 고르는 칸은 누르는 즉시 그 칸만 저장한다. 다른 칸을 쓰는 중에는 표를 다시 그리지 않는다(글쇠판이 닫히지 않게).
class AdmAutosaveController: AdmTableController, UITextFieldDelegate {
    private var pendingReload = false

    /// 하위 화면: 상태로 칸 구성을 다시 짠다
    func rebuildRows() {}

    func redraw() {
        if tableView.findFirstResponder() != nil {
            pendingReload = true
        } else {
            pendingReload = false
            rebuildRows()
            tableView.reloadData()
        }
    }

    private func finishedEditing() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.pendingReload, self.tableView.findFirstResponder() == nil else { return }
            self.redraw()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        view.endEditing(true)   // 쓰던 칸도 저장하고 나간다
        super.viewWillDisappear(animated)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

    enum Input { case text, phone, link, plain, amount, number }

    /// 글 칸 — 바뀌었을 때만 save(새 값). amount 는 숫자만(쉼표 자동)
    func textCell(_ indexPath: IndexPath, _ name: String, value: String, placeholder: String = "", input: Input = .text, save: @escaping (String) -> Void) -> UITableViewCell {
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: "field", for: indexPath)) as! AdmFieldCell
        cell.setup(name, kind: .text)
        cell.selectionStyle = .none
        let f = cell.field
        f.delegate = self
        f.adjustsFontSizeToFitWidth = true
        f.minimumFontSize = 12
        f.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.foregroundColor: AdmTheme.inkMuted])
        f.autocorrectionType = input == .text ? .default : .no
        f.autocapitalizationType = .none
        switch input {
        case .phone: f.keyboardType = .phonePad
        case .link: f.keyboardType = .URL
        case .amount: f.keyboardType = .numberPad
        case .number: f.keyboardType = .decimalPad
        default: f.keyboardType = .default
        }
        if input == .phone || input == .amount || input == .number { f.inputAccessoryView = Self.doneBar(f) }
        let digits: (String) -> String = { String($0.filter(\.isNumber).prefix(10)) }
        let comma: (String) -> String = { s in Int(digits(s)).map { AdmTheme.won($0).replacingOccurrences(of: "원", with: "") } ?? "" }
        f.text = input == .amount ? (Int(value) == 0 ? "" : comma(value)) : value
        if input == .amount {
            f.addAction(UIAction { [weak f] _ in f?.text = comma(f?.text ?? "") }, for: .editingChanged)
        }
        var saved = value   // 표를 다시 그리기 전에 같은 칸을 또 고쳐도 맞게 견준다
        f.addAction(UIAction { [weak self, weak f] _ in
            let raw = f?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let next = input == .amount ? (digits(raw).isEmpty ? "0" : digits(raw)) : raw
            if next != saved {
                saved = next
                save(next)
            }
            self?.finishedEditing()
        }, for: .editingDidEnd)
        return cell
    }

    /// 숫자판에는 줄바꿈 글쇠가 없어 '완료'를 얹는다
    static func doneBar(_ field: UIView) -> UIToolbar {
        let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        bar.items = [.flexibleSpace(), UIBarButtonItem(title: "완료", primaryAction: UIAction { [weak field] _ in field?.resignFirstResponder() })]
        bar.sizeToFit()
        return bar
    }

    /// 고르는 칸 — 누르면 메뉴, 고르면 바로 저장
    func choiceCell(_ indexPath: IndexPath, _ name: String, options: [(value: String, title: String, image: UIImage?)], current: String, empty: String = "고르기", save: @escaping (String) -> Void) -> UITableViewCell {
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: "field", for: indexPath)) as! AdmFieldCell
        cell.setup(name, kind: .button)
        cell.selectionStyle = .none
        cell.choose(options.first { $0.value == current }?.title ?? empty)
        cell.valueButton.menu = UIMenu(children: options.map { o in
            UIAction(title: o.title, image: o.image, state: o.value == current ? .on : .off) { [weak self] _ in
                guard o.value != current else { return }
                self?.view.endEditing(true)
                UISelectionFeedbackGenerator().selectionChanged()
                save(o.value)
            }
        })
        cell.valueButton.showsMenuAsPrimaryAction = true
        return cell
    }

    /// 여러 줄 글 칸 — 손을 떼면 저장
    func memoCell(_ indexPath: IndexPath, value: String, placeholder: String, save: @escaping (String) -> Void) -> UITableViewCell {
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: "text", for: indexPath)) as! AdmTextViewCell
        cell.selectionStyle = .none
        cell.setup(text: value, placeholder: placeholder)
        cell.onChange = nil
        var saved = value
        cell.onEnd = { [weak self] text in
            if text != saved {
                saved = text
                save(text)
            }
            self?.finishedEditing()
        }
        return cell
    }
}

// MARK: - 계정 한 건

final class AdminAccountViewController: AdmAutosaveController {
    private enum Row { case tiles, category, folder, username, password, url, memo, delete }
    private var account: AdmWorkAccount
    private var rows: [[Row]] = []

    init(account: AdmWorkAccount) {
        self.account = account
        super.init(title: nil)
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var liveTables: Set<String>? { AdmWork.tables }

    override func viewDidLoad() {
        super.viewDidLoad()
        registerWorkCells()
        redraw()
    }

    override func reload() async throws {
        let work = try await AdmWork.load()
        guard let fresh = work.accounts.first(where: { $0.id == account.id }) else {
            navigationController?.popViewController(animated: true)
            return
        }
        account = fresh
        redraw()
    }

    override func rebuildRows() {
        title = AdmWork.latest?.label(account.category, fallback: account.label) ?? account.label
        rows = [[.tiles], [.category, .folder], [.username, .password, .url], [.memo], [.delete]]
    }

    private func save(_ body: [String: Any]) {
        admRun(nil, { [account] in try await AdmAPI.call("PATCH", "accounts/\(account.id)", body: body) }, then: { [weak self] in
            self?.refresh(silent: true)
            AdmWork.changed()
        })
    }

    override func numberOfSections(in tableView: UITableView) -> Int { rows.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows[section].count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { rows[section].first == .memo ? "메모" : nil }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let work = AdmWork.latest
        switch rows[indexPath.section][indexPath.row] {
        case .tiles:
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: "tiles", for: indexPath)) as! AdmTilesCell
            var tiles: [(title: String, icon: String, action: () -> Void)] = [
                ("아이디 복사", "doc.on.doc", { [weak self] in if let a = self?.account { AdmWorkActions.copyUser(a) } }),
                ("비밀번호 복사", "key", { [weak self] in if let a = self?.account { AdmWorkActions.copyPassword(a) } }),
            ]
            if let url = account.url { tiles.append(("사이트 열기", "safari", { AdmWorkActions.open(url) })) }
            cell.configure(tiles)
            return cell
        case .category:
            return choiceCell(indexPath, "종류", options: (work?.categories ?? []).map { ($0.key, $0.label, nil) }, current: account.category, empty: account.label) { [weak self] in self?.save(["category": $0]) }
        case .folder:
            return choiceCell(indexPath, "폴더", options: (work?.accountFolders ?? []).map { ("\($0.id)", $0.name, AdmFolderKind.swatch(AdmTheme.tone($0.color).dot)) }, current: "\(account.folderId)") { [weak self] in self?.save(["client_id": Int($0) ?? 0]) }
        case .username:
            return textCell(indexPath, "아이디", value: account.username ?? "", placeholder: "없음", input: .plain) { [weak self] in self?.save(["username": $0]) }
        case .password:
            return textCell(indexPath, "비밀번호", value: account.password, placeholder: "없음", input: .plain) { [weak self] in self?.save(["password": $0]) }
        case .url:
            return textCell(indexPath, "주소", value: account.url ?? "", placeholder: "없음", input: .link) { [weak self] in self?.save(["url": $0]) }
        case .memo:
            return memoCell(indexPath, value: account.memo ?? "", placeholder: "메모") { [weak self] in self?.save(["memo": $0]) }
        case .delete:
            return actionCell(indexPath, "계정 삭제", icon: "AdmBin", color: AdmTheme.danger)
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard rows[indexPath.section][indexPath.row] == .delete else { return }
        AdmWorkActions.deleteAccount(account, from: self) { [weak self] in self?.navigationController?.popViewController(animated: true) }
    }
}
