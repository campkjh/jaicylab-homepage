import UIKit

// 팀 어드민 '메모' 탭(웹 /admin/phrases 자주 쓰는 말) — 모양은 iPhone 기본 메모 앱 갤러리 보기(사장 녹화 261209):
// 큰 제목 '메모' + 'N개의 메모' · 날짜 섹션(오늘·어제·이전 7일·이전 30일·N월) · 3열 미리보기 카드 · 떠 있는 유리 검색 알약 + 새 메모 ·
// '…' = 목록으로 보기 / 메모 선택 · 선택 모드(노란 ✓·전체 선택·삭제) · 카드 누르면 전체 화면 편집(첫 줄 = 제목, 자동 저장).
// 데이터 = /api/admin/app/phrases (웹과 같은 quick_phrases 표 · 제목 = label · 본문 = body).

struct AdmMemo {
    let id: Int
    var label: String?
    var body: String
    let createdBy: String?
    let created: Date

    init(_ j: AdmJSON) {
        id = j["id"].int ?? 0
        label = j["label"].text
        body = j["body"].str
        createdBy = j["created_by"].text
        created = AdmMemo.parse(j["created_iso"].text) ?? AdmMemo.parse(j["created_at"].text) ?? Date()
    }

    /// 편집 화면에 펼칠 글(제목이 본문 첫 줄과 다르면 제목을 첫 줄로)
    var text: String {
        guard let label, !label.isEmpty else { return body }
        let first = body.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        return first.trimmingCharacters(in: .whitespaces) == label.trimmingCharacters(in: .whitespaces) ? body : label + "\n" + body
    }

    var title: String {
        if let label, !label.trimmingCharacters(in: .whitespaces).isEmpty { return label }
        return body.split(separator: "\n").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? "새로운 메모"
    }

    private static let iso: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Seoul")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f
    }()

    static func parse(_ s: String?) -> Date? {
        guard let s else { return nil }
        if let d = iso.date(from: s) { return d }
        return AdmTheme.dayFormatter.date(from: String(s.prefix(10)))
    }
}

/// 메모 앱 날짜 규칙(서울 기준)
enum AdmMemoDate {
    static var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Seoul")!
        c.locale = Locale(identifier: "ko_KR")
        return c
    }()

    private static func days(_ d: Date, _ now: Date) -> Int {
        cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: now)).day ?? 0
    }

    /// 섹션: 오늘 · 어제 · 이전 7일 · 이전 30일 · N월(해가 다르면 YYYY년 N월) — 정렬 열쇠도 같이
    static func section(_ d: Date, now: Date = Date()) -> (key: String, title: String) {
        let n = days(d, now)
        if n <= 0 { return ("0", "오늘") }
        if n == 1 { return ("1", "어제") }
        if n <= 7 { return ("2", "이전 7일") }
        if n <= 30 { return ("3", "이전 30일") }
        let y = cal.component(.year, from: d)
        let m = cal.component(.month, from: d)
        let title = y == cal.component(.year, from: now) ? "\(m)월" : "\(y)년 \(m)월"
        return (String(format: "4-%04d-%02d", 9999 - y, 99 - m), title)
    }

    /// 카드 날짜 줄: 오늘 = 시각 · 어제 · 7일 안 = 요일 · 그 외 YYYY. M. D.
    static func label(_ d: Date, now: Date = Date()) -> String {
        let n = days(d, now)
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.timeZone = cal.timeZone
        switch n {
        case ...0: f.dateFormat = "a h:mm"
        case 1: return "어제"
        case 2...7: f.dateFormat = "EEEE"
        default: f.dateFormat = "yyyy. M. d."
        }
        return f.string(from: d)
    }
}

enum AdmMemoStyle {
    /// 메모 앱 강조색(노랑 — 다크도 같은 색)
    static let yellow = UIColor(admHex: 0xF2B705)
    static let thumb = AdmTheme.dyn(0x172038, 0xFFFFFF)

