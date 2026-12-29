import UIKit

// 폴더 · 프로젝트의 아이콘(이모지 · 사진), 계정 폴더의 연락처, 메모 탭의 카톡 정리.

// MARK: - 아이콘

/// 이모지 · 사진 · 없으면 이름 첫 글자를 그리는 동그라미
final class AdmMarkView: UIView {
    private let side: CGFloat
    private let label = UILabel()
    private let photo = UIImageView()
    private var url: URL?

    init(side: CGFloat) {
        self.side = side
        super.init(frame: CGRect(x: 0, y: 0, width: side, height: side))
        backgroundColor = AdmTheme.fill
        layer.cornerRadius = side / 2
        clipsToBounds = true
        isUserInteractionEnabled = false
        label.textAlignment = .center
        photo.contentMode = .scaleAspectFill
        admPin(label)
        admPin(photo)
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([widthAnchor.constraint(equalToConstant: side), heightAnchor.constraint(equalToConstant: side)])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func show(_ name: String, icon: String?) {
        let emoji = icon?.count == 1
        label.text = emoji ? icon : String(name.prefix(1))
        label.font = .systemFont(ofSize: side * (emoji ? 0.54 : 0.36), weight: .semibold)
        label.textColor = AdmTheme.inkSoft
        photo.image = nil
        url = emoji ? nil : AdmAPI.imageURL(icon)
        guard let url else { return }
        if let hit = AdmImageCache.cached(url) { return photo.image = hit }
        Task { @MainActor [weak self] in
            let image = await AdmImageCache.load(url)
            if self?.url == url { self?.photo.image = image }
        }
    }
}

enum AdmMark {
    /// 줄 앞에 놓을 작은 그림(사진은 받은 뒤 loaded)
    static func image(_ icon: String?, side: CGFloat = AdmMetric.icon, loaded: @escaping () -> Void) -> UIImage? {
        guard let icon, !icon.isEmpty else { return nil }
        let box = CGRect(x: 0, y: 0, width: side, height: side)
        func draw(_ body: @escaping () -> Void) -> UIImage { UIGraphicsImageRenderer(size: box.size).image { _ in body() }.withRenderingMode(.alwaysOriginal) }
        if icon.count == 1 {
            return draw {
                let s = NSAttributedString(string: icon, attributes: [.font: UIFont.systemFont(ofSize: side * 0.84)]), size = s.size()
                s.draw(at: CGPoint(x: (side - size.width) / 2, y: (side - size.height) / 2))
            }
        }
        guard let url = AdmAPI.imageURL(icon) else { return nil }
        if let photo = AdmImageCache.cached(url) {
            return draw {
                UIBezierPath(ovalIn: box).addClip()
                let k = max(side / max(photo.size.width, 1), side / max(photo.size.height, 1)), w = photo.size.width * k, h = photo.size.height * k
                photo.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
            }
        }
        Task { @MainActor in if await AdmImageCache.load(url) != nil { loaded() } }
        return nil
    }

    /// 아이콘 바꾸기 메뉴. pick(nil) = 지우기
    static func menu(has: Bool, from host: UIViewController, pick: @escaping (String?) -> Void) -> UIMenu {
        UIMenu(title: "아이콘", image: UIImage(systemName: "face.smiling"), children: [
            UIAction(title: "이모지", image: UIImage(systemName: "face.smiling")) { [weak host] _ in
                let picker = AdmEmojiPicker(pick: pick), nav = UINavigationController(rootViewController: picker)
                nav.sheetPresentationController?.detents = [.medium(), .large()]
                nav.sheetPresentationController?.prefersGrabberVisible = true
                host?.present(nav, animated: true)
            },
            UIAction(title: "사진", image: UIImage(systemName: "photo")) { [weak host] _ in
                guard let host else { return }
                AdmPhotoPicker.pick(from: host) { [weak host] image in
                    var url = ""
                    host?.admRun(nil, { url = try await AdmAPI.upload(image.admSquare(256), folder: "avatar") }, then: { pick(url) })
                }
            },
        ] + (has ? [UIAction(title: "지우기", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in pick(nil) }] : []))
    }
}

extension UIImage {
    /// 가운데를 정사각으로 잘라 줄인다
    func admSquare(_ side: CGFloat) -> UIImage {
        let k = max(side / max(size.width, 1), side / max(size.height, 1)), w = size.width * k, h = size.height * k
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h)) }
    }
}

