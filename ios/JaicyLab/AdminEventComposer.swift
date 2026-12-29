import PhotosUI
import UIKit

// 일정 글쓰기 화면(사장 261209 "캘린더 글 쓸 때 이 화면으로 — 레이아웃 그대로, 단추는 네이티브 글래스")
// 위 = [취소 | 키보드 내림]  '일정 · 카테고리 ▼'  [등록]   ← iOS 26 막대 단추 = 네이티브 유리
// 본문 = 큰 제목 · 줄 · 날짜/시간 줄 · 본문(사진·굵게·목록) · 아래 도구 줄(유리 묶음 + 저장)
// 저장 = 새 일정 POST events → 본문 PUT events/{id}/body(웹과 같은 sanitize). 웹 편집기가 만드는 서식을 앱에서 그대로 읽고 고친다(AdmBodyCodec).

final class AdminEventComposer: UIViewController, UITextViewDelegate, UITextFieldDelegate, PHPickerViewControllerDelegate {
    /// 새 일정(eventId nil) 또는 기존 일정 고치기
    static func present(eventId: Int?, date: String?, from presenter: UIViewController, onChange: (() -> Void)?) {
        let composer = AdminEventComposer(eventId: eventId, date: date ?? AdmTheme.dayFormatter.string(from: Date()))
        composer.onChange = onChange
        let nav = UINavigationController(rootViewController: composer)
        nav.modalPresentationStyle = .fullScreen
        presenter.duoPresent(nav)   // 듀오 펼친 화면이면 오른쪽 상세 칸에(주 화면에서 열 때)
    }