    /// 유리 알약 판(검색·도구)
    static func glassView() -> UIVisualEffectView {
        let v: UIVisualEffectView
        if #available(iOS 26.0, *) {
            let g = UIGlassEffect()
            g.isInteractive = true
            v = UIVisualEffectView(effect: g)
            v.cornerConfiguration = .capsule()
        } else {
            v = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
            v.layer.cornerRadius = 24
            v.layer.cornerCurve = .continuous
            v.clipsToBounds = true
        }
        return v
    }

    /// 유리 동그라미 단추(새 메모·휴지통)
    static func circleButton(_ icon: String, label: String, action: @escaping () -> Void) -> UIButton {
        var c: UIButton.Configuration
        if #available(iOS 26.0, *) { c = .glass() } else {
            c = .filled()
            c.baseBackgroundColor = AdmTheme.dyn(0x1E2740, 0xFFFFFF, darkAlpha: 0.92, lightAlpha: 0.94)
        }
        c.cornerStyle = .capsule
        c.image = AdmTheme.icon(icon)
        c.baseForegroundColor = AdmTheme.ink
        c.contentInsets = .zero
        let b = UIButton(configuration: c)
        b.accessibilityLabel = label
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }

    /// 머리 노란 ✓(끝내기)
    static func doneItem(target: Any, action: Selector) -> UIBarButtonItem {
        let item = UIBarButtonItem(image: AdmTheme.icon("AdmCheck"), style: .plain, target: target, action: action)
        if #available(iOS 26.0, *) {
            item.style = .prominent
        }
        item.tintColor = yellow
        item.accessibilityLabel = "완료"
        return item
    }
}

// MARK: - 목록(갤러리·목록 보기)

final class AdminMemoViewController: UIViewController, Reselectable, UICollectionViewDataSource, UICollectionViewDelegate, UITextFieldDelegate {
    private var memos: [AdmMemo] = []
    private var sections: [(title: String, items: [AdmMemo])] = []
    private var query = ""
    private var listMode = UserDefaults.standard.bool(forKey: "AdmMemoListMode")
    private var selecting = false
    private var picked = Set<Int>()

    private var collection: UICollectionView!
    private let searchPill = AdmMemoStyle.glassView()
    private let searchField = UITextField()
    private var composeButton: UIButton!
    private var trashButton: UIButton!
    private let emptyLabel = UILabel()
    private var timer: Timer?
    private var loading = false
    private var hasLoaded = false