/// 이모지 글쇠판이 먼저 뜨는 칸
private final class AdmEmojiField: UITextField {
    override var textInputContextIdentifier: String? { "" }
    override var textInputMode: UITextInputMode? { UITextInputMode.activeInputModes.first { $0.primaryLanguage == "emoji" } ?? super.textInputMode }
}

final class AdmEmojiPicker: UIViewController, UICollectionViewDataSource, UICollectionViewDelegate {
    private let pick: (String?) -> Void
    private let field = AdmEmojiField()

    init(pick: @escaping (String?) -> Void) {
        self.pick = pick
        super.init(nibName: nil, bundle: nil)
        title = "이모지"
        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .close, primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) })
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(1 / 8), heightDimension: .fractionalHeight(1)))
        let row = NSCollectionLayoutGroup.horizontal(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(48)), subitems: [item])
        let section = NSCollectionLayoutSection(group: row)
        section.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 12, bottom: 24, trailing: 12)
        let grid = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewCompositionalLayout(section: section))
        grid.backgroundColor = .clear
        grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "e")
        grid.dataSource = self
        grid.delegate = self
        grid.keyboardDismissMode = .onDrag
        field.attributedPlaceholder = NSAttributedString(string: "글쇠판에서 고르기", attributes: [.foregroundColor: AdmTheme.inkMuted])
        field.font = AdmType.body
        field.addAction(UIAction { [weak self] _ in
            if let c = self?.field.text?.last, c.isEmoji { self?.done(String(c)) } else { self?.field.text = "" }
        }, for: .editingChanged)
        let box = AdmGlass.panel(radius: AdmMetric.inputR)
        box.contentView.admPin(field, UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14))
        [box, grid].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }
        NSLayoutConstraint.activate([
            box.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            box.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: AdmMetric.side),
            box.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -AdmMetric.side),
            box.heightAnchor.constraint(equalToConstant: AdmMetric.inputH),
            grid.topAnchor.constraint(equalTo: box.bottomAnchor, constant: 4),
            grid.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            grid.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func done(_ emoji: String) {
        UISelectionFeedbackGenerator().selectionChanged()
        dismiss(animated: true) { [pick] in pick(emoji) }
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { admEmojis.count }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "e", for: indexPath)
        var c = UIListContentConfiguration.cell()
        c.text = admEmojis[indexPath.item]
        c.textProperties.font = .systemFont(ofSize: 28)
        c.textProperties.alignment = .center
        c.directionalLayoutMargins = .zero
        cell.contentConfiguration = c
        return cell
    }
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) { done(admEmojis[indexPath.item]) }
}