    /// 듀오 상세 칸 안에 열린 글쓰기면 닫기 = 칸 닫기
    override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
        if duoCloseIfDetail(animated: flag) { completion?(); return }
        super.dismiss(animated: flag, completion: completion)
    }

    var onChange: (() -> Void)?

    private var eventId: Int?
    private var date: String
    private var endDate: String?
    private var time: String?
    private var categoryId: Int?
    private var categoryName: String?
    private var updatedBy: String?
    private var updatedAt: String?
    private var loaded: Bool
    private var metaDirty = false
    private var bodyEdited = false
    private var saving = false
    private var keyboardUp = false
    private var headerHeight: CGFloat = 0
    private var didFocus = false

    private static let side: CGFloat = 20
    private static let bodyFont = UIFont.systemFont(ofSize: 17, weight: .regular)
    private static let paper = AdmTheme.dyn(0x0B1226, 0xFFFFFF)

    private let textView = UITextView(usingTextLayoutManager: false)
    private let header = UIView()
    private let titleField = UITextField()
    private let dateButton = UIButton(type: .system)
    private let endButton = UIButton(type: .system)
    private let endClear = UIButton(type: .system)
    private let arrow = UIImageView(image: UIImage(systemName: "arrow.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)))
    private let timeButton = UIButton(type: .system)
    private let timeClear = UIButton(type: .system)
    private let note = UILabel()
    private let placeholder = UILabel()
    private let titleButton = UIButton(type: .system)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let bar = UIView()
    private let photoButton = UIButton(type: .system)
    private let boldButton = UIButton(type: .system)
    private let styleButton = UIButton(type: .system)
    private let listButton = UIButton(type: .system)
    private let moreButton = UIButton(type: .system)
    private let saveButton = UIButton(type: .system)
    private lazy var cancelItem = UIBarButtonItem(title: "취소", primaryAction: UIAction { [weak self] _ in self?.cancelTapped() })
    private lazy var keyboardItem = UIBarButtonItem(image: UIImage(systemName: "keyboard.chevron.compact.down"), primaryAction: UIAction { [weak self] _ in self?.view.endEditing(true) })
    private lazy var doneItem = UIBarButtonItem(title: eventId == nil ? "등록" : "완료", primaryAction: UIAction { [weak self] _ in self?.save(close: true) })

    init(eventId: Int?, date: String) {
        self.eventId = eventId
        self.date = date
        self.loaded = eventId == nil
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    // MARK: 화면

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Self.paper
        setupNavigation()
        setupText()
        setupHeader()
        setupBar()
        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            textView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            textView.bottomAnchor.constraint(equalTo: bar.topAnchor),
            bar.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            bar.heightAnchor.constraint(equalToConstant: 60),
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillShow), name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillHide), name: UIResponder.keyboardWillHideNotification, object: nil)
        refreshMeta()
        refreshTools()
        if loaded {
            if AdmScheduleMeta.categories.isEmpty { Task { _ = try? await AdmScheduleMeta.load() } }
        } else {
            load()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if eventId == nil, !didFocus {
            didFocus = true
            titleField.becomeFirstResponder()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutHeader()
    }

    private func setupNavigation() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = Self.paper
        appearance.shadowColor = AdmTheme.line
        navigationItem.standardAppearance = appearance
        navigationItem.scrollEdgeAppearance = appearance
        navigationItem.compactAppearance = appearance
        navigationItem.leftBarButtonItem = cancelItem
        navigationItem.rightBarButtonItem = doneItem
        if #available(iOS 26.0, *) { doneItem.style = .prominent }
        doneItem.tintColor = AdmThemes.solid
        cancelItem.tintColor = AdmTheme.ink
        keyboardItem.tintColor = AdmTheme.ink
        keyboardItem.accessibilityLabel = "키보드 내리기"

        var c = UIButton.Configuration.plain()
        c.image = UIImage(systemName: "arrowtriangle.down.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .bold))
        c.imagePlacement = .trailing
        c.imagePadding = 7
        c.baseForegroundColor = AdmTheme.ink
        c.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8)
        titleButton.configuration = c
        titleButton.showsMenuAsPrimaryAction = true
        titleButton.menu = UIMenu(children: [UIDeferredMenuElement.uncached { [weak self] done in done(self?.categoryMenu() ?? []) }])
        navigationItem.titleView = titleButton
    }

    private func setupText() {
        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.backgroundColor = .clear
        textView.delegate = self
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        textView.textContainer.lineFragmentPadding = 0
        textView.textContainerInset = UIEdgeInsets(top: 200, left: Self.side, bottom: 32, right: Self.side)
        textView.typingAttributes = Self.baseAttributes(bold: false)
        textView.tintColor = AdmThemes.solid
        textView.adjustsFontForContentSizeCategory = false
        view.addSubview(textView)

        placeholder.text = "일정 내용을 적어 보세요"
        placeholder.font = Self.bodyFont
        placeholder.textColor = AdmTheme.inkMuted
        placeholder.isUserInteractionEnabled = false
        textView.addSubview(placeholder)

        spinner.hidesWhenStopped = true
        spinner.color = AdmTheme.inkMuted
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }

    private func setupHeader() {
        titleField.font = .systemFont(ofSize: 26, weight: .semibold)
        titleField.textColor = AdmTheme.ink
        titleField.tintColor = AdmThemes.solid
        titleField.attributedPlaceholder = NSAttributedString(string: "제목", attributes: [.font: UIFont.systemFont(ofSize: 26, weight: .regular), .foregroundColor: AdmTheme.inkMuted])
        titleField.returnKeyType = .next
        titleField.clearButtonMode = .never
        titleField.delegate = self
        titleField.addAction(UIAction { [weak self] _ in
            self?.metaDirty = true
            self?.refreshDone()
        }, for: .editingChanged)

        let divider = UIView()
        divider.backgroundColor = AdmTheme.line

        for (button, icon) in [(dateButton, "calendar"), (timeButton, "clock")] {
            var c = UIButton.Configuration.plain()
            c.image = UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium))
            c.imagePadding = 6
            c.baseForegroundColor = AdmTheme.inkSoft
            c.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 4)
            button.configuration = c
        }
        dateButton.addAction(UIAction { [weak self] _ in self?.pickDate() }, for: .touchUpInside)
        var e = UIButton.Configuration.plain()
        e.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 4)
        endButton.configuration = e
        endButton.addAction(UIAction { [weak self] _ in self?.pickEnd() }, for: .touchUpInside)
        timeButton.addAction(UIAction { [weak self] _ in self?.pickTime() }, for: .touchUpInside)
        var x = UIButton.Configuration.plain()
        x.image = UIImage(systemName: "xmark.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .regular))
        x.baseForegroundColor = AdmTheme.inkMuted
        x.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 2, bottom: 8, trailing: 8)
        endClear.configuration = x
        endClear.accessibilityLabel = "종료일 지우기"
        endClear.addAction(UIAction { [weak self] _ in self?.setEnd(nil) }, for: .touchUpInside)
        timeClear.configuration = x
        timeClear.accessibilityLabel = "시간 지우기"
        timeClear.addAction(UIAction { [weak self] _ in
            self?.time = nil
            self?.metaDirty = true
            self?.refreshMeta()
        }, for: .touchUpInside)
        // 날짜 줄 = 시작일 → 종료일 · 시간은 다음 줄
        arrow.tintColor = AdmTheme.inkMuted
        arrow.setContentHuggingPriority(.required, for: .horizontal)
        let days = UIStackView(arrangedSubviews: [dateButton, arrow, endButton, endClear, UIView()])
        days.setCustomSpacing(0, after: endButton)
        let clock = UIStackView(arrangedSubviews: [timeButton, timeClear, UIView()])
        clock.setCustomSpacing(0, after: timeButton)
        for row in [days, clock] {
            row.axis = .horizontal
            row.alignment = .center
        }
        days.spacing = 8
        let meta = UIStackView(arrangedSubviews: [days, clock])
        meta.axis = .vertical

        note.font = .systemFont(ofSize: 12, weight: .medium)
        note.textColor = AdmTheme.inkMuted
        note.numberOfLines = 0
        note.isHidden = true

        let stack = UIStackView(arrangedSubviews: [titleField, divider, meta, note])
        stack.axis = .vertical
        stack.spacing = 0
        stack.setCustomSpacing(10, after: divider)
        stack.setCustomSpacing(2, after: meta)
        stack.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(stack)
        NSLayoutConstraint.activate([
            titleField.heightAnchor.constraint(equalToConstant: 68),
            divider.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale),
            stack.topAnchor.constraint(equalTo: header.topAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: Self.side),
            stack.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -Self.side),
            stack.bottomAnchor.constraint(equalTo: header.bottomAnchor),
        ])
        textView.addSubview(header)
    }

    /// 머리(제목·날짜)는 본문 글상자 안에 얹어 본문과 같이 밀린다 — 높이만큼 글 위 여백
    private func layoutHeader() {
        let width = textView.bounds.width
        guard width > 0 else { return }
        let size = header.systemLayoutSizeFitting(CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
                                                  withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
        header.frame = CGRect(x: 0, y: 0, width: width, height: size.height)
        let top = size.height + 16
        if abs(textView.textContainerInset.top - top) > 0.5 {
            textView.textContainerInset.top = top
            headerHeight = size.height
        }
        placeholder.frame = CGRect(x: Self.side, y: top, width: width - Self.side * 2, height: 24)
    }

    private func setupBar() {
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.backgroundColor = Self.paper
        view.addSubview(bar)
        let hairline = UIView()
        hairline.backgroundColor = AdmTheme.line
        hairline.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(hairline)

        let group = Self.glassGroup()
        group.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(group)
        let tools = UIStackView(arrangedSubviews: [photoButton, boldButton, styleButton, listButton, moreButton])
        tools.axis = .horizontal
        tools.spacing = 2
        tools.translatesAutoresizingMaskIntoConstraints = false
        group.contentView.addSubview(tools)

        let items: [(UIButton, String, String)] = [(photoButton, "camera", "사진 넣기"), (boldButton, "bold", "굵게"), (styleButton, "textformat", "글자 모양"), (listButton, "list.bullet", "목록"), (moreButton, "ellipsis", "더 보기")]
        for (button, icon, label) in items {
            var c = UIButton.Configuration.plain()
            c.image = UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .regular))
            c.baseForegroundColor = AdmTheme.ink
            c.cornerStyle = .capsule
            c.contentInsets = .zero
            button.configuration = c
            button.accessibilityLabel = label
            button.widthAnchor.constraint(equalToConstant: 46).isActive = true
            button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        }
        photoButton.addAction(UIAction { [weak self] _ in self?.pickPhoto() }, for: .touchUpInside)
        boldButton.addAction(UIAction { [weak self] _ in self?.toggleBold() }, for: .touchUpInside)
        listButton.addAction(UIAction { [weak self] _ in self?.toggleList() }, for: .touchUpInside)
        styleButton.showsMenuAsPrimaryAction = true
        styleButton.menu = UIMenu(children: [UIDeferredMenuElement.uncached { [weak self] done in done(self?.styleMenu() ?? []) }])
        moreButton.showsMenuAsPrimaryAction = true
        moreButton.menu = UIMenu(children: [UIDeferredMenuElement.uncached { [weak self] done in done(self?.moreMenu() ?? []) }])

        var s: UIButton.Configuration
        if #available(iOS 26.0, *) { s = .glass() } else {
            s = .filled()
            s.baseBackgroundColor = AdmTheme.fill
        }
        s.cornerStyle = .capsule
        s.baseForegroundColor = AdmTheme.inkSoft
        s.attributedTitle = AttributedString("저장", attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 16, weight: .semibold)]))
        s.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 18, bottom: 0, trailing: 18)
        saveButton.configuration = s
        saveButton.translatesAutoresizingMaskIntoConstraints = false
        saveButton.addAction(UIAction { [weak self] _ in self?.save(close: false) }, for: .touchUpInside)
        bar.addSubview(saveButton)

        NSLayoutConstraint.activate([
            hairline.topAnchor.constraint(equalTo: bar.topAnchor),
            hairline.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            hairline.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale),
            group.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 12),
            group.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            tools.topAnchor.constraint(equalTo: group.contentView.topAnchor),
            tools.bottomAnchor.constraint(equalTo: group.contentView.bottomAnchor),
            tools.leadingAnchor.constraint(equalTo: group.contentView.leadingAnchor, constant: 4),
            tools.trailingAnchor.constraint(equalTo: group.contentView.trailingAnchor, constant: -4),
            saveButton.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -12),
            saveButton.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            saveButton.heightAnchor.constraint(equalToConstant: 44),
        ])
    }

    private static func glassGroup() -> UIVisualEffectView {
        let v: UIVisualEffectView
        if #available(iOS 26.0, *) {
            let g = UIGlassEffect()
            g.isInteractive = true
            v = UIVisualEffectView(effect: g)
            v.cornerConfiguration = .capsule()
        } else {
            v = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
            v.layer.cornerRadius = 22
            v.layer.cornerCurve = .continuous
            v.clipsToBounds = true
        }
        return v
    }

    // MARK: 불러오기

    private func load() {
        guard let eventId else { return }
        spinner.startAnimating()
        textView.isHidden = true
        Task { @MainActor in
            do {
                let json = try await AdmAPI.call("GET", "events/\(eventId)")
                if AdmScheduleMeta.categories.isEmpty { _ = try? await AdmScheduleMeta.load() }
                let event = AdmEvent(json["event"])
                titleField.text = event.title
                date = event.date
                endDate = event.endDate
                time = event.time.map { String($0.prefix(5)) }
                categoryId = event.categoryId
                categoryName = event.categoryName
                updatedBy = event.updatedBy
                updatedAt = event.updatedAt
                applyBody(event.bodyHTML)
                loaded = true
                spinner.stopAnimating()
                textView.isHidden = false
                refreshMeta()
                refreshTools()
                refreshDone()
            } catch {
                spinner.stopAnimating()
                admHandle(error)
                dismiss(animated: true)
            }
        }
    }

    private func applyBody(_ html: String?) {
        textView.attributedText = AdmBodyCodec.decode(html ?? "", width: textWidth)
        textView.typingAttributes = Self.baseAttributes(bold: false)
        loadImages()
        bodyEdited = false
        placeholder.isHidden = textView.attributedText.length > 0
    }

    private var textWidth: CGFloat {
        let w = textView.bounds.width > 0 ? textView.bounds.width : view.bounds.width
        return max(120, w - Self.side * 2)
    }

    /// 본문 그림은 자리만 잡아 두고 받아서 채운다
    private func loadImages() {
        let storage = textView.textStorage
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, _, _ in
            guard let attachment = value as? AdmImageAttachment, let url = URL(string: attachment.url) else { return }
            Task { @MainActor [weak self] in
                guard let image = await AdmImageCache.load(url), let self else { return }
                attachment.setDisplay(image, width: self.textWidth)
                let s = self.textView.textStorage
                s.enumerateAttribute(.attachment, in: NSRange(location: 0, length: s.length)) { v, range, stop in
                    if (v as? AdmImageAttachment) === attachment {
                        s.edited(.editedAttributes, range: range, changeInLength: 0)
                        stop.pointee = true
                    }
                }
            }
        }
    }

    // MARK: 머리 줄·도구 상태

    private func refreshMeta() {
        let name = categoryName ?? AdmScheduleMeta.categories.first { $0.id == categoryId }?.name
        var title = AttributedString("일정", attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 17, weight: .bold)]))
        title += AttributedString("  ·  ", attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 15, weight: .bold), .foregroundColor: AdmTheme.inkMuted]))
        title += AttributedString(name ?? "카테고리 없음", attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 17, weight: .bold)]))
        titleButton.configuration?.attributedTitle = title
        titleButton.accessibilityLabel = "카테고리 \(name ?? "없음")"

        dateButton.configuration?.attributedTitle = AttributedString(AdmTheme.dayLabel(date), attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 15, weight: .medium)]))
        dateButton.accessibilityLabel = "시작일 \(AdmTheme.dayLabel(date))"
        endButton.configuration?.attributedTitle = AttributedString(endDate.map(AdmTheme.dayLabel) ?? "종료일", attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 15, weight: .medium)]))
        endButton.configuration?.baseForegroundColor = endDate == nil ? AdmTheme.inkMuted : AdmTheme.inkSoft
        endButton.accessibilityLabel = endDate.map { "종료일 \(AdmTheme.dayLabel($0))" } ?? "종료일 추가"
        endClear.isHidden = endDate == nil
        let timeText = time.map(Self.prettyClock) ?? "시간 추가"
        timeButton.configuration?.attributedTitle = AttributedString(timeText, attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 15, weight: .medium)]))
        timeButton.configuration?.baseForegroundColor = time == nil ? AdmTheme.inkMuted : AdmTheme.inkSoft
        timeClear.isHidden = time == nil

        if eventId != nil, let updatedBy {
            note.text = "마지막 수정 · " + ([updatedBy, Self.prettyTime(updatedAt)].compactMap { $0 }.joined(separator: " · "))
            note.isHidden = false
        } else {
            note.isHidden = true
        }
        view.setNeedsLayout()
        refreshDone()
    }

    private func refreshDone() {
        let hasContent = !(titleField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || textView.textStorage.length > 0
        doneItem.isEnabled = loaded && !saving && (eventId != nil || hasContent)
        saveButton.isEnabled = loaded && !saving
    }

    private func refreshTools() {
        for b in [photoButton, boldButton, styleButton, listButton] {
            b.isEnabled = loaded
            b.alpha = loaded ? 1 : 0.35
        }
        let bold = isBoldAtCursor
        boldButton.configuration?.baseForegroundColor = bold ? AdmThemes.solid : AdmTheme.ink
        boldButton.configuration?.background.backgroundColor = bold ? AdmTheme.brandSoft : .clear
        boldButton.accessibilityTraits = bold ? [.button, .selected] : .button
    }

    private var isBoldAtCursor: Bool { cursorHas(\.bold) }

    /// 고른 글 전부(없으면 다음에 칠 글)가 이 모양인가
    private func cursorHas(_ key: KeyPath<AdmFmt, Bool>) -> Bool {
        let r = textView.selectedRange
        guard r.length > 0 else { return AdmFmt(textView.typingAttributes)[keyPath: key] }
        var all = true
        textView.textStorage.enumerateAttributes(in: r) { attrs, _, stop in
            if attrs[.attachment] == nil, !AdmFmt(attrs)[keyPath: key] { all = false; stop.pointee = true }
        }
        return all
    }

    private var colorAtCursor: String? {
        let r = textView.selectedRange
        let attrs = r.length > 0 ? textView.textStorage.attributes(at: r.location, effectiveRange: nil) : textView.typingAttributes
        return AdmFmt(attrs).color
    }

    /// 고른 글(없으면 다음에 칠 글)의 모양을 바꾼다
    private func applyFormat(_ change: (inout AdmFmt) -> Void) {
        UISelectionFeedbackGenerator().selectionChanged()
        let r = textView.selectedRange
        guard r.length > 0 else {
            var f = AdmFmt(textView.typingAttributes)
            change(&f)
            textView.typingAttributes = f.attributes
            refreshTools()
            return
        }
        let storage = textView.textStorage
        storage.beginEditing()
        storage.enumerateAttributes(in: r) { attrs, sub, _ in
            guard attrs[.attachment] == nil else { return }
            var f = AdmFmt(attrs)
            change(&f)
            storage.setAttributes(f.attributes, range: sub)
        }
        storage.endEditing()
        textView.selectedRange = r
        bodyChanged()
    }

    /// 웹 편집기와 같은 글자 색
    private static let textColors: [(name: String, css: String)] = [
        ("초록", "#12b76a"), ("파랑", "#2563eb"), ("빨강", "#dc2626"), ("주황", "#d97706"), ("보라", "#7c3aed"), ("회색", "#9b9a97"),
    ]

    private func styleMenu() -> [UIMenuElement] {
        func toggle(_ title: String, _ icon: String, _ key: WritableKeyPath<AdmFmt, Bool>) -> UIAction {
            let on = cursorHas(key)
            return UIAction(title: title, image: UIImage(systemName: icon), state: on ? .on : .off) { [weak self] _ in
                self?.applyFormat { $0[keyPath: key] = !on }
            }
        }
        let current = colorAtCursor
        var colors: [UIMenuElement] = [UIAction(title: "기본", state: current == nil ? .on : .off) { [weak self] _ in self?.applyFormat { $0.color = nil } }]
        colors += Self.textColors.map { c in
            UIAction(title: c.name, image: Self.dot(AdmFmt.uiColor(c.css) ?? AdmTheme.ink), state: current == c.css ? .on : .off) { [weak self] _ in
                self?.applyFormat { $0.color = c.css }
            }
        }
        return [
            toggle("기울임", "italic", \.italic),
            toggle("밑줄", "underline", \.under),
            toggle("취소선", "strikethrough", \.strike),
            UIMenu(title: "글자 색", image: UIImage(systemName: "paintpalette"), children: colors),
        ]
    }

    static func baseAttributes(bold: Bool) -> [NSAttributedString.Key: Any] { AdmFmt(bold: bold).attributes }

    private static func prettyClock(_ hhmm: String) -> String {
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2 else { return hhmm }
        let h = parts[0], m = parts[1]
        let h12 = h % 12 == 0 ? 12 : h % 12
        return "\(h < 12 ? "오전" : "오후") \(h12):\(String(format: "%02d", m))"
    }

    private static func prettyTime(_ iso: String?) -> String? {
        guard let iso, iso.count >= 16 else { return nil }
        return "\(AdmTheme.dayLabel(String(iso.prefix(10)))) \(iso.dropFirst(11).prefix(5))"
    }

    // MARK: 키보드

    @objc private func keyboardWillShow() {
        keyboardUp = true
        navigationItem.setLeftBarButton(keyboardItem, animated: true)
    }

    @objc private func keyboardWillHide() {
        keyboardUp = false
        navigationItem.setLeftBarButton(cancelItem, animated: true)
    }

    // MARK: 날짜·시간·카테고리

    private func pickDate() {
        view.endEditing(true)
        let current = AdmTheme.dayFormatter.date(from: date) ?? Date()
        let sheet = AdmPickerSheet(mode: .date, date: current, allowClear: false) { [weak self] picked in
            guard let self, let picked else { return }
            let next = AdmTheme.dayFormatter.string(from: picked)
            // 시작일을 옮기면 띠 길이는 그대로
            self.endDate = self.endDate.map { AdmTheme.addDays($0, AdmTheme.diffDays(self.date, next)) }
            self.date = next
            self.metaDirty = true
            self.refreshMeta()
        }
        present(sheet, animated: true)
    }

    private func pickEnd() {
        view.endEditing(true)
        let start = AdmTheme.dayFormatter.date(from: date) ?? Date()
        let current = endDate.flatMap { AdmTheme.dayFormatter.date(from: $0) } ?? start
        present(AdmPickerSheet(mode: .date, date: current, allowClear: endDate != nil, minimum: start, clearTitle: "종료일 없음") { [weak self] picked in
            self?.setEnd(picked.map { AdmTheme.dayFormatter.string(from: $0) })
        }, animated: true)
    }

    /// 시작일과 같거나 앞이면 하루짜리
    private func setEnd(_ iso: String?) {
        endDate = iso.flatMap { $0 > date ? $0 : nil }
        metaDirty = true
        refreshMeta()
    }

    private func pickTime() {
        view.endEditing(true)
        let current = AdmTheme.timeFormatter.date(from: time ?? "09:00") ?? Date()
        let sheet = AdmPickerSheet(mode: .time, date: current, allowClear: time != nil) { [weak self] picked in
            guard let self else { return }
            self.time = picked.map { AdmTheme.timeFormatter.string(from: $0) }
            self.metaDirty = true
            self.refreshMeta()
        }
        present(sheet, animated: true)
    }

    private func categoryMenu() -> [UIMenuElement] {
        var items: [UIMenuElement] = AdmScheduleMeta.categories.map { c in
            UIAction(title: c.name, image: Self.dot(AdmTheme.tone(c.color).text), state: c.id == categoryId ? .on : .off) { [weak self] _ in
                self?.categoryId = c.id
                self?.categoryName = c.name
                self?.metaDirty = true
                self?.refreshMeta()
            }
        }
        items.append(UIAction(title: "카테고리 없음", state: categoryId == nil ? .on : .off) { [weak self] _ in
            self?.categoryId = nil
            self?.categoryName = nil
            self?.metaDirty = true
            self?.refreshMeta()
        })
        return items
    }

    private static func dot(_ color: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12)).image { _ in
            color.setFill()
            UIBezierPath(ovalIn: CGRect(x: 1, y: 1, width: 10, height: 10)).fill()
        }.withRenderingMode(.alwaysOriginal)
    }

    private func moreMenu() -> [UIMenuElement] {
        var items: [UIMenuElement] = [
            UIAction(title: "시작일 바꾸기", image: UIImage(systemName: "calendar")) { [weak self] _ in self?.pickDate() },
            UIAction(title: endDate == nil ? "종료일 추가" : "종료일 바꾸기", image: UIImage(systemName: "calendar.badge.clock")) { [weak self] _ in self?.pickEnd() },
            UIAction(title: time == nil ? "시간 추가" : "시간 바꾸기", image: UIImage(systemName: "clock")) { [weak self] _ in self?.pickTime() },
        ]
        if let eventId {
            items.append(UIMenu(options: .displayInline, children: [
                UIAction(title: "일정 삭제", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in self?.deleteEvent(eventId) },
            ]))
        }
        return items
    }

    private func deleteEvent(_ id: Int) {
        admConfirmDelete("일정을 지울까요?", message: titleField.text) { [weak self] in
            guard let self else { return }
            self.admRun("지웠어요", { try await AdmAPI.call("DELETE", "events/\(id)") }, then: {
                self.onChange?()
                self.dismiss(animated: true)
            })
        }
    }

    // MARK: 저장

    private func cancelTapped() {
        if metaDirty || bodyEdited {
            admConfirmDelete(eventId == nil ? "작성 중인 일정을 버릴까요?" : "고친 내용을 버릴까요?", confirm: "버리기") { [weak self] in
                self?.dismiss(animated: true)
            }
        } else {
            dismiss(animated: true)
        }
    }

    private func save(close: Bool, then: (() -> Void)? = nil) {
        guard loaded, !saving else { return }
        if close { view.endEditing(true) }
        let title = (titleField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let html: String? = bodyEdited ? AdmBodyCodec.encode(textView.attributedText) : nil
        let meta: [String: Any] = ["title": title, "event_date": date, "end_date": endDate ?? "", "event_time": time ?? "", "category_id": categoryId ?? 0]
        let wasNew = eventId == nil
        saving = true
        refreshDone()
        Task { @MainActor in
            defer {
                saving = false
                refreshDone()
            }
            do {
                var id = eventId
                if let existing = id {
                    if metaDirty { _ = try await AdmAPI.call("PATCH", "events/\(existing)", body: meta) }
                } else {
                    let result = try await AdmAPI.call("POST", "events", body: meta)
                    guard let created = result["event"]["id"].int else { throw APIError.http(500, nil) }
                    id = created
                    eventId = created
                    if title.isEmpty { titleField.text = result["event"]["title"].str }   // 빈 제목 = 서버 자동 제목
                }
                if let html, let id {
                    _ = try await AdmAPI.call("PUT", "events/\(id)/body", body: ["html": html])
                }
                metaDirty = false
                if html != nil { bodyEdited = false }
                onChange?()
                if close {
                    OLToast.show(wasNew ? "일정을 등록했어요" : "저장했어요", kind: .success)
                    dismiss(animated: true)
                } else {
                    if wasNew { doneItem.title = "완료" }
                    if then == nil { OLToast.show("저장했어요", kind: .success) }
                    refreshMeta()
                    then?()
                }
            } catch {
                admHandle(error)
            }
        }
    }

    // MARK: 본문 편집(굵게·목록·사진)

    private func bodyChanged() {
        bodyEdited = true
        placeholder.isHidden = textView.textStorage.length > 0
        if textView.textStorage.length == 0 {
            var f = AdmFmt(textView.typingAttributes)
            f.block = nil
            textView.typingAttributes = f.attributes
        }
        refreshDone()
        refreshTools()
    }

    func textViewDidChange(_ textView: UITextView) { bodyChanged() }

    func textViewDidChangeSelection(_ textView: UITextView) { refreshTools() }

    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        guard text == "\n" else { return true }
        // 목록 줄에서 줄바꿈 = 다음 줄도 '• ' · 빈 목록 줄에서 줄바꿈 = 목록 끝
        let ns = textView.textStorage.string as NSString
        let para = ns.paragraphRange(for: NSRange(location: range.location, length: 0))
        var line = ns.substring(with: para)
        if line.hasSuffix("\n") { line.removeLast() }
        let storage = textView.textStorage
        let block = para.length > 0 ? AdmFmt(storage.attributes(at: para.location, effectiveRange: nil)).block : nil
        var marker = "• ", next = "• "
        var nextFormat = AdmFmt()
        if block == .ol, let n = AdmBodyCodec.orderedMarker(line) {
            marker = "\(n). "
            next = "\(n + 1). "
            nextFormat.block = .ol
        } else if block == .h2 || block == .h3 {   // 제목 다음 줄은 보통 글
            storage.replaceCharacters(in: range, with: NSAttributedString(string: "\n", attributes: AdmFmt().attributes))
            textView.selectedRange = NSRange(location: range.location + 1, length: 0)
            textView.typingAttributes = AdmFmt().attributes
            bodyChanged()
            return false
        } else if !line.hasPrefix("• ") {
            return true
        }
        if line == marker {
            storage.replaceCharacters(in: NSRange(location: para.location, length: (marker as NSString).length), with: "")
            textView.selectedRange = NSRange(location: para.location, length: 0)
        } else {
            let insert = NSAttributedString(string: "\n" + next, attributes: nextFormat.attributes)
            storage.replaceCharacters(in: range, with: insert)
            textView.selectedRange = NSRange(location: range.location + insert.length, length: 0)
        }
        textView.typingAttributes = Self.baseAttributes(bold: false)
        bodyChanged()
        return false
    }

    private func toggleBold() {
        let on = isBoldAtCursor
        applyFormat { $0.bold = !on }
    }

    private func toggleList() {
        UISelectionFeedbackGenerator().selectionChanged()
        if !textView.isFirstResponder { textView.becomeFirstResponder() }
        let storage = textView.textStorage
        let ns = storage.string as NSString
        let sel = textView.selectedRange
        let para = ns.paragraphRange(for: sel)
        // 고른 문단들의 줄 시작 위치
        var starts: [Int] = []
        var loc = para.location
        repeat {
            starts.append(loc)
            let line = ns.lineRange(for: NSRange(location: loc, length: 0))
            if line.length == 0 { break }
            loc = NSMaxRange(line)
        } while loc < NSMaxRange(para)
        let all = starts.allSatisfy { ns.length >= $0 + 2 && ns.substring(with: NSRange(location: $0, length: 2)) == "• " }
        storage.beginEditing()
        for start in starts.reversed() {
            if all {
                storage.replaceCharacters(in: NSRange(location: start, length: 2), with: "")
            } else if !(ns.length >= start + 2 && ns.substring(with: NSRange(location: start, length: 2)) == "• ") {
                storage.replaceCharacters(in: NSRange(location: start, length: 0), with: NSAttributedString(string: "• ", attributes: Self.baseAttributes(bold: false)))
            }
        }
        storage.endEditing()
        let shift = starts.filter { $0 <= sel.location }.count * (all ? -2 : 2)
        textView.selectedRange = NSRange(location: max(para.location, min(storage.length, sel.location + shift)), length: 0)
        bodyChanged()
    }

    private func pickPhoto() {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 10
        config.selection = .ordered
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        present(picker, animated: true)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        let providers = results.map(\.itemProvider).filter { $0.canLoadObject(ofClass: UIImage.self) }
        guard !providers.isEmpty else { return }
        photoButton.isEnabled = false
        OLToast.show(providers.count > 1 ? "사진 \(providers.count)장을 올리는 중이에요" : "사진을 올리는 중이에요")
        Task { @MainActor in
            defer { photoButton.isEnabled = true }
            // 고른 차례대로 올리고 차례대로 넣는다
            for provider in providers {
                guard let image = await Self.loadImage(provider) else { continue }
                do {
                    let url = try await AdmAPI.upload(image, folder: "event")
                    insertImage(image, url: url)
                } catch {
                    admHandle(error)
                    break
                }
            }
        }
    }

    private static func loadImage(_ provider: NSItemProvider) async -> UIImage? {
        await withCheckedContinuation { continuation in
            provider.loadObject(ofClass: UIImage.self) { object, _ in continuation.resume(returning: object as? UIImage) }
        }
    }

    /// 그림은 한 줄을 통째로 차지한다(앞뒤 줄바꿈)
    private func insertImage(_ image: UIImage, url: String) {
        let attachment = AdmImageAttachment(url: url)
        attachment.setDisplay(image, width: textWidth)
        let storage = textView.textStorage
        let ns = storage.string as NSString
        var at = textView.selectedRange.location
        if at > storage.length { at = storage.length }
        let piece = NSMutableAttributedString()
        if at > 0, ns.character(at: at - 1) != 10 { piece.append(NSAttributedString(string: "\n", attributes: Self.baseAttributes(bold: false))) }
        let imageText = NSMutableAttributedString(attachment: attachment)
        imageText.addAttributes(Self.baseAttributes(bold: false), range: NSRange(location: 0, length: imageText.length))
        piece.append(imageText)
        piece.append(NSAttributedString(string: "\n", attributes: Self.baseAttributes(bold: false)))
        storage.replaceCharacters(in: textView.selectedRange, with: piece)
        textView.selectedRange = NSRange(location: at + piece.length, length: 0)
        textView.typingAttributes = Self.baseAttributes(bold: false)
        bodyChanged()
        textView.scrollRangeToVisible(textView.selectedRange)
    }

    // MARK: 제목 칸

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if loaded {
            textView.becomeFirstResponder()
        } else {
            textField.resignFirstResponder()
        }
        return true
    }
}