    init() {
        super.init(nibName: nil, bundle: nil)
        title = "메모"
        navigationItem.largeTitleDisplayMode = .always
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AdmTheme.canvas
        collection = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
        collection.backgroundColor = .clear
        collection.alwaysBounceVertical = true
        collection.keyboardDismissMode = .interactive
        collection.dataSource = self
        collection.delegate = self
        collection.allowsMultipleSelection = false
        collection.register(AdmMemoCardCell.self, forCellWithReuseIdentifier: AdmMemoCardCell.id)
        collection.register(AdmMemoRowCell.self, forCellWithReuseIdentifier: AdmMemoRowCell.id)
        collection.register(AdmMemoHeader.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: AdmMemoHeader.id)
        collection.contentInset.bottom = 88
        let refresh = UIRefreshControl()
        refresh.tintColor = AdmTheme.inkMuted
        refresh.addAction(UIAction { [weak self] _ in self?.refresh(silent: false) }, for: .valueChanged)
        collection.refreshControl = refresh
        let press = UILongPressGestureRecognizer(target: self, action: #selector(longPressed(_:)))
        collection.addGestureRecognizer(press)
        collection.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collection)

        emptyLabel.text = "메모가 없어요\n오른쪽 아래 연필을 눌러 새 메모를 적어 보세요."
        emptyLabel.numberOfLines = 0
        emptyLabel.textAlignment = .center
        emptyLabel.font = AdmType.sub
        emptyLabel.textColor = AdmTheme.inkMuted
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        // 떠 있는 유리 검색 알약 + 새 메모
        let glass = UIImageView(image: AdmTheme.icon("AdmSearch"))
        glass.tintColor = AdmTheme.inkMuted
        glass.contentMode = .scaleAspectFit
        searchField.placeholder = "검색"
        searchField.font = AdmType.body
        searchField.textColor = AdmTheme.ink
        searchField.returnKeyType = .search
        searchField.clearButtonMode = .whileEditing
        searchField.delegate = self
        searchField.addAction(UIAction { [weak self] _ in self?.searchChanged() }, for: .editingChanged)
        let row = UIStackView(arrangedSubviews: [glass, searchField])
        row.spacing = 8
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        searchPill.contentView.addSubview(row)
        searchPill.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(searchPill)
        composeButton = AdmMemoStyle.circleButton("AdmPencil", label: "새 메모") { [weak self] in self?.compose() }
        trashButton = AdmMemoStyle.circleButton("AdmBin", label: "고른 메모 삭제") { [weak self] in self?.deletePicked() }
        trashButton.isHidden = true
        [composeButton, trashButton].forEach {
            $0!.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0!)
        }
        let h = AdmMetric.buttonH - 4
        NSLayoutConstraint.activate([
            collection.topAnchor.constraint(equalTo: view.topAnchor),
            collection.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            collection.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            collection.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            emptyLabel.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor, constant: AdmMetric.inset),
            glass.widthAnchor.constraint(equalToConstant: 18),
            glass.heightAnchor.constraint(equalToConstant: 18),
            row.leadingAnchor.constraint(equalTo: searchPill.contentView.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: searchPill.contentView.trailingAnchor, constant: -12),
            row.centerYAnchor.constraint(equalTo: searchPill.contentView.centerYAnchor),
            searchPill.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: AdmMetric.side),
            searchPill.trailingAnchor.constraint(equalTo: composeButton.leadingAnchor, constant: -10),
            searchPill.heightAnchor.constraint(equalToConstant: h),
            searchPill.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -10),
            composeButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -AdmMetric.side),
            composeButton.centerYAnchor.constraint(equalTo: searchPill.centerYAnchor),
            composeButton.widthAnchor.constraint(equalToConstant: h),
            composeButton.heightAnchor.constraint(equalToConstant: h),
            trashButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -AdmMetric.side),
            trashButton.centerYAnchor.constraint(equalTo: searchPill.centerYAnchor),
            trashButton.widthAnchor.constraint(equalToConstant: h),
            trashButton.heightAnchor.constraint(equalToConstant: h),
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(liveChanged(_:)), name: .admLiveChanged, object: nil)
        updateHead()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.navigationBar.prefersLargeTitles = true
        refresh(silent: hasLoaded)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        timer?.invalidate()
        timer = nil
    }

    deinit {
        timer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    func reselect() {
        if selecting { endSelecting() }
        collection.setContentOffset(CGPoint(x: 0, y: -collection.adjustedContentInset.top), animated: true)
    }

    private func tick() {
        guard UIApplication.shared.applicationState == .active, presentedViewController == nil, view.window != nil,
              !selecting, !searchField.isFirstResponder, !collection.isDragging else { return }
        refresh(silent: true)
    }

    @objc private func becameActive() {
        guard view.window != nil, hasLoaded else { return }
        refresh(silent: true)
    }

    /// 실시간 — 남이 메모를 고치면 바로(쓰는 중·고르는 중이면 tick 이 건너뜀)
    @objc private func liveChanged(_ note: Notification) {
        guard let changed = note.userInfo?["tables"] as? Set<String>, changed.contains("quick_phrases"), hasLoaded else { return }
        tick()
    }

    // MARK: 머리

    private func updateHead() {
        let count = "\(memos.count)개의 메모"
        if selecting {
            navigationItem.title = "\(picked.count)개 선택됨"
            let all = !shownIDs.isEmpty && picked.isSuperset(of: shownIDs)
            navigationItem.leftBarButtonItem = UIBarButtonItem(title: all ? "전체 선택 해제" : "전체 선택", style: .plain, target: self, action: #selector(toggleAll))
            navigationItem.rightBarButtonItems = [AdmMemoStyle.doneItem(target: self, action: #selector(endSelectingTapped))]
        } else {
            navigationItem.title = "메모"
            navigationItem.leftBarButtonItem = nil
            let more = UIBarButtonItem(title: nil, image: AdmTheme.icon("AdmDots"), primaryAction: nil, menu: moreMenu())
            more.accessibilityLabel = "더 보기"
            navigationItem.rightBarButtonItems = [more]
        }
        if #available(iOS 26.0, *) { navigationItem.subtitle = count }
    }

    private func moreMenu() -> UIMenu {
        UIMenu(children: [
            UIAction(title: listMode ? "갤러리로 보기" : "목록으로 보기", image: UIImage(systemName: listMode ? "square.grid.2x2" : "list.bullet")) { [weak self] _ in
                self?.toggleListMode()
            },
            UIAction(title: "메모 선택", image: UIImage(systemName: "checkmark.circle")) { [weak self] _ in self?.startSelecting() },
        ])
    }

    private func toggleListMode() {
        listMode.toggle()
        UserDefaults.standard.set(listMode, forKey: "AdmMemoListMode")
        UISelectionFeedbackGenerator().selectionChanged()
        collection.setCollectionViewLayout(makeLayout(), animated: false)
        collection.reloadData()
        updateHead()
    }

    // MARK: 선택 모드

    private var shownIDs: Set<Int> { Set(sections.flatMap { $0.items.map(\.id) }) }

    private func startSelecting() {
        selecting = true
        picked.removeAll()
        searchField.resignFirstResponder()
        searchPill.isHidden = true
        composeButton.isHidden = true
        trashButton.isHidden = false
        trashButton.isEnabled = false
        collection.reloadData()
        updateHead()
    }

    @objc private func endSelectingTapped() { endSelecting() }

    private func endSelecting() {
        selecting = false
        picked.removeAll()
        searchPill.isHidden = false
        composeButton.isHidden = false
        trashButton.isHidden = true
        collection.reloadData()
        updateHead()
    }

    @objc private func toggleAll() {
        let ids = shownIDs
        if picked.isSuperset(of: ids) { picked.removeAll() } else { picked = ids }
        UISelectionFeedbackGenerator().selectionChanged()
        trashButton.isEnabled = !picked.isEmpty
        collection.reloadData()
        updateHead()
    }

    private func deletePicked() {
        let ids = Array(picked)
        guard !ids.isEmpty else { return }
        OLPopup.confirm("메모 \(ids.count)개를 지울까요?", message: "웹 '자주 쓰는 말'에서도 지워져요.", confirm: "삭제", cancel: "취소", destructive: true, from: self, onCancel: nil) { [weak self] in
            self?.admRun("지웠어요", {
                for id in ids { try await AdmAPI.call("DELETE", "phrases/\(id)") }
            }, then: {
                self?.endSelecting()
                self?.refresh(silent: true)
            })
        }
    }

    // MARK: 불러오기 · 거르기

    func refresh(silent: Bool) {
        guard !loading else {
            collection.refreshControl?.endRefreshing()
            return
        }
        loading = true
        Task { @MainActor in
            defer {
                loading = false
                collection.refreshControl?.endRefreshing()
            }
            do {
                let json = try await AdmAPI.call("GET", "phrases")
                memos = json["phrases"].array.map(AdmMemo.init).sorted { $0.created > $1.created }
                hasLoaded = true
                rebuild()
            } catch {
                admHandle(error, silent: silent && hasLoaded)
            }
        }
    }

    private func searchChanged() {
        query = searchField.text ?? ""
        rebuild()
    }

    private func rebuild() {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let list = q.isEmpty ? memos : memos.filter { $0.title.lowercased().contains(q) || $0.body.lowercased().contains(q) }
        var keys: [String] = []
        var groups: [String: (String, [AdmMemo])] = [:]
        for m in list {
            let s = AdmMemoDate.section(m.created)
            if groups[s.key] == nil {
                keys.append(s.key)
                groups[s.key] = (s.title, [])
            }
            groups[s.key]?.1.append(m)
        }
        sections = keys.sorted().compactMap { k in groups[k].map { (title: $0.0, items: $0.1) } }
        picked = picked.intersection(Set(memos.map(\.id)))
        emptyLabel.text = q.isEmpty ? "메모가 없어요\n오른쪽 아래 연필을 눌러 새 메모를 적어 보세요." : "‘\(query)’ 메모가 없어요"
        emptyLabel.isHidden = !sections.isEmpty
        collection.reloadData()
        updateHead()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

    // MARK: 배치(3열 격자 · 목록 줄)

    private func makeLayout() -> UICollectionViewLayout {
        let list = listMode
        return UICollectionViewCompositionalLayout { _, env in
            let side = AdmMetric.side
            let section: NSCollectionLayoutSection
            if list {
                let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .estimated(68)))
                let group = NSCollectionLayoutGroup.vertical(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .estimated(68)), subitems: [item])
                section = NSCollectionLayoutSection(group: group)
                section.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: side, bottom: 12, trailing: side)
            } else {
                let gap: CGFloat = 12
                let width = (env.container.effectiveContentSize.width - side * 2 - gap * 2) / 3
                let thumbH = (width * 0.75).rounded()
                let height = thumbH + 8 + 36 + 18 + 18 + 4
                let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .absolute(width), heightDimension: .absolute(height)))
                let group = NSCollectionLayoutGroup.horizontal(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(height)), subitems: [item, item, item])
                group.interItemSpacing = .fixed(gap)
                section = NSCollectionLayoutSection(group: group)
                section.interGroupSpacing = 18
                section.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: side, bottom: 20, trailing: side)
            }
            let header = NSCollectionLayoutBoundarySupplementaryItem(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(44)),
                                                                     elementKind: UICollectionView.elementKindSectionHeader, alignment: .top)
            section.boundarySupplementaryItems = [header]
            return section
        }
    }

    func numberOfSections(in collectionView: UICollectionView) -> Int { sections.count }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { sections[section].items.count }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        let header = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: AdmMemoHeader.id, for: indexPath) as! AdmMemoHeader
        header.label.text = sections[indexPath.section].title
        return header
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let m = sections[indexPath.section].items[indexPath.item]
        let on = picked.contains(m.id)
        if listMode {
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: AdmMemoRowCell.id, for: indexPath) as! AdmMemoRowCell
            let rows = sections[indexPath.section].items.count
            cell.configure(m, selecting: selecting, picked: on, first: indexPath.item == 0, last: indexPath.item == rows - 1)
            return cell
        }
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: AdmMemoCardCell.id, for: indexPath) as! AdmMemoCardCell
        cell.configure(m, selecting: selecting, picked: on)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false)
        let m = sections[indexPath.section].items[indexPath.item]
        if selecting {
            if picked.contains(m.id) { picked.remove(m.id) } else { picked.insert(m.id) }
            UISelectionFeedbackGenerator().selectionChanged()
            trashButton.isEnabled = !picked.isEmpty
            collectionView.reloadItems(at: [indexPath])
            updateHead()
            return
        }
        open(m)
    }

    /// 길게 누르면 복사·삭제(웹 '자주 쓰는 말' 카드 복사와 같은 쓰임)
    @objc private func longPressed(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, !selecting, let ip = collection.indexPathForItem(at: g.location(in: collection)) else { return }
        let m = sections[ip.section].items[ip.item]
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        OLPopup.menu(m.title, message: nil, items: [
            OLPopup.MenuItem("본문 복사", symbol: "doc.on.doc") {
                UIPasteboard.general.string = m.body
                OLToast.show("복사했어요", kind: .success)
            },
            OLPopup.MenuItem("열기", symbol: "square.and.pencil") { [weak self] in self?.open(m) },
            OLPopup.MenuItem("삭제", symbol: "trash", destructive: true) { [weak self] in
                self?.admConfirmDelete("메모를 지울까요?", message: m.title) {
                    self?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "phrases/\(m.id)") }, then: { self?.refresh(silent: true) })
                }
            },
        ], cancel: "닫기", from: self)
    }

    // MARK: 편집

    private func open(_ m: AdmMemo) {
        let editor = AdminMemoEditorViewController(memo: m)
        editor.onChange = { [weak self] in self?.refresh(silent: true) }
        navigationController?.pushViewController(editor, animated: true)
    }

    private func compose() {
        let editor = AdminMemoEditorViewController(memo: nil)
        editor.onChange = { [weak self] in self?.refresh(silent: true) }
        navigationController?.pushViewController(editor, animated: true)
    }
}