/// 상세 맨 위 큰 아이콘 — 누르면 바꾸는 메뉴
final class AdmMarkCell: UITableViewCell, AdmCardless {
    private let mark = AdmMarkView(side: 72)
    private let button = UIButton(type: .custom)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        contentView.addSubview(mark)
        mark.admPin(button)
        mark.isUserInteractionEnabled = true
        button.showsMenuAsPrimaryAction = true
        button.accessibilityLabel = "아이콘 바꾸기"
        NSLayoutConstraint.activate([
            mark.centerXAnchor.constraint(equalTo: contentView.safeAreaLayoutGuide.centerXAnchor),
            mark.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            mark.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(_ name: String, icon: String?, menu: UIMenu) {
        mark.show(name, icon: icon)
        button.menu = menu
    }
}

// MARK: - 연락처

struct AdmWorkContact {
    let id: Int
    let folderId: Int
    let name: String
    let role: String
    let phone: String
    let email: String
    let memo: String

    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0
        folderId = j["client_id"].int ?? 0
        name = j["name"].str
        role = j["role"].str
        phone = j["phone"].str
        email = j["email"].str
        memo = j["memo"].str
    }

    var title: String { [name, phone, email].first { !$0.isEmpty } ?? "이름 없음" }
}

extension AdmWorkActions {
    static func newContact(folder: AdmWorkFolder?, from host: UIViewController) {
        guard let work = AdmWork.latest else { return }
        guard let folder else {
            guard !work.accountFolders.isEmpty else { return AdmFolderKind.account.add(from: host) }
            return OLPopup.menu("어느 폴더에 넣을까요?", message: nil, items: work.accountFolders.map { f in
                OLPopup.MenuItem(f.name) { [weak host] in if let host { newContact(folder: f, from: host) } }
            }, cancel: "취소", from: host)
        }
        OLPopup.prompt("새 연락처", message: folder.name, fields: [
            OLPopup.Field("이름"), OLPopup.Field("직함"), OLPopup.Field("전화번호", keyboard: .phonePad), OLPopup.Field("이메일", keyboard: .emailAddress),
        ], confirm: "추가", cancel: "취소", from: host, onCancel: nil) { [weak host] v in
            let body = Dictionary(uniqueKeysWithValues: zip(["name", "role", "phone", "email"], v.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }))
            guard ["name", "phone", "email"].contains(where: { !(body[$0] ?? "").isEmpty }) else { return }
            host?.admRun("추가했어요", { try await AdmAPI.call("POST", "clients/\(folder.id)/contacts", body: body) }, then: { AdmWork.changed() })
        }
    }

    static func reach(_ scheme: String, _ to: String) {
        let clean = scheme == "mailto" ? to : to.filter { $0.isNumber || $0 == "+" }
        if !clean.isEmpty, let url = URL(string: "\(scheme):\(clean)") { UIApplication.shared.open(url) }
    }

    static func deleteContact(_ c: AdmWorkContact, from host: UIViewController?, then: (() -> Void)? = nil) {
        host?.admConfirmDelete("연락처를 지울까요?", message: [c.title, c.role].filter { !$0.isEmpty }.joined(separator: " · ")) { [weak host] in
            host?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "contacts/\(c.id)") }, then: {
                then?()
                AdmWork.changed()
            })
        }
    }

    static func contactMenu(_ c: AdmWorkContact, from host: UIViewController) -> UIMenu {
        func copy(_ title: String, _ value: String) -> UIAction? {
            value.isEmpty ? nil : UIAction(title: "\(title) 복사", image: UIImage(systemName: "doc.on.doc")) { _ in
                UIPasteboard.general.string = value
                OLToast.show("\(title)를 복사했어요".replacingOccurrences(of: "메일를", with: "메일을"), kind: .success)
            }
        }
        let move = UIMenu(title: "폴더 옮기기", image: UIImage(systemName: "folder"), children: (AdmWork.latest?.accountFolders ?? []).map { f in
            UIAction(title: f.name, state: f.id == c.folderId ? .on : .off) { [weak host] _ in
                host?.admRun(nil, { try await AdmAPI.call("PATCH", "contacts/\(c.id)", body: ["client_id": f.id]) }, then: { AdmWork.changed() })
            }
        })
        return UIMenu(children: [copy("전화번호", c.phone), copy("메일", c.email)].compactMap { $0 } + [move, UIMenu(options: .displayInline, children: [
            UIAction(title: "삭제", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak host] _ in deleteContact(c, from: host) },
        ])])
    }
}

