import SafariServices
import UIKit

/// 정부지원 탭(네이티브). /api/gov 의 공고를 카드로 보여 주고, 추천/전체·분야 칩·검색·정렬, ♡ 관심 저장.
final class GovListViewController: UIViewController, Reselectable {
    private enum Scope: String { case relevant, all }
    private enum Sort: String { case deadline, new }
    private enum Section { case main }

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Section, GovProgram>!
    private let refresh = UIRefreshControl()
    private let spinner = UIActivityIndicatorView(style: .large)
    private let messageLabel = UILabel()
    private let retryButton = UIButton(type: .system)

    private var scope: Scope = .relevant
    private var sort: Sort = .deadline
    private var category: String?
    private var query = ""
    private var items: [GovProgram] = []
    private var total = 0
    private var categories: [GovCategory] = []
    private var syncedAt: String?
    private var loading = false
    private var requestID = 0
    private var searchTimer: Timer?
    private var didLoadOnce = false

    init() {
        super.init(nibName: nil, bundle: nil)
        title = "정부지원"
        navigationItem.largeTitleDisplayMode = .always
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Site.background
        navigationController?.navigationBar.prefersLargeTitles = true

        updateSortItem()

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.delegate = self
        collectionView.alwaysBounceVertical = true
        collectionView.refreshControl = refresh
        refresh.addTarget(self, action: #selector(pulled), for: .valueChanged)
        collectionView.keyboardDismissMode = .interactive
        view.addSubview(collectionView)

        // 찾기 칸은 목록 맨 위에 붙어 같이 올라간다
        let search = AdmSearchBox("지원사업·기관 검색") { [weak self] in self?.search($0) }
        search.translatesAutoresizingMaskIntoConstraints = false
        collectionView.contentInset.top = AdmMetric.inputH + 12
        collectionView.addSubview(search)
        NSLayoutConstraint.activate([
            search.heightAnchor.constraint(equalToConstant: AdmMetric.inputH),
            search.bottomAnchor.constraint(equalTo: collectionView.contentLayoutGuide.topAnchor, constant: -8),
            search.leadingAnchor.constraint(equalTo: collectionView.frameLayoutGuide.leadingAnchor, constant: AdmMetric.side),
            search.trailingAnchor.constraint(equalTo: collectionView.frameLayoutGuide.trailingAnchor, constant: -AdmMetric.side),
        ])

        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.hidesWhenStopped = true
        view.addSubview(spinner)

        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        messageLabel.textColor = .secondaryLabel
        messageLabel.font = .systemFont(ofSize: 15)
        messageLabel.numberOfLines = 0
        messageLabel.textAlignment = .center
        messageLabel.isHidden = true
        view.addSubview(messageLabel)

        var retry = Glass.chip(selected: false)
        retry.title = "다시 시도"
        retryButton.configuration = retry
        retryButton.translatesAutoresizingMaskIntoConstraints = false
        retryButton.isHidden = true
        retryButton.addTarget(self, action: #selector(reload), for: .touchUpInside)
        view.addSubview(retryButton)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            spinner.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            messageLabel.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            messageLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: 40),
            messageLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 32),
            retryButton.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            retryButton.topAnchor.constraint(equalTo: messageLabel.bottomAnchor, constant: 14),
        ])

        configureDataSource()
        NotificationCenter.default.addObserver(self, selector: #selector(authChanged), name: .jlAuthChanged, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.navigationBar.overrideUserInterfaceStyle = .dark
        if !didLoadOnce { didLoadOnce = true; reload() }
    }

    func reselect() {
        guard isViewLoaded, collectionView.numberOfSections > 0 else { return }
        collectionView.setContentOffset(CGPoint(x: 0, y: -collectionView.adjustedContentInset.top), animated: true)
    }

    // MARK: 레이아웃

    private func makeLayout() -> UICollectionViewLayout {
        let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .estimated(150)))
        let group = NSCollectionLayoutGroup.vertical(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .estimated(150)), subitems: [item])
        let section = NSCollectionLayoutSection(group: group)
        section.interGroupSpacing = 12
        section.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 16, bottom: 24, trailing: 16)
        let header = NSCollectionLayoutBoundarySupplementaryItem(
            layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .estimated(110)),
            elementKind: UICollectionView.elementKindSectionHeader, alignment: .top)
        let footer = NSCollectionLayoutBoundarySupplementaryItem(
            layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .estimated(60)),
            elementKind: UICollectionView.elementKindSectionFooter, alignment: .bottom)
        section.boundarySupplementaryItems = [header, footer]
        return UICollectionViewCompositionalLayout(section: section)
    }

    private func configureDataSource() {
        let cellReg = UICollectionView.CellRegistration<GovCell, GovProgram> { [weak self] cell, _, program in
            cell.configure(program, saved: AuthManager.shared.savedProgramIds.contains(program.id))
            cell.onToggleSave = { [weak self] in self?.toggleSave(program) }
        }
        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { cv, indexPath, program in
            cv.dequeueConfiguredReusableCell(using: cellReg, for: indexPath, item: program)
        }
        let headerReg = UICollectionView.SupplementaryRegistration<GovFilterHeader>(elementKind: UICollectionView.elementKindSectionHeader) { [weak self] header, _, _ in
            guard let self else { return }
            header.configure(scope: self.scope == .relevant ? 0 : 1, categories: self.categories, selected: self.category, total: self.total)
            header.onScope = { [weak self] index in self?.changeScope(index == 0 ? .relevant : .all) }
            header.onCategory = { [weak self] name in self?.changeCategory(name) }
        }
        let footerReg = UICollectionView.SupplementaryRegistration<GovFooter>(elementKind: UICollectionView.elementKindSectionFooter) { [weak self] footer, _, _ in
            footer.configure(syncedAt: self?.syncedAt)
        }
        dataSource.supplementaryViewProvider = { cv, kind, indexPath in
            kind == UICollectionView.elementKindSectionHeader
                ? cv.dequeueConfiguredReusableSupplementary(using: headerReg, for: indexPath)
                : cv.dequeueConfiguredReusableSupplementary(using: footerReg, for: indexPath)
        }
    }

    private func apply(animated: Bool) {
        var snap = NSDiffableDataSourceSnapshot<Section, GovProgram>()
        snap.appendSections([.main])
        snap.appendItems(items)
        dataSource.apply(snap, animatingDifferences: animated)
        // 머리(칩)·꼬리는 항목이 같아도 새 값으로 다시 채운다(섹션을 통째로 새로 그리면 카드가 깜빡인다)
        for view in collectionView.visibleSupplementaryViews(ofKind: UICollectionView.elementKindSectionHeader) {
            (view as? GovFilterHeader)?.configure(scope: scope == .relevant ? 0 : 1, categories: categories, selected: category, total: total)
        }
        for view in collectionView.visibleSupplementaryViews(ofKind: UICollectionView.elementKindSectionFooter) {
            (view as? GovFooter)?.configure(syncedAt: syncedAt)
        }
        collectionView.collectionViewLayout.invalidateLayout()
    }

    // MARK: 불러오기

    @objc private func pulled() { reload() }

    @objc private func reload() { load(reset: true) }

    private func load(reset: Bool) {
        if loading && !reset { return }
        requestID += 1
        let id = requestID
        loading = true
        if reset && items.isEmpty { spinner.startAnimating() }
        messageLabel.isHidden = true
        retryButton.isHidden = true
        var comps = URLComponents()
        comps.path = "/api/gov"
        var q: [URLQueryItem] = [
            .init(name: "scope", value: scope.rawValue),
            .init(name: "sort", value: sort.rawValue),
            .init(name: "limit", value: "50"),
            .init(name: "offset", value: String(reset ? 0 : items.count)),
        ]
        if let category { q.append(.init(name: "category", value: category)) }
        if !query.isEmpty { q.append(.init(name: "q", value: query)) }
        comps.queryItems = q
        let path = comps.string ?? "/api/gov"
        Task { [weak self] in
            do {
                let res: GovListResponse = try await API.request(path)
                guard let self, id == self.requestID else { return }
                self.items = reset ? res.items : self.items + res.items.filter { new in !self.items.contains { $0.id == new.id } }
                self.total = res.total
                if let cats = res.categories { self.categories = cats }
                self.syncedAt = res.syncedAt
                self.finish()
                self.apply(animated: !reset)
                if self.items.isEmpty { self.showMessage(self.query.isEmpty ? "지금 모집 중인 공고가 없어요." : "'\(self.query)' 검색 결과가 없어요.", retry: false) }
            } catch {
                guard let self, id == self.requestID else { return }
                self.finish()
                if self.items.isEmpty { self.showMessage((error as? LocalizedError)?.errorDescription ?? "불러오지 못했어요.", retry: true) }
            }
        }
    }

    private func finish() {
        loading = false
        spinner.stopAnimating()
        refresh.endRefreshing()
    }

    private func showMessage(_ text: String, retry: Bool) {
        messageLabel.text = text
        messageLabel.isHidden = false
        retryButton.isHidden = !retry
    }

    // MARK: 거르기·정렬

    private func changeScope(_ new: Scope) {
        guard new != scope else { return }
        scope = new
        category = nil
        reload()
    }

    private func changeCategory(_ name: String?) {
        category = (category == name) ? nil : name
        reload()
    }

    private func updateSortItem() {
        let actions = [(Sort.deadline, "마감 임박순", "clock"), (Sort.new, "최신 등록순", "sparkles")].map { value, label, icon in
            UIAction(title: label, image: UIImage(systemName: icon), state: sort == value ? .on : .off) { [weak self] _ in
                guard let self, self.sort != value else { return }
                self.sort = value
                self.updateSortItem()
                self.reload()
            }
        }
        let item = UIBarButtonItem(image: UIImage(systemName: "arrow.up.arrow.down"), menu: UIMenu(title: "정렬", children: actions))
        item.accessibilityLabel = "정렬"
        navigationItem.rightBarButtonItem = item
    }

    // MARK: 관심 저장

    private func toggleSave(_ program: GovProgram) {
        guard AuthManager.shared.isLoggedIn else {
            OLPopup.confirm("로그인이 필요해요", message: "관심 지원사업을 저장하려면 로그인해 주세요.", confirm: "로그인하기", from: self) { [weak self] in
                (self?.tabBarController as? MainTabBarController)?.select(.my)
            }
            return
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        Task {
            do { try await AuthManager.shared.toggleSaved(program.id) } catch {
                OLToast.show((error as? LocalizedError)?.errorDescription ?? "저장하지 못했어요.", kind: .error)
            }
        }
    }

    @objc private func authChanged() {
        guard isViewLoaded, dataSource != nil else { return }
        var snap = dataSource.snapshot()
        snap.reconfigureItems(snap.itemIdentifiers)
        dataSource.apply(snap, animatingDifferences: false)
    }

    fileprivate func open(_ program: GovProgram) {
        guard let url = URL(string: program.url) else { return }
        let safari = SFSafariViewController(url: url)
        safari.preferredControlTintColor = .white
        safari.preferredBarTintColor = Site.background
        safari.dismissButtonStyle = .close
        present(safari, animated: true)
    }
}