// MARK: - 날짜·시간 고르기 시트(네이티브 시트 + 유리 단추)

final class AdmPickerSheet: UIViewController {
    private let picker = UIDatePicker()
    private let mode: UIDatePicker.Mode
    private let allowClear: Bool
    private let clearTitle: String
    private let onPick: (Date?) -> Void

    init(mode: UIDatePicker.Mode, date: Date, allowClear: Bool, minimum: Date? = nil, clearTitle: String = "시간 없음", onPick: @escaping (Date?) -> Void) {
        self.mode = mode
        self.allowClear = allowClear
        self.clearTitle = clearTitle
        self.onPick = onPick
        super.init(nibName: nil, bundle: nil)
        picker.timeZone = TimeZone(identifier: "Asia/Seoul")
        picker.minimumDate = minimum
        picker.date = date
        modalPresentationStyle = .pageSheet
        if let sheet = sheetPresentationController {
            let height: CGFloat = mode == .date ? 440 : 330
            sheet.detents = [.custom(identifier: .init("adm-picker")) { _ in height }]
            sheet.prefersGrabberVisible = true
            sheet.preferredCornerRadius = 28
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        if #available(iOS 26.0, *) {} else { view.backgroundColor = AdmTheme.surface }
        picker.datePickerMode = mode
        picker.locale = Locale(identifier: "ko_KR")
        picker.tintColor = AdmThemes.solid
        if mode == .date {
            picker.preferredDatePickerStyle = .inline
            picker.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                UISelectionFeedbackGenerator().selectionChanged()
                self.onPick(self.picker.date)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { self.dismiss(animated: true) }
            }, for: .valueChanged)
        } else {
            picker.preferredDatePickerStyle = .wheels
            picker.minuteInterval = 5
        }
        picker.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(picker)

        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 10
        row.distribution = .fillEqually
        row.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(row)
        if allowClear {
            row.addArrangedSubview(button(clearTitle, prominent: false) { [weak self] in
                self?.onPick(nil)
                self?.dismiss(animated: true)
            })
        }
        row.addArrangedSubview(button(mode == .date ? "닫기" : "완료", prominent: mode != .date) { [weak self] in
            guard let self else { return }
            if self.mode != .date { self.onPick(self.picker.date) }
            self.dismiss(animated: true)
        })
        NSLayoutConstraint.activate([
            picker.topAnchor.constraint(equalTo: view.topAnchor, constant: mode == .date ? 22 : 28),
            picker.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            picker.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            row.topAnchor.constraint(greaterThanOrEqualTo: picker.bottomAnchor, constant: 8),
            row.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            row.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            row.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
            row.heightAnchor.constraint(equalToConstant: 50),
        ])
    }

    private func button(_ title: String, prominent: Bool, action: @escaping () -> Void) -> UIButton {
        var c: UIButton.Configuration
        if #available(iOS 26.0, *) { c = prominent ? .prominentGlass() : .glass() } else {
            c = prominent ? .filled() : .gray()
        }
        c.cornerStyle = .capsule
        if prominent { c.baseBackgroundColor = AdmThemes.solid; c.baseForegroundColor = .white } else { c.baseForegroundColor = AdmTheme.ink }
        c.attributedTitle = AttributedString(title, attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 17, weight: .semibold)]))
        let b = UIButton(configuration: c)
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }
}