/// 사람 한 줄 — 계정 줄과 다르게 얼굴 동그라미가 있고 그 자리에서 전화·문자·메일
final class AdmContactCell: UITableViewCell {
    static let id = "AdmContactCell"
    private let face = AdmFaceView()
    private let name = UILabel()
    private let reach = UILabel()
    private let folder = UILabel()
    private let buttons = UIStackView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        reach.font = AdmType.digits(AdmType.sub)
        reach.textColor = AdmTheme.ink
        folder.font = AdmType.caption
        folder.textColor = AdmTheme.inkMuted
        let texts = UIStackView(arrangedSubviews: [name, reach, folder])
        texts.axis = .vertical
        texts.spacing = 2
        buttons.spacing = 8
        let row = UIStackView(arrangedSubviews: [face, texts, buttons])
        row.spacing = 12
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12),
            row.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(_ c: AdmWorkContact, folder where_: String?, fresh: Bool) {
        face.show(c.title)
        let line = NSMutableAttributedString(string: c.title, attributes: [.font: AdmType.headline, .foregroundColor: fresh ? AdmTheme.brand : AdmTheme.ink])
        if !c.role.isEmpty { line.append(NSAttributedString(string: "  \(c.role)", attributes: [.font: AdmType.caption, .foregroundColor: AdmTheme.inkSoft])) }
        name.attributedText = line
        let second = [c.phone, c.email, c.memo].first { !$0.isEmpty && $0 != c.title } ?? ""
        reach.text = second.replacingOccurrences(of: "\n", with: " ")
        reach.textColor = second == c.memo ? AdmTheme.inkSoft : AdmTheme.ink
        reach.isHidden = second.isEmpty
        folder.text = where_
        folder.isHidden = where_ == nil
        buttons.arrangedSubviews.forEach { $0.removeFromSuperview() }
        var ways: [(String, String, String, String)] = []
        if !c.phone.isEmpty { ways += [("phone.fill", "전화 걸기", "tel", c.phone), ("message.fill", "문자 보내기", "sms", c.phone)] } else if !c.email.isEmpty { ways.append(("envelope.fill", "메일 쓰기", "mailto", c.email)) }
        for (icon, label, scheme, to) in ways {
            let b = UIButton(configuration: AdmGlass.config(icon: AdmGlass.symbol(icon, 14), side: 0), primaryAction: UIAction { _ in AdmWorkActions.reach(scheme, to) })
            b.accessibilityLabel = "\(c.title) \(label)"
            NSLayoutConstraint.activate([b.widthAnchor.constraint(equalToConstant: 40), b.heightAnchor.constraint(equalToConstant: 40)])
            buttons.addArrangedSubview(b)
        }
        buttons.isHidden = ways.isEmpty
    }
}

/// 이름 첫 글자 동그라미(44)
final class AdmFaceView: UILabel {
    init() {
        super.init(frame: .zero)
        font = .systemFont(ofSize: 17, weight: .semibold)
        textColor = AdmTheme.brand
        backgroundColor = AdmTheme.brandSoft
        textAlignment = .center
        layer.cornerRadius = 22
        clipsToBounds = true
        isAccessibilityElement = false
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([widthAnchor.constraint(equalToConstant: 44), heightAnchor.constraint(equalToConstant: 44)])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func show(_ name: String) { text = String(name.prefix(1)) }
}

final class AdminContactViewController: AdmAutosaveController {
    private enum Row { case tiles, folder, name, role, phone, email, memo, delete }
    private var contact: AdmWorkContact
    private var rows: [[Row]] = []

    init(contact: AdmWorkContact) {
        self.contact = contact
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
        guard let fresh = work.contacts.first(where: { $0.id == contact.id }) else {
            navigationController?.popViewController(animated: true)
            return
        }
        contact = fresh
        redraw()
    }

    override func rebuildRows() {
        title = contact.title
        rows = (contact.phone.isEmpty && contact.email.isEmpty ? [] : [[.tiles]]) + [[.folder, .name, .role], [.phone, .email], [.memo], [.delete]]
    }