// MARK: - 섹션 제목

final class AdmMemoHeader: UICollectionReusableView {
    static let id = "AdmMemoHeader"
    let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.font = AdmType.title
        label.textColor = AdmTheme.ink
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}

// MARK: - 갤러리 카드(미리보기 + 제목 2줄 · 날짜 · 폴더)

final class AdmMemoCardCell: UICollectionViewCell {
    static let id = "AdmMemoCardCell"
    private let thumb = UIView()
    private let preview = UILabel()
    private let check = UIImageView()
    private let titleLabel = UILabel()
    private let dateLabel = UILabel()
    private let folder = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        thumb.backgroundColor = AdmMemoStyle.thumb
        thumb.layer.cornerRadius = 10
        thumb.layer.cornerCurve = .continuous
        thumb.layer.shadowColor = UIColor.black.cgColor
        thumb.layer.shadowOpacity = 0.06
        thumb.layer.shadowRadius = 3
        thumb.layer.shadowOffset = CGSize(width: 0, height: 1)
        preview.numberOfLines = 0
        preview.lineBreakMode = .byCharWrapping
        preview.textColor = AdmTheme.ink.withAlphaComponent(0.8)
        // 미리보기 = 본문을 줄여 그린 '그림'(글자 계층 밖 · 메모 앱 썸네일과 같은 크기)
        preview.font = .systemFont(ofSize: 7, weight: .medium)
        preview.clipsToBounds = true
        thumb.addSubview(preview)
        check.contentMode = .scaleAspectFit
        titleLabel.font = AdmType.chip
        titleLabel.textColor = AdmTheme.ink
        titleLabel.numberOfLines = 2
        titleLabel.textAlignment = .center
        titleLabel.lineBreakMode = .byTruncatingTail
        dateLabel.font = AdmType.caption
        dateLabel.textColor = AdmTheme.inkMuted
        dateLabel.textAlignment = .center
        folder.textAlignment = .center
        [thumb, check, titleLabel, dateLabel, folder].forEach { contentView.addSubview($0) }
        admObserveTraits { $0.setNeedsLayout() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private var isPicked = false

    func configure(_ m: AdmMemo, selecting: Bool, picked: Bool) {
        preview.text = m.text
        titleLabel.text = m.title
        dateLabel.text = AdmMemoDate.label(m.created)
        let attach = NSTextAttachment()
        attach.image = UIImage(systemName: "folder", withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .regular))?.withTintColor(AdmTheme.inkMuted, renderingMode: .alwaysOriginal)
        let line = NSMutableAttributedString(attachment: attach)
        line.append(NSAttributedString(string: " 메모", attributes: [.font: AdmType.caption, .foregroundColor: AdmTheme.inkMuted]))
        folder.attributedText = line
        isPicked = picked
        check.isHidden = !selecting
        check.image = picked ? UIImage(systemName: "checkmark.circle.fill") : UIImage(systemName: "circle")
        check.tintColor = picked ? AdmMemoStyle.yellow : AdmTheme.inkMuted
        accessibilityLabel = "\(m.title), \(dateLabel.text ?? "")"
        isAccessibilityElement = true
        accessibilityTraits = picked ? [.button, .selected] : .button
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        let th = (w * 0.75).rounded()
        thumb.frame = CGRect(x: 0, y: 0, width: w, height: th)
        thumb.layer.shadowPath = UIBezierPath(roundedRect: thumb.bounds, cornerRadius: 10).cgPath
        thumb.layer.borderWidth = isPicked ? 2 : (traitCollection.userInterfaceStyle == .dark ? 1 : 0)
        thumb.layer.borderColor = (isPicked ? AdmMemoStyle.yellow : AdmTheme.line).resolvedColor(with: traitCollection).cgColor
        preview.frame = CGRect(x: 7, y: 7, width: w - 14, height: th - 12)
        let fit = preview.sizeThatFits(CGSize(width: w - 14, height: .greatestFiniteMagnitude))
        preview.frame.size.height = min(th - 12, fit.height)
        check.frame = CGRect(x: (w - 22) / 2, y: th - 30, width: 22, height: 22)
        titleLabel.frame = CGRect(x: 0, y: th + 8, width: w, height: 36)
        let tf = titleLabel.sizeThatFits(CGSize(width: w, height: 36))
        titleLabel.frame.size.height = min(36, tf.height)
        dateLabel.frame = CGRect(x: 0, y: titleLabel.frame.maxY + 1, width: w, height: 17)
        folder.frame = CGRect(x: 0, y: dateLabel.frame.maxY + 1, width: w, height: 17)
    }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                self.thumb.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.97, y: 0.97) : .identity
            }
        }
    }
}