extension GovListViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        if let program = dataSource.itemIdentifier(for: indexPath) { open(program) }
    }

    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        if indexPath.item >= items.count - 6, items.count < total, !loading { load(reset: false) }
    }
}

private extension GovListViewController {
    func search(_ text: String) {
        searchTimer?.invalidate()
        guard text != query else { return }
        searchTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.query = text
            self.reload()
        }
    }
}

// MARK: - 카드

final class GovCell: UICollectionViewCell {
    var onToggleSave: (() -> Void)?

    private let card = UIView()
    private let categoryLabel = PaddedLabel()
    private let ddayLabel = PaddedLabel()
    private let newLabel = PaddedLabel()
    private let titleLabel = UILabel()
    private let orgLabel = UILabel()
    private let periodLabel = UILabel()
    private let saveButton = UIButton(type: .system)

    override init(frame: CGRect) {
        super.init(frame: frame)
        card.backgroundColor = UIColor(white: 1, alpha: 0.07)
        card.layer.cornerRadius = 22
        card.layer.cornerCurve = .continuous
        card.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(card)

        for (label, bg, fg) in [(categoryLabel, UIColor(white: 1, alpha: 0.1), UIColor(white: 1, alpha: 0.8)),
                                (ddayLabel, Site.brand.withAlphaComponent(0.18), UIColor(red: 0.55, green: 0.72, blue: 1, alpha: 1)),
                                (newLabel, UIColor.systemGreen.withAlphaComponent(0.18), UIColor.systemGreen)] {
            label.font = .systemFont(ofSize: 12, weight: .bold)
            label.backgroundColor = bg
            label.textColor = fg
            label.layer.cornerRadius = 9
            label.layer.masksToBounds = true
        }
        newLabel.text = "NEW"

        let chips = UIStackView(arrangedSubviews: [categoryLabel, ddayLabel, newLabel, UIView()])
        chips.spacing = 6
        chips.alignment = .center

        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 3
        orgLabel.font = .systemFont(ofSize: 14, weight: .medium)
        orgLabel.textColor = UIColor(white: 1, alpha: 0.6)
        periodLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        periodLabel.textColor = UIColor(white: 1, alpha: 0.42)

        let stack = UIStackView(arrangedSubviews: [chips, titleLabel, orgLabel, periodLabel])
        stack.axis = .vertical
        stack.spacing = 6
        stack.setCustomSpacing(10, after: chips)
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        saveButton.translatesAutoresizingMaskIntoConstraints = false
        saveButton.tintColor = UIColor(white: 1, alpha: 0.75)
        saveButton.addTarget(self, action: #selector(tapSave), for: .touchUpInside)
        card.addSubview(saveButton)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -52),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18),
            saveButton.topAnchor.constraint(equalTo: card.topAnchor, constant: 6),
            saveButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -6),
            saveButton.widthAnchor.constraint(equalToConstant: 44),
            saveButton.heightAnchor.constraint(equalToConstant: 44),
        ])
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isHighlighted: Bool {
        didSet { UIView.animate(withDuration: 0.15) { self.card.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.98, y: 0.98) : .identity } }
    }

    func configure(_ p: GovProgram, saved: Bool) {
        categoryLabel.text = p.category
        categoryLabel.isHidden = (p.category ?? "").isEmpty
        let dday = DateText.dday(p.dday)
        ddayLabel.text = dday
        ddayLabel.isHidden = dday == nil
        let urgent = (p.dday ?? 99) <= 7
        ddayLabel.backgroundColor = urgent ? UIColor.systemRed.withAlphaComponent(0.2) : Site.brand.withAlphaComponent(0.18)
        ddayLabel.textColor = urgent ? UIColor(red: 1, green: 0.45, blue: 0.45, alpha: 1) : UIColor(red: 0.55, green: 0.72, blue: 1, alpha: 1)
        newLabel.isHidden = p.isNew != true
        titleLabel.text = p.title
        orgLabel.text = p.org
        orgLabel.isHidden = (p.org ?? "").isEmpty
        periodLabel.text = DateText.period(p.startAt, p.endAt)
        periodLabel.isHidden = periodLabel.text == nil
        let image = UIImage(systemName: saved ? "heart.fill" : "heart", withConfiguration: UIImage.SymbolConfiguration(pointSize: 19, weight: .semibold))
        saveButton.setImage(image, for: .normal)
        saveButton.tintColor = saved ? UIColor.systemPink : UIColor(white: 1, alpha: 0.6)
        saveButton.accessibilityLabel = saved ? "관심 해제" : "관심 저장"
        card.accessibilityLabel = [p.category, dday, p.title, p.org, periodLabel.text].compactMap { $0 }.joined(separator: ", ")
        card.isAccessibilityElement = true
        card.accessibilityTraits = .button
        accessibilityElements = [card, saveButton]
    }

    @objc private func tapSave() { onToggleSave?() }
}