// MARK: - 본문 그림 붙임(올린 주소를 기억)

final class AdmImageAttachment: NSTextAttachment {
    let url: String

    init(url: String) {
        self.url = url
        super.init(data: nil, ofType: nil)
        let w: CGFloat = 300
        image = Self.placeholder(CGSize(width: w, height: w * 0.62))
        bounds = CGRect(x: 0, y: 0, width: w, height: w * 0.62)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// 글 폭에 맞춰 둥근 모서리 그림으로
    func setDisplay(_ source: UIImage, width: CGFloat) {
        let ratio = source.size.width > 0 ? source.size.height / source.size.width : 0.62
        let size = CGSize(width: width, height: min(width * ratio, width * 1.6))
        image = UIGraphicsImageRenderer(size: size).image { _ in
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 12).addClip()
            source.draw(in: CGRect(origin: .zero, size: size))
        }
        bounds = CGRect(origin: .zero, size: size)
    }

    private static func placeholder(_ size: CGSize) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { _ in
            UIColor.gray.withAlphaComponent(0.15).setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 12).fill()
        }
    }
}

// MARK: - 글 모양 한 벌(웹 편집기 서식 = 서버 sanitize 가 남기는 것과 같은 범위)

extension NSAttributedString.Key {
    fileprivate static let admColor = NSAttributedString.Key("admColor")
    fileprivate static let admBack = NSAttributedString.Key("admBack")
    fileprivate static let admLink = NSAttributedString.Key("admLink")
    fileprivate static let admBlock = NSAttributedString.Key("admBlock")
}