    private func save(_ key: String, _ value: Any) {
        admRun(nil, { [contact] in try await AdmAPI.call("PATCH", "contacts/\(contact.id)", body: [key: value]) }, then: { [weak self] in
            self?.refresh(silent: true)
            AdmWork.changed()
        })
    }

    override func numberOfSections(in tableView: UITableView) -> Int { rows.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows[section].count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { rows[section].first == .memo ? "메모" : nil }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let c = contact
        switch rows[indexPath.section][indexPath.row] {
        case .tiles:
            let cell = themed(tableView.dequeueReusableCell(withIdentifier: "tiles", for: indexPath)) as! AdmTilesCell
            var tiles: [(title: String, icon: String, action: () -> Void)] = []
            if !c.phone.isEmpty {
                tiles.append(("전화", "phone.fill", { AdmWorkActions.reach("tel", c.phone) }))
                tiles.append(("문자", "message.fill", { AdmWorkActions.reach("sms", c.phone) }))
            }
            if !c.email.isEmpty { tiles.append(("메일", "envelope.fill", { AdmWorkActions.reach("mailto", c.email) })) }
            cell.configure(tiles)
            return cell
        case .folder:
            return choiceCell(indexPath, "폴더", options: (AdmWork.latest?.accountFolders ?? []).map { ("\($0.id)", $0.name, nil) }, current: "\(c.folderId)") { [weak self] in self?.save("client_id", Int($0) ?? 0) }
        case .name: return textCell(indexPath, "이름", value: c.name, placeholder: "없음") { [weak self] in self?.save("name", $0) }
        case .role: return textCell(indexPath, "직함", value: c.role, placeholder: "없음") { [weak self] in self?.save("role", $0) }
        case .phone: return textCell(indexPath, "전화번호", value: c.phone, placeholder: "없음", input: .phone) { [weak self] in self?.save("phone", $0) }
        case .email: return textCell(indexPath, "이메일", value: c.email, placeholder: "없음", input: .link) { [weak self] in self?.save("email", $0) }
        case .memo: return memoCell(indexPath, value: c.memo, placeholder: "메모") { [weak self] in self?.save("memo", $0) }
        case .delete: return actionCell(indexPath, "연락처 삭제", icon: "AdmBin", color: AdmTheme.danger)
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard rows[indexPath.section][indexPath.row] == .delete else { return }
        AdmWorkActions.deleteContact(contact, from: self) { [weak self] in self?.navigationController?.popViewController(animated: true) }
    }
}

// MARK: - 카톡 정리

struct AdmTalk {
    let id: Int
    let name: String
    let who: String
    let summary: String
    let todo: String
    let span: String

    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0
        name = j["name"].str
        who = j["who"].str
        summary = j["summary"].str
        todo = j["todo"].str
        span = j["span"].text ?? j["updated"].str
    }

    var whole: String { [name, who, summary, todo.isEmpty ? "" : "남은 일\n\(todo)"].filter { !$0.isEmpty }.joined(separator: "\n\n") }

    static func delete(_ t: AdmTalk, from host: UIViewController?, then: @escaping () -> Void) {
        host?.admConfirmDelete("카드를 지울까요?", message: "\(t.name) · 되돌릴 수 없어요.") { [weak host] in
            host?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "talks/\(t.id)") }, then: then)
        }
    }
}