// MARK: - 목록 보기 줄(카드 안 · 제목 + 날짜·첫 줄)

final class AdmMemoRowCell: UICollectionViewCell {
    static let id = "AdmMemoRowCell"
    private let segment = AdmCardSegment(color: AdmTheme.surface)
    private let titleLabel = UILabel()
    private let subLabel = UILabel()
    private let check = UIImageView()
    private var leadingPlain: NSLayoutConstraint!
    private var leadingCheck: NSLayoutConstraint!

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundView = segment
        titleLabel.font = AdmType.headline
        titleLabel.textColor = AdmTheme.ink
        subLabel.font = AdmType.sub
        subLabel.textColor = AdmTheme.inkSoft
        check.contentMode = .scaleAspectFit
        let stack = UIStackView(arrangedSubviews: [titleLabel, subLabel])
        stack.axis = .vertical
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        check.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        contentView.addSubview(check)
        leadingPlain = stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: AdmMetric.cardPad)
        leadingCheck = stack.leadingAnchor.constraint(equalTo: check.trailingAnchor, constant: 12)
        NSLayoutConstraint.activate([
            check.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: AdmMetric.cardPad),
            check.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            check.widthAnchor.constraint(equalToConstant: 22),
            check.heightAnchor.constraint(equalToConstant: 22),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -AdmMetric.cardPad),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: AdmMetric.rowMin2).withPriority(.defaultHigh),
            leadingPlain,
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(_ m: AdmMemo, selecting: Bool, picked: Bool, first: Bool, last: Bool) {
        // 카드 조각은 화면 좌우 16 을 스스로 비우므로 이 칸은 섹션 안쪽에서 바깥으로 넓힌다
        segment.first = first
        segment.last = last
        titleLabel.text = m.title
        let firstLine = m.text.split(separator: "\n").dropFirst().first.map(String.init) ?? "추가 텍스트 없음"
        subLabel.text = "\(AdmMemoDate.label(m.created))  \(firstLine)"
        check.isHidden = !selecting
        check.image = picked ? UIImage(systemName: "checkmark.circle.fill") : UIImage(systemName: "circle")
        check.tintColor = picked ? AdmMemoStyle.yellow : AdmTheme.inkMuted
        leadingPlain.isActive = !selecting
        leadingCheck.isActive = selecting
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // 섹션 안쪽 여백(16) 만큼 바탕을 넓혀 카드 조각이 화면 기준 16 에 맞게 그린다
        segment.frame = bounds.insetBy(dx: -AdmMetric.side, dy: 0)
    }

    override var isHighlighted: Bool {
        didSet { segment.color = isHighlighted ? AdmTheme.hover : AdmTheme.surface }
    }
}