struct AdmFmt {
    enum Block: String { case h2, h3, quote, code, ol }
    var bold = false
    var italic = false
    var under = false
    var strike = false
    /// CSS 색 글자 그대로(#rrggbb · rgb() · 이름) — 저장할 때 원래 값이 바뀌지 않게
    var color: String?
    var back: String?
    var link: String?
    var block: Block?

    init(bold: Bool = false) { self.bold = bold }

    init(_ a: [NSAttributedString.Key: Any]) {
        block = (a[.admBlock] as? String).flatMap(Block.init)
        bold = (a[.font] as? UIFont)?.fontDescriptor.symbolicTraits.contains(.traitBold) ?? false
        italic = ((a[.obliqueness] as? NSNumber)?.doubleValue ?? 0) > 0
        under = ((a[.underlineStyle] as? NSNumber)?.intValue ?? 0) != 0
        strike = ((a[.strikethroughStyle] as? NSNumber)?.intValue ?? 0) != 0
        color = a[.admColor] as? String
        back = a[.admBack] as? String
        link = a[.admLink] as? String
    }

    var attributes: [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 5
        p.paragraphSpacing = 2
        if block == .quote { p.firstLineHeadIndent = 14; p.headIndent = 14 }
        var font = UIFont.systemFont(ofSize: 17, weight: bold ? .bold : .regular)
        switch block {
        case .h2: font = .systemFont(ofSize: 22, weight: .bold)
        case .h3: font = .systemFont(ofSize: 19, weight: .bold)
        case .code: font = .monospacedSystemFont(ofSize: 15, weight: bold ? .bold : .regular)
        default: break
        }
        var out: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: p]
        out[.foregroundColor] = link != nil ? AdmTheme.brand : (color.flatMap(Self.uiColor) ?? (block == .quote ? AdmTheme.inkSoft : AdmTheme.ink))
        if italic { out[.obliqueness] = 0.18 }   // 한글은 기울임 글꼴이 없어 기울여 그린다
        if under { out[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if strike { out[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        if let back, let c = Self.uiColor(back) { out[.backgroundColor] = c.withAlphaComponent(0.35) }
        out[.admColor] = color
        out[.admBack] = back
        out[.admLink] = link
        out[.admBlock] = block?.rawValue
        return out
    }

    private static let names: [String: UInt32] = [
        "red": 0xFF0000, "blue": 0x0000FF, "green": 0x008000, "orange": 0xFFA500, "purple": 0x800080, "yellow": 0xFFFF00,
        "gray": 0x808080, "grey": 0x808080, "pink": 0xFFC0CB, "brown": 0xA52A2A, "navy": 0x000080, "teal": 0x008080, "white": 0xFFFFFF, "black": 0,
    ]

    /// 아주 어두운 글자색(웹 기본 #37352f 등)은 nil = 화면 글자색(다크에서도 보이게)
    static func uiColor(_ css: String) -> UIColor? {
        let s = css.trimmingCharacters(in: .whitespaces).lowercased()
        var hex: UInt32?
        if s.hasPrefix("#") {
            var h = String(s.dropFirst())
            if h.count == 3 || h.count == 4 { h = h.prefix(3).map { "\($0)\($0)" }.joined() }
            hex = h.count >= 6 ? UInt32(h.prefix(6), radix: 16) : nil
        } else if s.hasPrefix("rgb") {
            let n = s.split(whereSeparator: { !$0.isNumber }).compactMap { UInt32($0) }
            if n.count >= 3 { hex = (min(n[0], 255) << 16) | (min(n[1], 255) << 8) | min(n[2], 255) }
        } else {
            hex = names[s]
        }
        guard let v = hex else { return nil }
        let r = Double((v >> 16) & 0xFF), g = Double((v >> 8) & 0xFF), b = Double(v & 0xFF)
        return 0.299 * r + 0.587 * g + 0.114 * b < 62 && max(r, g, b) < 90 ? nil : UIColor(admHex: v)
    }
}

// MARK: - 본문 HTML ↔ 글

/// 웹 편집기(RichEditor)·서버 sanitize 가 남기는 태그 전부: p div br · b strong i em u s · span(색·굵기·밑줄) · a · ul ol li · h2 h3 · blockquote · code · img
enum AdmBodyCodec {
    private static let tagRE = try! NSRegularExpression(pattern: "^<\\s*(/?)\\s*([a-zA-Z0-9]+)([^>]*)>")
    private static let tokenRE = try! NSRegularExpression(pattern: "<[^>]*>|[^<]+")
    private static let markerRE = try! NSRegularExpression(pattern: "^(\\d{1,3})\\. ")
    private static let blocks: Set<String> = ["p", "div", "ul", "ol", "li", "h2", "h3", "blockquote"]

    private static func attribute(_ name: String, in attrs: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: "\\b\(name)\\s*=\\s*(\"([^\"]*)\"|'([^']*)')", options: .caseInsensitive) else { return nil }
        let ns = attrs as NSString
        guard let m = re.firstMatch(in: attrs, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: m.range(at: 2).location != NSNotFound ? m.range(at: 2) : m.range(at: 3))
    }

    private static func style(_ css: String, on f: inout AdmFmt) {
        for part in css.split(separator: ";") {
            let kv = part.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard kv.count == 2 else { continue }
            let value = kv[1]
            switch kv[0].lowercased() {
            case "color": f.color = value
            case "background-color": f.back = value
            case "font-weight": f.bold = value.lowercased() == "bold" || (Int(value) ?? 400) >= 600
            case "text-decoration":
                if value.lowercased() == "underline" { f.under = true }
                if value.lowercased() == "line-through" { f.strike = true }
            default: break
            }
        }
    }

    static func decode(_ html: String, width: CGFloat) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let ns = html as NSString
        var f = AdmFmt()
        var stack: [(tag: String, before: AdmFmt)] = []
        var lists: [Int?] = []          // nil = 점 목록, 수 = 번호 목록의 마지막 번호
        var fresh = true                // 줄 맨 앞(또는 목록 표시 바로 뒤)
        var breakBefore = false         // 앞에서 묶음이 닫혔다 → 다음 글은 새 줄
        func add(_ s: String, _ fmt: AdmFmt) { out.append(NSAttributedString(string: s, attributes: fmt.attributes)) }
        func newline() { add("\n", AdmFmt()); fresh = true; breakBefore = false }
        func lineStart() { if !fresh { newline() }; breakBefore = false }

        for m in tokenRE.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let token = ns.substring(with: m.range)
            guard token.hasPrefix("<") else {
                let collapsed = token.replacingOccurrences(of: "[ \\t\\r\\n]+", with: " ", options: .regularExpression)
                if collapsed == " ", fresh || breakBefore { continue }
                if breakBefore { lineStart() }
                add(entities(collapsed), f)
                fresh = false
                continue
            }
            let t = token as NSString
            guard let tm = tagRE.firstMatch(in: token, range: NSRange(location: 0, length: t.length)) else { continue }
            let closing = t.length > 1 && t.substring(with: tm.range(at: 1)) == "/"
            let tag = t.substring(with: tm.range(at: 2)).lowercased()
            let attrs = t.substring(with: tm.range(at: 3))
            if tag == "br" { newline(); continue }
            if tag == "img" {
                guard let src = attribute("src", in: attrs) else { continue }
                lineStart()
                let attachment = AdmImageAttachment(url: entities(src))
                attachment.bounds = CGRect(x: 0, y: 0, width: width, height: width * 0.62)
                let piece = NSMutableAttributedString(attachment: attachment)
                piece.addAttributes(AdmFmt().attributes, range: NSRange(location: 0, length: piece.length))
                out.append(piece)
                newline()
                continue
            }
            if closing {
                if let i = stack.lastIndex(where: { $0.tag == tag }) {
                    f = stack[i].before
                    stack.removeSubrange(i...)
                }
                if tag == "ul" || tag == "ol" { _ = lists.popLast() }
                if blocks.contains(tag) { breakBefore = !fresh }
                continue
            }
            if blocks.contains(tag) { lineStart() }
            stack.append((tag, f))
            switch tag {
            case "ul": lists.append(nil)
            case "ol": lists.append(0)
            case "li":
                if let last = lists.last, let n = last {
                    lists[lists.count - 1] = n + 1
                    var marker = AdmFmt()
                    marker.block = .ol
                    add("\(n + 1). ", marker)
                } else {
                    add("• ", AdmFmt())
                }
                fresh = true
            case "b", "strong": f.bold = true
            case "i", "em": f.italic = true
            case "u": f.under = true
            case "s": f.strike = true
            case "a": f.link = attribute("href", in: attrs).map(entities)
            case "h2": f.block = .h2
            case "h3": f.block = .h3
            case "blockquote": f.block = .quote
            case "code": f.block = .code
            default: break
            }
            if let css = attribute("style", in: attrs) { style(entities(css), on: &f) }
        }
        while out.string.hasSuffix("\n") { out.deleteCharacters(in: NSRange(location: out.length - 1, length: 1)) }
        return out
    }

