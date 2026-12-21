import PhotosUI
import UIKit

// 일정 글쓰기 화면(사장 261209 "캘린더 글 쓸 때 이 화면으로 — 레이아웃 그대로, 단추는 네이티브 글래스")
// 위 = [취소 | 키보드 내림]  '일정 · 카테고리 ▼'  [등록]   ← iOS 26 막대 단추 = 네이티브 유리
// 본문 = 큰 제목 · 줄 · 날짜/시간 줄 · 본문(사진·굵게·목록) · 아래 도구 줄(유리 묶음 + 저장)
// 저장 = 새 일정 POST events → 본문 PUT events/{id}/body(웹과 같은 sanitize). 서식이 많은 본문은 읽기 전용 + 웹 편집기.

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
    private var time: String?
    private var categoryId: Int?
    private var categoryName: String?
    private var updatedBy: String?
    private var updatedAt: String?
    private var loaded: Bool
    private var richBody = false
    private var metaDirty = false
    private var bodyEdited = false
    private var saving = false
    private var keyboardUp = false
    private var headerHeight: CGFloat = 0
    private var didFocus = false

    private static let side: CGFloat = 20
    private static let bodyFont = UIFont.systemFont(ofSize: 17, weight: .regular)
    private static let bodyBold = UIFont.systemFont(ofSize: 17, weight: .bold)
    private static let paper = AdmTheme.dyn(0x0B1226, 0xFFFFFF)

    private let textView = UITextView(usingTextLayoutManager: false)
    private let header = UIView()
    private let titleField = UITextField()
    private let dateButton = UIButton(type: .system)
    private let timeButton = UIButton(type: .system)
    private let timeClear = UIButton(type: .system)
    private let note = UILabel()
    private let placeholder = UILabel()
    private let titleButton = UIButton(type: .system)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let bar = UIView()
    private let photoButton = UIButton(type: .system)
    private let boldButton = UIButton(type: .system)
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

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 웹 편집기에서 돌아오면 본문을 다시 받는다
        if richBody, loaded, let eventId, !(navigationController?.isBeingPresented ?? true) { reloadBody(eventId) }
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
        timeButton.addAction(UIAction { [weak self] _ in self?.pickTime() }, for: .touchUpInside)
        var x = UIButton.Configuration.plain()
        x.image = UIImage(systemName: "xmark.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .regular))
        x.baseForegroundColor = AdmTheme.inkMuted
        x.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 2, bottom: 8, trailing: 8)
        timeClear.configuration = x
        timeClear.accessibilityLabel = "시간 지우기"
        timeClear.addAction(UIAction { [weak self] _ in
            self?.time = nil
            self?.metaDirty = true
            self?.refreshMeta()
        }, for: .touchUpInside)
        let meta = UIStackView(arrangedSubviews: [dateButton, timeButton, timeClear, UIView()])
        meta.axis = .horizontal
        meta.spacing = 14
        meta.setCustomSpacing(0, after: timeButton)
        meta.alignment = .center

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
        let tools = UIStackView(arrangedSubviews: [photoButton, boldButton, listButton, moreButton])
        tools.axis = .horizontal
        tools.spacing = 2
        tools.translatesAutoresizingMaskIntoConstraints = false
        group.contentView.addSubview(tools)

        let items: [(UIButton, String, String)] = [(photoButton, "camera", "사진 넣기"), (boldButton, "bold", "굵게"), (listButton, "list.bullet", "목록"), (moreButton, "ellipsis", "더 보기")]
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

    private func reloadBody(_ id: Int) {
        Task { @MainActor in
            guard let json = try? await AdmAPI.call("GET", "events/\(id)") else { return }
            let event = AdmEvent(json["event"])
            updatedBy = event.updatedBy
            updatedAt = event.updatedAt
            applyBody(event.bodyHTML)
            refreshMeta()
            refreshTools()
        }
    }

    private func applyBody(_ html: String?) {
        let source = html ?? ""
        richBody = !AdmBodyCodec.isSimple(source)
        if richBody {
            textView.attributedText = AdmHTML.attributed(source) ?? NSAttributedString()
            textView.isEditable = false
        } else {
            textView.attributedText = AdmBodyCodec.decode(source, width: textWidth)
            textView.isEditable = true
            textView.typingAttributes = Self.baseAttributes(bold: false)
            loadImages()
        }
        bodyEdited = false
        placeholder.isHidden = textView.attributedText.length > 0 || richBody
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
        let timeText = time.map(Self.prettyClock) ?? "시간 추가"
        timeButton.configuration?.attributedTitle = AttributedString(timeText, attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 15, weight: .medium)]))
        timeButton.configuration?.baseForegroundColor = time == nil ? AdmTheme.inkMuted : AdmTheme.inkSoft
        timeClear.isHidden = time == nil

        if richBody {
            note.text = "링크·색 같은 서식이 있는 본문이라 여기선 읽기만 돼요. ··· › 웹 편집기에서 고쳐 주세요."
            note.isHidden = false
        } else if eventId != nil, let updatedBy {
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
        let editable = loaded && !richBody
        for b in [photoButton, boldButton, listButton] {
            b.isEnabled = editable
            b.alpha = editable ? 1 : 0.35
        }
        let bold = isBoldAtCursor
        boldButton.configuration?.baseForegroundColor = bold ? AdmThemes.solid : AdmTheme.ink
        boldButton.configuration?.background.backgroundColor = bold ? AdmTheme.brandSoft : .clear
        boldButton.accessibilityTraits = bold ? [.button, .selected] : .button
    }

    private var isBoldAtCursor: Bool {
        let r = textView.selectedRange
        if r.length > 0 {
            var all = true
            textView.textStorage.enumerateAttribute(.font, in: r) { v, _, stop in
                if !Self.isBold(v as? UIFont) { all = false; stop.pointee = true }
            }
            return all
        }
        return Self.isBold(textView.typingAttributes[.font] as? UIFont)
    }

    private static func isBold(_ font: UIFont?) -> Bool { font?.fontDescriptor.symbolicTraits.contains(.traitBold) ?? false }

    static func baseAttributes(bold: Bool) -> [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 5
        p.paragraphSpacing = 2
        return [.font: bold ? bodyBold : bodyFont, .foregroundColor: AdmTheme.ink, .paragraphStyle: p]
    }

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
            self.date = AdmTheme.dayFormatter.string(from: picked)
            self.metaDirty = true
            self.refreshMeta()
        }
        present(sheet, animated: true)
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
            UIAction(title: "날짜 바꾸기", image: UIImage(systemName: "calendar")) { [weak self] _ in self?.pickDate() },
            UIAction(title: time == nil ? "시간 추가" : "시간 바꾸기", image: UIImage(systemName: "clock")) { [weak self] _ in self?.pickTime() },
        ]
        if let eventId {
            items.append(UIAction(title: "웹 편집기에서 본문 고치기", image: UIImage(systemName: "globe")) { [weak self] _ in self?.openWebEditor(eventId) })
            items.append(UIMenu(options: .displayInline, children: [
                UIAction(title: "일정 삭제", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in self?.deleteEvent(eventId) },
            ]))
        }
        return items
    }

    private func openWebEditor(_ id: Int) {
        let go = { [weak self] in
            guard let self else { return }
            self.richBody = true   // 돌아오면 다시 받기
            self.navigationController?.pushViewController(WebTabViewController(path: "/admin/schedule/event/\(id)", title: "본문 편집", kind: .adminTab), animated: true)
        }
        if metaDirty || bodyEdited { save(close: false, then: go) } else { go() }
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
        let html: String? = (!richBody && bodyEdited) ? AdmBodyCodec.encode(textView.attributedText) : nil
        let meta: [String: Any] = ["title": title, "event_date": date, "event_time": time ?? "", "category_id": categoryId ?? 0]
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
        placeholder.isHidden = textView.textStorage.length > 0 || richBody
        if textView.textStorage.length == 0 {
            let bold = Self.isBold(textView.typingAttributes[.font] as? UIFont)
            textView.typingAttributes = Self.baseAttributes(bold: bold)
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
        guard line.hasPrefix("• ") else { return true }
        let storage = textView.textStorage
        if line == "• " {
            storage.replaceCharacters(in: NSRange(location: para.location, length: 2), with: "")
            textView.selectedRange = NSRange(location: para.location, length: 0)
        } else {
            let insert = NSAttributedString(string: "\n• ", attributes: Self.baseAttributes(bold: false))
            storage.replaceCharacters(in: range, with: insert)
            textView.selectedRange = NSRange(location: range.location + insert.length, length: 0)
        }
        textView.typingAttributes = Self.baseAttributes(bold: false)
        bodyChanged()
        return false
    }

    private func toggleBold() {
        UISelectionFeedbackGenerator().selectionChanged()
        let r = textView.selectedRange
        let makeBold = !isBoldAtCursor
        if r.length > 0 {
            let storage = textView.textStorage
            storage.beginEditing()
            storage.enumerateAttribute(.attachment, in: r) { v, sub, _ in
                if v == nil { storage.addAttribute(.font, value: makeBold ? Self.bodyBold : Self.bodyFont, range: sub) }
            }
            storage.endEditing()
            textView.selectedRange = r
            bodyChanged()
        } else {
            var t = textView.typingAttributes
            t[.font] = makeBold ? Self.bodyBold : Self.bodyFont
            textView.typingAttributes = t
            refreshTools()
        }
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
            defer { photoButton.isEnabled = !richBody }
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
        if !richBody, loaded {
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
    private let onPick: (Date?) -> Void

    init(mode: UIDatePicker.Mode, date: Date, allowClear: Bool, onPick: @escaping (Date?) -> Void) {
        self.mode = mode
        self.allowClear = allowClear
        self.onPick = onPick
        super.init(nibName: nil, bundle: nil)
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
            row.addArrangedSubview(button("시간 없음", prominent: false) { [weak self] in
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

// MARK: - 본문 HTML ↔ 글(문단·굵게·목록·그림만 — 그 밖의 서식은 웹 편집기)

enum AdmBodyCodec {
    private static let simpleTags: Set<String> = ["p", "div", "br", "b", "strong", "img", "ul", "li", "span"]
    private static let tagRE = try! NSRegularExpression(pattern: "<\\s*(/?)\\s*([a-zA-Z0-9]+)([^>]*)>")
    private static let tokenRE = try! NSRegularExpression(pattern: "<[^>]*>|[^<]+")
    private static let srcRE = try! NSRegularExpression(pattern: "src\\s*=\\s*(\"([^\"]*)\"|'([^']*)')", options: .caseInsensitive)

    /// 앱에서 고쳐도 서식이 안 깨지는 본문인가
    static func isSimple(_ html: String) -> Bool {
        let ns = html as NSString
        for m in tagRE.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let tag = ns.substring(with: m.range(at: 2)).lowercased()
            let attrs = ns.substring(with: m.range(at: 3)).lowercased()
            if !simpleTags.contains(tag) { return false }
            if attrs.contains("style") { return false }
        }
        return true
    }

    static func decode(_ html: String, width: CGFloat) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let ns = html as NSString
        var bold = 0
        func attrs() -> [NSAttributedString.Key: Any] { AdminEventComposer.baseAttributes(bold: bold > 0) }
        func newline() { out.append(NSAttributedString(string: "\n", attributes: attrs())) }
        func lineStart() { if out.length > 0, !out.string.hasSuffix("\n") { newline() } }
        for m in tokenRE.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let token = ns.substring(with: m.range)
            if token.hasPrefix("<") {
                let t = token as NSString
                guard let tm = tagRE.firstMatch(in: token, range: NSRange(location: 0, length: t.length)) else { continue }
                let closing = t.substring(with: tm.range(at: 1)) == "/"
                let tag = t.substring(with: tm.range(at: 2)).lowercased()
                switch tag {
                case "br": newline()
                case "p", "div", "ul": if !closing { lineStart() }
                case "li":
                    if !closing {
                        lineStart()
                        out.append(NSAttributedString(string: "• ", attributes: AdminEventComposer.baseAttributes(bold: false)))
                    }
                case "b", "strong": bold = max(0, bold + (closing ? -1 : 1))
                case "img":
                    let a = t.substring(with: tm.range(at: 3)) as NSString
                    guard let sm = srcRE.firstMatch(in: a as String, range: NSRange(location: 0, length: a.length)) else { continue }
                    let r = sm.range(at: 2).location != NSNotFound ? sm.range(at: 2) : sm.range(at: 3)
                    let src = a.substring(with: r)
                    lineStart()
                    let attachment = AdmImageAttachment(url: src)
                    attachment.bounds = CGRect(x: 0, y: 0, width: width, height: width * 0.62)
                    attachment.image = attachment.image   // 자리
                    let piece = NSMutableAttributedString(attachment: attachment)
                    piece.addAttributes(AdminEventComposer.baseAttributes(bold: false), range: NSRange(location: 0, length: piece.length))
                    out.append(piece)
                    newline()
                default: break
                }
            } else {
                if token.trimmingCharacters(in: .whitespaces).isEmpty, token.contains("\n") { continue }
                let text = entities(token.replacingOccurrences(of: "\n", with: " "))
                out.append(NSAttributedString(string: text, attributes: attrs()))
            }
        }
        while out.string.hasSuffix("\n") { out.deleteCharacters(in: NSRange(location: out.length - 1, length: 1)) }
        return out
    }

    static func encode(_ text: NSAttributedString) -> String {
        let s = text.string as NSString
        guard s.length > 0, !(text.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !hasAttachment(text)) else { return "" }
        var html = ""
        var inList = false
        var start = 0
        var ranges: [NSRange] = []
        for i in 0..<s.length where s.character(at: i) == 10 {
            ranges.append(NSRange(location: start, length: i - start))
            start = i + 1
        }
        ranges.append(NSRange(location: start, length: s.length - start))
        for r in ranges {
            let line = s.substring(with: r)
            if line.hasPrefix("• ") {
                if !inList { html += "<ul>"; inList = true }
                html += "<li>" + inline(text, NSRange(location: r.location + 2, length: r.length - 2)) + "</li>"
                continue
            }
            if inList { html += "</ul>"; inList = false }
            html += line.isEmpty ? "<p><br></p>" : "<p>" + inline(text, r) + "</p>"
        }
        if inList { html += "</ul>" }
        return html
    }

    private static func hasAttachment(_ text: NSAttributedString) -> Bool {
        var found = false
        text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: text.length)) { v, _, stop in
            if v is AdmImageAttachment { found = true; stop.pointee = true }
        }
        return found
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
            let escaped = raw.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
            let bold = (attrs[.font] as? UIFont)?.fontDescriptor.symbolicTraits.contains(.traitBold) ?? false
            html += bold ? "<strong>\(escaped)</strong>" : escaped
        }
        return html
    }

    private static func entities(_ s: String) -> String {
        var out = s
        for (k, v) in ["&nbsp;": " ", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'"] { out = out.replacingOccurrences(of: k, with: v) }
        if let re = try? NSRegularExpression(pattern: "&#(\\d+);") {
            let ns = out as NSString
            for m in re.matches(in: out, range: NSRange(location: 0, length: ns.length)).reversed() {
                if let code = Int(ns.substring(with: m.range(at: 1))), let scalar = Unicode.Scalar(code) {
                    out = (out as NSString).replacingCharacters(in: m.range, with: String(Character(scalar)))
                }
            }
        }
        return out.replacingOccurrences(of: "&amp;", with: "&")
    }
}