/// 카톡 정리 화면 — 대화를 붙여 넣거나 파일·캡처를 넣으면 사람 카드가 생긴다. 같은 방이면 있던 카드에 이어 쓴다.
final class AdminTalksViewController: AdmAskController {
    init(paper: AdmPaper? = nil) {
        let list = AdminTalkTable()
        super.init(table: list, label: "카톡 대화 정리하기", hint: "카톡 대화나 내보낸 파일을 넣으세요")
        if let paper { bar.setPaper(paper) }
        bar.onSend = { [weak self, weak list] body in
            let r = try await AdmAPI.call("POST", "talks", body: body, timeout: 90)
            let id = r["id"].int ?? 0, before = r["before"], name = r["name"].str
            OLToast.show(before.exists ? "\(name) 카드에 이어 썼어요" : "\(name) 대화를 정리했어요", kind: .success)
            list?.refresh(silent: true)
            self?.bar.offerUndo {
                if before.exists {
                    try await AdmAPI.call("PATCH", "talks/\(id)", body: Dictionary(uniqueKeysWithValues: ["name", "who", "summary", "todo"].map { ($0, before[$0].str) }))
                } else {
                    try await AdmAPI.call("DELETE", "talks/\(id)")
                }
                list?.refresh(silent: true)
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}

final class AdminTalkTable: AdmTableController {
    private var talks: [AdmTalk] = []
    private var shown: [AdmTalk] = []
    private var query = ""

    init() {
        super.init(title: "카톡")
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.backButtonDisplayMode = .minimal
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var liveTables: Set<String>? { ["talk_notes"] }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(AdmTalkCell.self, forCellReuseIdentifier: AdmTalkCell.id)
        searchHead("검색") { [weak self] text in
            self?.query = text.lowercased()
            self?.rebuild()
        }
    }

    override func reload() async throws {
        talks = try await AdmAPI.call("GET", "phrases")["talks"].array.map(AdmTalk.init)
        rebuild()
    }

    private func rebuild() {
        shown = query.isEmpty ? talks : talks.filter { t in [t.name, t.who, t.summary, t.todo].contains { $0.lowercased().contains(query) } }
        showEmpty(shown.isEmpty ? (talks.isEmpty ? "정리한 대화가 없어요" : "검색 결과가 없어요") : nil, icon: "AdmTabMemoLine")
        tableView.reloadData()
    }

    override func numberOfSections(in tableView: UITableView) -> Int { shown.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 1 }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmTalkCell.id, for: indexPath)) as! AdmTalkCell
        cell.configure(shown[indexPath.section])
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        navigationController?.pushViewController(AdminTalkViewController(talk: shown[indexPath.section]), animated: true)
    }

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let t = shown[indexPath.section]
        return UISwipeActionsConfiguration(actions: [UIContextualAction(style: .destructive, title: "삭제") { [weak self] _, _, done in
            done(false)
            AdmTalk.delete(t, from: self) { self?.refresh(silent: true) }
        }])
    }
}

final class AdmTalkCell: UITableViewCell {
    static let id = "AdmTalkCell"
    private let face = AdmFaceView()
    private let name = UILabel()
    private let span = UILabel()
    private let who = UILabel()
    private let summary = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        name.font = AdmType.headline
        name.textColor = AdmTheme.ink
        span.font = AdmType.digits(AdmType.caption)
        span.textColor = AdmTheme.inkMuted
        who.numberOfLines = 3
        summary.numberOfLines = 4
        let title = UIStackView(arrangedSubviews: [name, span])
        title.axis = .vertical
        title.spacing = 2
        let head = UIStackView(arrangedSubviews: [face, title])
        head.spacing = 12
        head.alignment = .center
        let all = UIStackView(arrangedSubviews: [head, who, summary])
        all.axis = .vertical
        all.spacing = 8
        all.setCustomSpacing(12, after: head)
        all.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(all)
        NSLayoutConstraint.activate([
            all.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            all.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -16),
            all.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            all.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(_ t: AdmTalk) {
        face.show(t.name)
        name.text = t.name
        span.text = t.span
        func text(_ s: String, _ color: UIColor, _ weight: UIFont.Weight) -> NSAttributedString {
            let p = NSMutableParagraphStyle()
            p.lineSpacing = 3
            p.lineBreakMode = .byTruncatingTail
            p.lineBreakStrategy = .hangulWordPriority
            return NSAttributedString(string: s, attributes: [.font: UIFont.systemFont(ofSize: 15, weight: weight), .foregroundColor: color, .paragraphStyle: p])
        }
        who.attributedText = text(t.who, AdmTheme.ink, .medium)
        summary.attributedText = text(t.summary, AdmTheme.inkSoft, .regular)
        who.isHidden = t.who.isEmpty
        summary.isHidden = t.summary.isEmpty
    }
}

/// 카드 한 장 — AI 가 잘못 짚은 곳은 그 자리에서 고친다
final class AdminTalkViewController: AdmAutosaveController {
    private enum Row { case name, who, summary, todo, delete }
    private let rows: [Row] = [.name, .who, .summary, .todo, .delete]
    private var talk: AdmTalk