    static func orderedMarker(_ line: String) -> Int? {
        let ns = line as NSString
        return markerRE.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)).flatMap { Int(ns.substring(with: $0.range(at: 1))) }
    }

    static func encode(_ text: NSAttributedString) -> String {
        let s = text.string as NSString
        guard s.length > 0, !(text.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !hasAttachment(text)) else { return "" }
        var html = ""
        var open: String?      // 지금 열린 묶음(ul · ol · blockquote)
        func group(_ tag: String?) {
            guard tag != open else { return }
            if let open { html += "</\(open)>" }
            if let tag { html += "<\(tag)>" }
            open = tag
        }
        var start = 0
        var ranges: [NSRange] = []
        for i in 0..<s.length where s.character(at: i) == 10 {
            ranges.append(NSRange(location: start, length: i - start))
            start = i + 1
        }
        ranges.append(NSRange(location: start, length: s.length - start))
        for r in ranges {
            let line = s.substring(with: r)
            let block = r.length > 0 ? AdmFmt(text.attributes(at: r.location, effectiveRange: nil)).block : nil
            if line.hasPrefix("• ") {
                group("ul")
                html += "<li>" + inline(text, NSRange(location: r.location + 2, length: r.length - 2)) + "</li>"
            } else if block == .ol, let n = orderedMarker(line) {
                let skip = "\(n). ".count
                group("ol")
                html += "<li>" + inline(text, NSRange(location: r.location + skip, length: r.length - skip)) + "</li>"
            } else if block == .quote {
                group("blockquote")
                html += "<p>" + inline(text, r) + "</p>"
            } else {
                group(nil)
                switch block {
                case .h2: html += "<h2>" + inline(text, r) + "</h2>"
                case .h3: html += "<h3>" + inline(text, r) + "</h3>"
                default: html += line.isEmpty ? "<p><br></p>" : "<p>" + inline(text, r) + "</p>"
                }
            }
        }
        group(nil)
        return html
    }

    private static func hasAttachment(_ text: NSAttributedString) -> Bool {
        var found = false
        text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: text.length)) { v, _, stop in
            if v is AdmImageAttachment { found = true; stop.pointee = true }
        }
        return found
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func inline(_ text: NSAttributedString, _ range: NSRange) -> String {
        guard range.length > 0 else { return "<br>" }
        var html = ""
        text.enumerateAttributes(in: range) { attrs, sub, _ in
            if let a = attrs[.attachment] as? AdmImageAttachment {
                html += "<img src=\"\(a.url.replacingOccurrences(of: "\"", with: ""))\">"
                return
            }
            let raw = (text.string as NSString).substring(with: sub).replacingOccurrences(of: "\u{FFFC}", with: "")
            guard !raw.isEmpty else { return }
            let f = AdmFmt(attrs)
            var piece = escape(raw)
            if f.block == .code { piece = "<code>\(piece)</code>" }
            if f.strike { piece = "<s>\(piece)</s>" }
            if f.under { piece = "<u>\(piece)</u>" }
            if f.italic { piece = "<em>\(piece)</em>" }
            if f.bold, f.block != .h2, f.block != .h3 { piece = "<strong>\(piece)</strong>" }
            let css = [f.color.map { "color: \($0)" }, f.back.map { "background-color: \($0)" }].compactMap { $0 }.joined(separator: "; ")
            if !css.isEmpty { piece = "<span style=\"\(escape(css))\">\(piece)</span>" }
            if let link = f.link { piece = "<a href=\"\(escape(link))\">\(piece)</a>" }
            html += piece
        }
        return html
    }

    private static func entities(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = s
        for (k, v) in ["&nbsp;": "\u{00A0}", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'"] { out = out.replacingOccurrences(of: k, with: v) }
        if let re = try? NSRegularExpression(pattern: "&#(\\d+);") {
            let ns = out as NSString
            for m in re.matches(in: out, range: NSRange(location: 0, length: ns.length)).reversed() {
                if let code = UInt32(ns.substring(with: m.range(at: 1))), let scalar = Unicode.Scalar(code) {
                    out = (out as NSString).replacingCharacters(in: m.range, with: String(Character(scalar)))
                }
            }
        }
        return out.replacingOccurrences(of: "&amp;", with: "&")
    }
}