/// 추천/전체 + 분야 칩
final class GovFilterHeader: UICollectionReusableView {
    var onScope: ((Int) -> Void)?
    var onCategory: ((String?) -> Void)?

    private let segment = UISegmentedControl(items: ["앱개발 추천", "전체 공고"])
    private let chipScroll = UIScrollView()
    private let chipStack = UIStackView()
    private let countLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        segment.translatesAutoresizingMaskIntoConstraints = false
        segment.addTarget(self, action: #selector(scopeChanged), for: .valueChanged)
        addSubview(segment)

        chipScroll.translatesAutoresizingMaskIntoConstraints = false
        chipScroll.showsHorizontalScrollIndicator = false
        chipScroll.clipsToBounds = false
        chipStack.spacing = 8
        chipStack.translatesAutoresizingMaskIntoConstraints = false
        chipScroll.addSubview(chipStack)
        addSubview(chipScroll)

        countLabel.translatesAutoresizingMaskIntoConstraints = false
        countLabel.font = .systemFont(ofSize: 13, weight: .medium)
        countLabel.textColor = .secondaryLabel
        addSubview(countLabel)

        NSLayoutConstraint.activate([
            segment.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            segment.leadingAnchor.constraint(equalTo: leadingAnchor),
            segment.trailingAnchor.constraint(equalTo: trailingAnchor),
            segment.heightAnchor.constraint(equalToConstant: 36),
            chipScroll.topAnchor.constraint(equalTo: segment.bottomAnchor, constant: 12),
            chipScroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: -16),
            chipScroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: 16),
            chipScroll.heightAnchor.constraint(equalToConstant: 40),
            chipStack.topAnchor.constraint(equalTo: chipScroll.contentLayoutGuide.topAnchor),
            chipStack.bottomAnchor.constraint(equalTo: chipScroll.contentLayoutGuide.bottomAnchor),
            chipStack.leadingAnchor.constraint(equalTo: chipScroll.contentLayoutGuide.leadingAnchor, constant: 16),
            chipStack.trailingAnchor.constraint(equalTo: chipScroll.contentLayoutGuide.trailingAnchor, constant: -16),
            chipStack.heightAnchor.constraint(equalTo: chipScroll.frameLayoutGuide.heightAnchor),
            countLabel.topAnchor.constraint(equalTo: chipScroll.bottomAnchor, constant: 12),
            countLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            countLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(scope: Int, categories: [GovCategory], selected: String?, total: Int) {
        segment.selectedSegmentIndex = scope
        countLabel.text = total > 0 ? "모집 중 \(total)건" : nil
        chipStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let all = [GovCategory(name: "전체", count: categories.reduce(0) { $0 + $1.count })] + categories
        for cat in all {
            let isAll = cat.name == "전체"
            let isOn = isAll ? selected == nil : selected == cat.name
            var config = Glass.chip(selected: isOn)
            config.title = isAll ? "전체" : "\(cat.name) \(cat.count)"
            if isOn { config.baseBackgroundColor = Site.brand }
            let button = UIButton(configuration: config)
            if isOn { button.tintColor = Site.brand }
            button.setContentHuggingPriority(.required, for: .horizontal)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
            button.addAction(UIAction { [weak self] _ in self?.onCategory?(isAll ? nil : cat.name) }, for: .touchUpInside)
            chipStack.addArrangedSubview(button)
        }
    }

    @objc private func scopeChanged() { onScope?(segment.selectedSegmentIndex) }
}

final class GovFooter: UICollectionReusableView {
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = .systemFont(ofSize: 12)
        label.textColor = .tertiaryLabel
        label.numberOfLines = 0
        label.textAlignment = .center
        addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.trailingAnchor.constraint(equalTo: trailingAnchor),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(syncedAt: String?) {
        var text = "출처: K-Startup 창업지원포털 · 매일 아침 새로 모아요"
        if let syncedAt, let date = ISO8601DateFormatter.full.date(from: syncedAt) ?? ISO8601DateFormatter().date(from: syncedAt) {
            let f = DateFormatter()
            f.locale = Locale(identifier: "ko_KR")
            f.dateFormat = "M월 d일 a h:mm"
            text += "\n마지막 업데이트 \(f.string(from: date))"
        }
        label.text = text
    }
}

extension ISO8601DateFormatter {
    static let full: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
}

/// 안쪽 여백이 있는 라벨(칩)
final class PaddedLabel: UILabel {
    var insets = UIEdgeInsets(top: 3, left: 8, bottom: 3, right: 8)
    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: insets)) }
    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: s.width + insets.left + insets.right, height: s.height + insets.top + insets.bottom)
    }
}