// MARK: - 편집(전체 화면 글 · 첫 줄 = 제목 · 자동 저장)

final class AdminMemoEditorViewController: UIViewController, UITextViewDelegate {
    var onChange: (() -> Void)?
    private var memo: AdmMemo?
    private let textView = UITextView()
    private let tools = AdmMemoStyle.glassView()
    private var composeButton: UIButton!
    private var debounce: Timer?
    private var saving = false
    private var dirty = false
    private var lastSaved: String

    init(memo: AdmMemo?) {
        self.memo = memo
        lastSaved = memo?.text ?? ""
        super.init(nibName: nil, bundle: nil)
        navigationItem.largeTitleDisplayMode = .never
        hidesBottomBarWhenPushed = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AdmTheme.canvas
        textView.backgroundColor = .clear
        textView.textContainerInset = UIEdgeInsets(top: 8, left: AdmMetric.side, bottom: 120, right: AdmMetric.side)
        textView.textContainer.lineFragmentPadding = 0
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        textView.delegate = self
        textView.tintColor = AdmMemoStyle.yellow
        textView.text = memo?.text ?? ""
        textView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(textView)
        styleText()

        // 아래 유리 도구(키보드 없을 때): 체크리스트 + 새 메모
        let checklist = UIButton(type: .system)
        checklist.setImage(AdmTheme.icon("AdmTask"), for: .normal)
        checklist.tintColor = AdmTheme.ink
        checklist.accessibilityLabel = "체크리스트"
        checklist.addAction(UIAction { [weak self] _ in self?.toggleChecklist() }, for: .touchUpInside)
        checklist.translatesAutoresizingMaskIntoConstraints = false
        tools.contentView.addSubview(checklist)
        tools.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tools)
        composeButton = AdmMemoStyle.circleButton("AdmPencil", label: "새 메모") { [weak self] in self?.newMemo() }
        composeButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(composeButton)
        let h = AdmMetric.buttonH - 4
        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            textView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            textView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            checklist.centerXAnchor.constraint(equalTo: tools.contentView.centerXAnchor),
            checklist.centerYAnchor.constraint(equalTo: tools.contentView.centerYAnchor),
            checklist.widthAnchor.constraint(equalToConstant: 44),
            checklist.heightAnchor.constraint(equalToConstant: 44),
            tools.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: AdmMetric.side),
            tools.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
            tools.widthAnchor.constraint(equalToConstant: 72),
            tools.heightAnchor.constraint(equalToConstant: h),
            composeButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -AdmMetric.side),
            composeButton.centerYAnchor.constraint(equalTo: tools.centerYAnchor),
            composeButton.widthAnchor.constraint(equalToConstant: h),
            composeButton.heightAnchor.constraint(equalToConstant: h),
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillShow), name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillHide), name: UIResponder.keyboardWillHideNotification, object: nil)
        updateHead(editing: false)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if memo == nil, textView.text.isEmpty { textView.becomeFirstResponder() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        debounce?.invalidate()
        save()
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    // MARK: 머리 [공유 | …] (편집 중이면 노란 ✓)

    private func updateHead(editing: Bool) {
        let share = UIBarButtonItem(image: UIImage(systemName: "square.and.arrow.up"), style: .plain, target: self, action: #selector(shareTapped))
        share.accessibilityLabel = "공유"
        let more = UIBarButtonItem(title: nil, image: AdmTheme.icon("AdmDots"), primaryAction: nil, menu: UIMenu(children: [
            UIAction(title: "본문 복사", image: UIImage(systemName: "doc.on.doc")) { [weak self] _ in
                UIPasteboard.general.string = self?.textView.text
                OLToast.show("복사했어요", kind: .success)
            },
            UIAction(title: "삭제", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in self?.deleteMemo() },
        ]))
        more.accessibilityLabel = "더 보기"
        var items: [UIBarButtonItem] = []
        if editing {
            items.append(AdmMemoStyle.doneItem(target: self, action: #selector(doneTapped)))
            items.append(.fixedSpace(0))
        }
        items.append(contentsOf: [more, share])
        navigationItem.rightBarButtonItems = items
    }

    @objc private func keyboardWillShow() {
        updateHead(editing: true)
        UIView.animate(withDuration: 0.2) {
            self.tools.alpha = 0
            self.composeButton.alpha = 0
        }
    }

    @objc private func keyboardWillHide() {
        updateHead(editing: false)
        UIView.animate(withDuration: 0.2) {
            self.tools.alpha = 1
            self.composeButton.alpha = 1
        }
    }

    @objc private func doneTapped() {
        textView.resignFirstResponder()
        debounce?.invalidate()
        save()
    }

    @objc private func shareTapped() {
        let text = textView.text ?? ""
        guard !text.isEmpty else { return }
        let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        sheet.popoverPresentationController?.barButtonItem = navigationItem.rightBarButtonItems?.last
        present(sheet, animated: true)
    }

    private func deleteMemo() {
        guard let memo else {
            navigationController?.popViewController(animated: true)
            return
        }
        admConfirmDelete("메모를 지울까요?", message: memo.title) { [weak self] in
            self?.debounce?.invalidate()
            self?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "phrases/\(memo.id)") }, then: {
                self?.lastSaved = self?.textView.text ?? ""
                self?.onChange?()
                self?.navigationController?.popViewController(animated: true)
            })
        }
    }

    private func newMemo() {
        debounce?.invalidate()
        save()
        guard let nav = navigationController else { return }
        let next = AdminMemoEditorViewController(memo: nil)
        next.onChange = onChange
        var stack = nav.viewControllers
        stack.removeLast()
        stack.append(next)
        nav.setViewControllers(stack, animated: true)
    }

    // MARK: 글 모양(첫 줄 = 제목 22 bold · 나머지 본문 16)

    private func styleText() {
        let storage = textView.textStorage
        let full = NSRange(location: 0, length: storage.length)
        let ns = storage.string as NSString
        let firstEnd = ns.range(of: "\n").location
        let titleLen = firstEnd == NSNotFound ? storage.length : firstEnd
        storage.beginEditing()
        storage.setAttributes([.font: AdmType.body, .foregroundColor: AdmTheme.ink], range: full)
        if titleLen > 0 {
            storage.addAttributes([.font: AdmType.title, .kern: AdmType.titleKern], range: NSRange(location: 0, length: titleLen))
        }
        storage.endEditing()
        let caret = textView.selectedRange.location
        let inTitle = firstEnd == NSNotFound || caret <= firstEnd
        textView.typingAttributes = [.font: inTitle ? AdmType.title : AdmType.body, .foregroundColor: AdmTheme.ink]
    }

    func textViewDidChange(_ textView: UITextView) {
        if textView.markedTextRange == nil { styleText() }
        dirty = true
        debounce?.invalidate()
        debounce = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.save() }
        }
    }

    func textViewDidChangeSelection(_ textView: UITextView) {
        guard textView.markedTextRange == nil else { return }
        let ns = textView.text as NSString
        let firstEnd = ns.range(of: "\n").location
        let inTitle = firstEnd == NSNotFound || textView.selectedRange.location <= firstEnd
        textView.typingAttributes = [.font: inTitle ? AdmType.title : AdmType.body, .foregroundColor: AdmTheme.ink]
    }

    /// 체크리스트: 지금 줄 앞에 ☐ 를 넣거나 뺀다
    private func toggleChecklist() {
        let ns = textView.text as NSString
        let line = ns.lineRange(for: NSRange(location: textView.selectedRange.location, length: 0))
        let current = ns.substring(with: line)
        let mark = "☐ "
        if current.hasPrefix(mark) || current.hasPrefix("☑ ") {
            textView.textStorage.replaceCharacters(in: NSRange(location: line.location, length: 2), with: "")
        } else {
            textView.textStorage.replaceCharacters(in: NSRange(location: line.location, length: 0), with: mark)
        }
        textViewDidChange(textView)
    }

    // MARK: 저장(제목 = 첫 줄 · 본문 = 전체 — 웹 '자주 쓰는 말'과 같은 표)

    private func save() {
        let text = textView.text ?? ""
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard dirty, text != lastSaved, !trimmed.isEmpty else { return }
        guard !saving else {
            // 저장 중이면 끝난 뒤 한 번 더
            debounce?.invalidate()
            debounce = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
                Task { @MainActor in self?.save() }
            }
            return
        }
        saving = true
        let first = trimmed.split(separator: "\n", maxSplits: 1).first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
        let body: [String: Any] = ["label": String(first.prefix(80)), "body": trimmed]
        let existing = memo?.id
        Task { @MainActor in
            defer { saving = false }
            do {
                if let existing {
                    try await AdmAPI.call("PATCH", "phrases/\(existing)", body: body)
                } else {
                    let json = try await AdmAPI.call("POST", "phrases", body: body)
                    if let id = json["id"].int {
                        memo = AdmMemo(AdmJSON(["id": id, "label": first, "body": trimmed, "created_iso": Self.nowISO()]))
                    }
                }
                lastSaved = text
                onChange?()
            } catch {
                admHandle(error)
            }
        }
    }

    private static func nowISO() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Seoul")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.string(from: Date())
    }
}