    init(talk: AdmTalk) {
        self.talk = talk
        super.init(title: talk.name)
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var liveTables: Set<String>? { ["talk_notes"] }

    override func viewDidLoad() {
        super.viewDidLoad()
        registerWorkCells()
        let copy = UIBarButtonItem(image: UIImage(systemName: "doc.on.doc"), primaryAction: UIAction { [weak self] _ in
            UIPasteboard.general.string = self?.talk.whole
            OLToast.show("복사했어요", kind: .success)
        })
        copy.accessibilityLabel = "복사"
        copy.tintColor = AdmTheme.ink
        navigationItem.rightBarButtonItem = copy
        redraw()
    }

    override func reload() async throws {
        guard let fresh = try await AdmAPI.call("GET", "phrases")["talks"].array.map(AdmTalk.init).first(where: { $0.id == talk.id }) else {
            navigationController?.popViewController(animated: true)
            return
        }
        talk = fresh
        title = fresh.name
        redraw()
    }

    private func save(_ key: String, _ value: String) {
        admRun(nil, { [talk] in try await AdmAPI.call("PATCH", "talks/\(talk.id)", body: [key: value]) }, then: { [weak self] in self?.refresh(silent: true) })
    }

    override func numberOfSections(in tableView: UITableView) -> Int { rows.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 1 }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch rows[section] {
        case .who: return "어떤 사람"
        case .summary: return "오간 이야기"
        case .todo: return "남은 일"
        default: return nil
        }
    }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? { rows[section] == .name ? talk.span : nil }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch rows[indexPath.section] {
        case .name: return textCell(indexPath, "이름", value: talk.name) { [weak self] in self?.save("name", $0) }
        case .who: return memoCell(indexPath, value: talk.who, placeholder: "") { [weak self] in self?.save("who", $0) }
        case .summary: return memoCell(indexPath, value: talk.summary, placeholder: "") { [weak self] in self?.save("summary", $0) }
        case .todo: return memoCell(indexPath, value: talk.todo, placeholder: "없음") { [weak self] in self?.save("todo", $0) }
        case .delete: return actionCell(indexPath, "카드 삭제", icon: "AdmBin", color: AdmTheme.danger)
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard rows[indexPath.section] == .delete else { return }
        AdmTalk.delete(talk, from: self) { [weak self] in self?.navigationController?.popViewController(animated: true) }
    }
}

extension AdmTableController {
    /// 표 맨 위 찾기 칸
    func searchHead(_ placeholder: String, onChange: @escaping (String) -> Void) {
        let search = AdmSearchBox(placeholder, onChange: onChange)
        let head = UIView(frame: CGRect(x: 0, y: 0, width: tableView.bounds.width, height: AdmMetric.inputH + 12))
        head.autoresizingMask = .flexibleWidth
        search.translatesAutoresizingMaskIntoConstraints = false
        head.addSubview(search)
        NSLayoutConstraint.activate([
            search.topAnchor.constraint(equalTo: head.topAnchor, constant: 4),
            search.heightAnchor.constraint(equalToConstant: AdmMetric.inputH),
            search.leadingAnchor.constraint(equalTo: head.safeAreaLayoutGuide.leadingAnchor, constant: AdmMetric.side),
            search.trailingAnchor.constraint(equalTo: head.safeAreaLayoutGuide.trailingAnchor, constant: -AdmMetric.side),
        ])
        tableView.tableHeaderView = head
    }
}
