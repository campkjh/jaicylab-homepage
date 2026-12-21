import UIKit

// 팀 어드민 캘린더의 편집 화면들: 식단 글쓰기 · 타임라인 · 지난 완료.

// 일정 글쓰기·고치기 = AdminEventComposer.swift(사장 261209 글쓰기 화면)

// MARK: - 식단 글쓰기(사장 261209 "식단도 게시글 쓰는 것처럼" — 일정 글쓰기 화면과 같은 판)
// 위 = [취소 | 키보드 내림]  '식단 · 점심 ▼'(때 고르기)  [등록/완료]   ← iOS 26 막대 단추 = 네이티브 유리
// 본문 = 큰 메뉴 이름 · 줄 · 날짜/칼로리 줄 · 사진 카드 · 메모 · 아래 도구 줄(유리 묶음 + 저장)

final class AdminMealComposer: UIViewController, UITextViewDelegate, UITextFieldDelegate {
    static func present(meal: AdmMeal, from presenter: UIViewController, onChange: (() -> Void)?) {
        let composer = AdminMealComposer(meal: meal)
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

    private var meal: AdmMeal
    private var mealId: Int?
    private var photo: UIImage?
    private var uploading = false
    private var saving = false
    private var dirty = false
    private var didFocus = false

    private static let side: CGFloat = 20
    private static let paper = AdmTheme.dyn(0x0B1226, 0xFFFFFF)

    private let textView = UITextView(usingTextLayoutManager: false)
    private let header = UIView()
    private let titleField = UITextField()
    private let dateButton = UIButton(type: .system)
    private let kcalField = UITextField()
    private let kcalUnit = UILabel()
    private let note = UILabel()
    private let photoCard = UIView()
    private let photoView = UIImageView()
    private let photoRemove = UIButton(type: .system)
    private let photoSpinner = UIActivityIndicatorView(style: .medium)
    private let photoDim = UIView()
    private lazy var photoHeight = photoCard.heightAnchor.constraint(equalToConstant: 240)
    private lazy var kcalWidth = kcalField.widthAnchor.constraint(equalToConstant: 80)
    private let placeholder = UILabel()
    private let titleButton = UIButton(type: .system)
    private let bar = UIView()
    private let photoButton = UIButton(type: .system)
    private let moreButton = UIButton(type: .system)
    private let saveButton = UIButton(type: .system)
    private lazy var cancelItem = UIBarButtonItem(title: "취소", primaryAction: UIAction { [weak self] _ in self?.cancelTapped() })
    private lazy var keyboardItem = UIBarButtonItem(image: UIImage(systemName: "keyboard.chevron.compact.down"), primaryAction: UIAction { [weak self] _ in self?.view.endEditing(true) })
    private lazy var doneItem = UIBarButtonItem(title: mealId == nil ? "등록" : "완료", primaryAction: UIAction { [weak self] _ in self?.save(close: true) })

    init(meal: AdmMeal) {
        self.meal = meal
        self.mealId = meal.id == 0 ? nil : meal.id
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
        loadPhoto()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if mealId == nil, !didFocus {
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
        titleButton.menu = UIMenu(children: [UIDeferredMenuElement.uncached { [weak self] done in done(self?.slotMenu() ?? []) }])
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
        textView.typingAttributes = AdminEventComposer.baseAttributes(bold: false)
        textView.attributedText = NSAttributedString(string: meal.memo ?? "", attributes: AdminEventComposer.baseAttributes(bold: false))
        textView.tintColor = AdmThemes.solid
        textView.adjustsFontForContentSizeCategory = false
        view.addSubview(textView)

        placeholder.text = "맛·가게·같이 먹은 사람 등 메모를 적어 보세요"
        placeholder.font = .systemFont(ofSize: 17, weight: .regular)
        placeholder.textColor = AdmTheme.inkMuted
        placeholder.isUserInteractionEnabled = false
        placeholder.isHidden = textView.textStorage.length > 0
        textView.addSubview(placeholder)
    }

    private func setupHeader() {
        titleField.font = .systemFont(ofSize: 26, weight: .semibold)
        titleField.textColor = AdmTheme.ink
        titleField.tintColor = AdmThemes.solid
        titleField.text = meal.title
        titleField.attributedPlaceholder = NSAttributedString(string: "메뉴 이름", attributes: [.font: UIFont.systemFont(ofSize: 26, weight: .regular), .foregroundColor: AdmTheme.inkMuted])
        titleField.returnKeyType = .next
        titleField.delegate = self
        titleField.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.meal.title = self.titleField.text ?? ""
            self.dirty = true
            self.refreshDone()
        }, for: .editingChanged)

        let divider = UIView()
        divider.backgroundColor = AdmTheme.line

        var c = UIButton.Configuration.plain()
        c.image = UIImage(systemName: "calendar", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium))
        c.imagePadding = 6
        c.baseForegroundColor = AdmTheme.inkSoft
        c.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 4)
        dateButton.configuration = c
        dateButton.addAction(UIAction { [weak self] _ in self?.pickDate() }, for: .touchUpInside)

        // 칼로리 = 줄 안에서 바로 적는 숫자 칸(불꽃 · 숫자 · kcal)
        let flame = UIImageView(image: UIImage(systemName: "flame", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)))
        flame.tintColor = AdmTheme.inkSoft
        flame.setContentHuggingPriority(.required, for: .horizontal)
        kcalField.font = .systemFont(ofSize: 15, weight: .medium)
        kcalField.textColor = AdmTheme.inkSoft
        kcalField.tintColor = AdmThemes.solid
        kcalField.keyboardType = .numberPad
        kcalField.text = meal.kcal.map(String.init)
        kcalField.attributedPlaceholder = NSAttributedString(string: "칼로리 추가", attributes: [.font: UIFont.systemFont(ofSize: 15, weight: .medium), .foregroundColor: AdmTheme.inkMuted])
        kcalField.setContentHuggingPriority(.required, for: .horizontal)
        kcalField.setContentCompressionResistancePriority(.required, for: .horizontal)
        kcalField.accessibilityLabel = "칼로리"
        kcalField.addAction(UIAction { [weak self] _ in self?.kcalChanged() }, for: .editingChanged)
        kcalWidth.isActive = true
        sizeKcal()
        kcalUnit.text = "kcal"
        kcalUnit.font = .systemFont(ofSize: 15, weight: .medium)
        kcalUnit.textColor = AdmTheme.inkSoft
        kcalUnit.isHidden = meal.kcal == nil
        kcalUnit.setContentHuggingPriority(.required, for: .horizontal)
        let kcal = UIStackView(arrangedSubviews: [flame, kcalField, kcalUnit])
        kcal.axis = .horizontal
        kcal.spacing = 6
        kcal.setCustomSpacing(3, after: kcalField)
        kcal.alignment = .center
        kcal.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(focusKcal)))
        let meta = UIStackView(arrangedSubviews: [dateButton, kcal, UIView()])
        meta.axis = .horizontal
        meta.spacing = 16
        meta.alignment = .center

        note.font = .systemFont(ofSize: 12, weight: .medium)
        note.textColor = AdmTheme.inkMuted
        note.numberOfLines = 0

        setupPhotoCard()

        let stack = UIStackView(arrangedSubviews: [titleField, divider, meta, note, photoCard])
        stack.axis = .vertical
        stack.spacing = 0
        stack.setCustomSpacing(10, after: divider)
        stack.setCustomSpacing(2, after: meta)
        stack.setCustomSpacing(14, after: note)
        stack.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(stack)
        NSLayoutConstraint.activate([
            titleField.heightAnchor.constraint(equalToConstant: 68),
            divider.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale),
            meta.heightAnchor.constraint(greaterThanOrEqualToConstant: 38),
            stack.topAnchor.constraint(equalTo: header.topAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: Self.side),
            stack.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -Self.side),
            stack.bottomAnchor.constraint(equalTo: header.bottomAnchor),
        ])
        textView.addSubview(header)
    }

    /// 사진 한 장 = 본문 위 큰 카드(누르면 바꾸기·빼기, 오른쪽 위 ✕ 유리 단추)
    private func setupPhotoCard() {
        photoCard.layer.cornerRadius = 16
        photoCard.layer.cornerCurve = .continuous
        photoCard.clipsToBounds = true
        photoCard.backgroundColor = AdmTheme.fill
        photoCard.isHidden = true
        photoHeight.isActive = true
        photoCard.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(photoCardTapped)))
        photoCard.accessibilityLabel = "식단 사진"
        photoCard.isAccessibilityElement = true
        photoCard.accessibilityTraits = .button

        photoView.contentMode = .scaleAspectFill
        photoView.clipsToBounds = true
        photoDim.backgroundColor = UIColor.black.withAlphaComponent(0.28)
        photoDim.isHidden = true
        photoSpinner.color = .white
        photoSpinner.hidesWhenStopped = true

        var x: UIButton.Configuration
        if #available(iOS 26.0, *) { x = .glass() } else {
            x = .filled()
            x.baseBackgroundColor = UIColor.black.withAlphaComponent(0.45)
        }
        x.image = UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .bold))
        x.baseForegroundColor = .white
        x.cornerStyle = .capsule
        x.contentInsets = .zero
        photoRemove.configuration = x
        photoRemove.accessibilityLabel = "사진 빼기"
        photoRemove.addAction(UIAction { [weak self] _ in self?.removePhoto() }, for: .touchUpInside)

        for v in [photoView, photoDim, photoSpinner, photoRemove] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            photoCard.addSubview(v)
        }
        NSLayoutConstraint.activate([
            photoView.topAnchor.constraint(equalTo: photoCard.topAnchor),
            photoView.bottomAnchor.constraint(equalTo: photoCard.bottomAnchor),
            photoView.leadingAnchor.constraint(equalTo: photoCard.leadingAnchor),
            photoView.trailingAnchor.constraint(equalTo: photoCard.trailingAnchor),
            photoDim.topAnchor.constraint(equalTo: photoCard.topAnchor),
            photoDim.bottomAnchor.constraint(equalTo: photoCard.bottomAnchor),
            photoDim.leadingAnchor.constraint(equalTo: photoCard.leadingAnchor),
            photoDim.trailingAnchor.constraint(equalTo: photoCard.trailingAnchor),
            photoSpinner.centerXAnchor.constraint(equalTo: photoCard.centerXAnchor),
            photoSpinner.centerYAnchor.constraint(equalTo: photoCard.centerYAnchor),
            photoRemove.topAnchor.constraint(equalTo: photoCard.topAnchor, constant: 10),
            photoRemove.trailingAnchor.constraint(equalTo: photoCard.trailingAnchor, constant: -10),
            photoRemove.widthAnchor.constraint(equalToConstant: 32),
            photoRemove.heightAnchor.constraint(equalToConstant: 32),
        ])
    }

    /// 머리(메뉴·날짜·사진)는 메모 글상자 안에 얹어 같이 밀린다 — 높이만큼 글 위 여백
    private func layoutHeader() {
        let width = textView.bounds.width
        guard width > 0 else { return }
        let inner = width - Self.side * 2
        if let photo, photo.size.width > 0 {
            let ratio = min(max(photo.size.height / photo.size.width, 0.62), 1.2)
            photoHeight.constant = (inner * ratio).rounded()
        }
        let size = header.systemLayoutSizeFitting(CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
                                                  withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
        header.frame = CGRect(x: 0, y: 0, width: width, height: size.height)
        let top = size.height + 18
        if abs(textView.textContainerInset.top - top) > 0.5 { textView.textContainerInset.top = top }
        placeholder.frame = CGRect(x: Self.side, y: top, width: inner, height: 24)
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
        let tools = UIStackView(arrangedSubviews: [photoButton, moreButton])
        tools.axis = .horizontal
        tools.spacing = 2
        tools.translatesAutoresizingMaskIntoConstraints = false
        group.contentView.addSubview(tools)
        for (button, icon, label) in [(photoButton, "camera", "사진"), (moreButton, "ellipsis", "더 보기")] {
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

    // MARK: 머리 줄·상태

    private func refreshMeta() {
        var title = AttributedString("식단", attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 17, weight: .bold)]))
        title += AttributedString("  ·  ", attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 15, weight: .bold), .foregroundColor: AdmTheme.inkMuted]))
        title += AttributedString(AdmMealSlot.label(meal.slot), attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 17, weight: .bold), .foregroundColor: AdmMealSlot.tone(meal.slot).text]))
        titleButton.configuration?.attributedTitle = title
        titleButton.accessibilityLabel = "때 \(AdmMealSlot.label(meal.slot))"

        dateButton.configuration?.attributedTitle = AttributedString(AdmTheme.dayLabel(meal.date), attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 15, weight: .medium)]))

        if mealId == nil {
            note.text = "올리면 팀원들에게 '새 식단' 알림이 가요."
        } else if let by = meal.createdBy {
            note.text = "올린 사람 · \(by)"
        } else {
            note.text = nil
        }
        note.isHidden = note.text == nil
        view.setNeedsLayout()
        refreshDone()
    }

    private func refreshDone() {
        let hasTitle = !meal.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        doneItem.isEnabled = !saving && hasTitle
        saveButton.isEnabled = !saving
        let canMore = photo != nil || mealId != nil
        moreButton.isEnabled = canMore
        moreButton.alpha = canMore ? 1 : 0.35
    }

    private func refreshPhoto() {
        photoCard.isHidden = photo == nil
        photoView.image = photo
        photoDim.isHidden = !uploading
        if uploading { photoSpinner.startAnimating() } else { photoSpinner.stopAnimating() }
        photoRemove.isHidden = uploading
        photoButton.configuration?.image = UIImage(systemName: photo == nil ? "camera" : "photo.on.rectangle", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .regular))
        photoButton.accessibilityLabel = photo == nil ? "사진 넣기" : "사진 바꾸기"
        view.setNeedsLayout()
        refreshDone()
    }

    private func loadPhoto() {
        guard let url = AdmAPI.imageURL(meal.imageURL) else { return }
        photoCard.isHidden = false
        photoSpinner.color = AdmTheme.inkMuted
        photoSpinner.startAnimating()
        Task { @MainActor in
            photo = await AdmImageCache.load(url)
            photoSpinner.color = .white
            refreshPhoto()
        }
    }

    // MARK: 키보드

    @objc private func keyboardWillShow() {
        navigationItem.setLeftBarButton(keyboardItem, animated: true)
    }

    @objc private func keyboardWillHide() {
        navigationItem.setLeftBarButton(cancelItem, animated: true)
    }

    // MARK: 날짜·때·칼로리

    private func pickDate() {
        view.endEditing(true)
        let current = AdmTheme.dayFormatter.date(from: meal.date) ?? Date()
        let sheet = AdmPickerSheet(mode: .date, date: current, allowClear: false) { [weak self] picked in
            guard let self, let picked else { return }
            self.meal.date = AdmTheme.dayFormatter.string(from: picked)
            self.dirty = true
            self.refreshMeta()
        }
        present(sheet, animated: true)
    }

    private func slotMenu() -> [UIMenuElement] {
        AdmMealSlot.order.map { slot in
            UIAction(title: AdmMealSlot.label(slot), image: Self.dot(AdmMealSlot.tone(slot).text), state: slot == meal.slot ? .on : .off) { [weak self] _ in
                self?.meal.slot = slot
                self?.dirty = true
                self?.refreshMeta()
            }
        }
    }

    private static func dot(_ color: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12)).image { _ in
            color.setFill()
            UIBezierPath(ovalIn: CGRect(x: 1, y: 1, width: 10, height: 10)).fill()
        }.withRenderingMode(.alwaysOriginal)
    }

    @objc private func focusKcal() { kcalField.becomeFirstResponder() }

    private func kcalChanged() {
        let digits = String((kcalField.text ?? "").filter(\.isNumber).prefix(5))
        if kcalField.text != digits { kcalField.text = digits }
        meal.kcal = Int(digits)
        kcalUnit.isHidden = digits.isEmpty
        sizeKcal()
        dirty = true
    }

    /// 칸 너비 = 적은 숫자(없으면 안내문) 너비 — 숫자와 kcal 이 붙어 보이게
    private func sizeKcal() {
        let text = (kcalField.text ?? "").isEmpty ? "칼로리 추가" : (kcalField.text ?? "")
        let font = kcalField.font ?? .systemFont(ofSize: 15, weight: .medium)
        kcalWidth.constant = ceil((text as NSString).size(withAttributes: [.font: font]).width) + 4
    }

    private func moreMenu() -> [UIMenuElement] {
        var items: [UIMenuElement] = []
        if photo != nil, !uploading {
            items.append(UIAction(title: "사진 빼기", image: UIImage(systemName: "photo.badge.minus")) { [weak self] _ in self?.removePhoto() })
        }
        if let mealId {
            items.append(UIAction(title: "식단 삭제", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in self?.deleteMeal(mealId) })
        }
        return items
    }

    private func deleteMeal(_ id: Int) {
        view.endEditing(true)
        admConfirmDelete("식단을 지울까요?", message: meal.title) { [weak self] in
            self?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "meals/\(id)") }, then: {
                self?.onChange?()
                self?.dismiss(animated: true)
            })
        }
    }

    // MARK: 사진(한 장)

    @objc private func photoCardTapped() {
        guard photo != nil, !uploading else { return }
        view.endEditing(true)
        OLPopup.menu("사진", message: nil, items: [
            OLPopup.MenuItem("사진 바꾸기", symbol: "photo") { [weak self] in self?.pickPhoto() },
            OLPopup.MenuItem("사진 빼기", symbol: "trash", destructive: true) { [weak self] in self?.removePhoto() },
        ], cancel: "취소", from: self)
    }

    private func pickPhoto() {
        guard !uploading else { return }
        view.endEditing(true)
        AdmPhotoPicker.pick(from: self) { [weak self] image in self?.upload(image) }
    }

    private func removePhoto() {
        guard !uploading else { return }
        meal.imageURL = nil
        photo = nil
        dirty = true
        refreshPhoto()
    }

    private func upload(_ image: UIImage) {
        let previous = (photo, meal.imageURL)
        uploading = true
        photo = image
        refreshPhoto()
        Task { @MainActor in
            do {
                meal.imageURL = try await AdmAPI.upload(image, folder: "event")
                dirty = true
            } catch {
                (photo, meal.imageURL) = previous
                admHandle(error)
            }
            uploading = false
            refreshPhoto()
        }
    }

    // MARK: 저장

    private func cancelTapped() {
        if dirty {
            admConfirmDelete(mealId == nil ? "작성 중인 식단을 버릴까요?" : "고친 내용을 버릴까요?", confirm: "버리기") { [weak self] in
                self?.dismiss(animated: true)
            }
        } else {
            dismiss(animated: true)
        }
    }

    private func save(close: Bool) {
        guard !saving else { return }
        let title = meal.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            OLToast.show("메뉴 이름을 적어 주세요.", kind: .warning)
            titleField.becomeFirstResponder()
            return
        }
        guard !uploading else {
            OLToast.show("사진을 올리는 중이에요. 잠시만요.", kind: .info)
            return
        }
        if close { view.endEditing(true) }
        let memo = textView.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let body: [String: Any] = [
            "meal_date": meal.date, "slot": meal.slot, "title": title,
            "memo": memo, "image_url": meal.imageURL ?? "", "kcal": meal.kcal ?? 0,
        ]
        let wasNew = mealId == nil
        saving = true
        refreshDone()
        Task { @MainActor in
            defer {
                saving = false
                refreshDone()
            }
            do {
                if let mealId {
                    try await AdmAPI.call("PATCH", "meals/\(mealId)", body: body)
                } else {
                    let result = try await AdmAPI.call("POST", "meals", body: body)
                    guard let created = result["id"].int else { throw APIError.http(500, nil) }
                    mealId = created
                    meal.createdBy = AdmScheduleMeta.me ?? meal.createdBy
                }
                dirty = false
                onChange?()
                if close {
                    OLToast.show(wasNew ? "식단을 올렸어요" : "저장했어요", kind: .success)
                    dismiss(animated: true)
                } else {
                    if wasNew { doneItem.title = "완료" }
                    OLToast.show(wasNew ? "식단을 올렸어요" : "저장했어요", kind: .success)
                    refreshMeta()
                }
            } catch {
                admHandle(error)
            }
        }
    }

    // MARK: 글 칸

    func textViewDidChange(_ textView: UITextView) {
        placeholder.isHidden = textView.textStorage.length > 0
        dirty = true
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField === titleField { textView.becomeFirstResponder() } else { textField.resignFirstResponder() }
        return true
    }
}

// MARK: - 지난 완료 타임라인

final class AdminTimelineArchiveViewController: AdmTableController {
    private var items: [AdmTimeline] = []

    init() {
        super.init(title: "지난 완료")
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(AdmRowCell.self, forCellReuseIdentifier: AdmRowCell.id)
    }

    override func reload() async throws {
        items = try await AdmAPI.call("GET", "timelines?archived=1")["timelines"].array.map(AdmTimeline.init)
        showEmpty(items.isEmpty ? "지난 완료 항목이 없어요." : nil)
        tableView.reloadData()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { items.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let t = items[indexPath.row]
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
        cell.configure(title: t.title, sub: t.assignee, meta: t.doneAt.map { "\(AdmTheme.dayLabel($0)) 완료" },
                       chips: t.statusLabel.map { [($0, AdmTheme.tone(t.statusColor))] } ?? [], dot: AdmTheme.tone(t.color).dot)
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let t = items[indexPath.row]
        OLPopup.menu(t.title, message: nil, items: [
            OLPopup.MenuItem("완료 취소", symbol: "arrow.uturn.backward") { [weak self] in
                self?.admRun("되돌렸어요", { try await AdmAPI.call("POST", "timelines/\(t.id)/toggle") }, then: { self?.refresh(silent: true) })
            },
            OLPopup.MenuItem("삭제", symbol: "trash", destructive: true) { [weak self] in
                self?.admConfirmDelete("타임라인을 지울까요?", message: t.title) {
                    self?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "timelines/\(t.id)") }, then: { self?.refresh(silent: true) })
                }
            },
        ], cancel: "닫기", from: self)
    }
}

// MARK: - 타임라인(웹 스케줄 옆 타임라인 패널)

final class AdminTimelinesViewController: AdmTableController {
    private var timelines: [AdmTimeline] = []

    init() {
        super.init(title: "타임라인")
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(AdmRowCell.self, forCellReuseIdentifier: AdmRowCell.id)
        navigationItem.rightBarButtonItem = AdmTheme.iconButton("AdmPlus", label: "타임라인 추가", target: self, action: #selector(addTapped))
    }

    override func reload() async throws {
        timelines = try await AdmScheduleMeta.load()
        tableView.reloadData()
    }

    @objc private func addTapped() { newTimeline() }

    private func done() { refresh(silent: true) }

    private func newTimeline() {
        OLPopup.prompt("타임라인 추가", message: "할 일을 적으면 내 담당으로 들어가요.", fields: [OLPopup.Field("할 일")], confirm: "추가", cancel: "취소", from: self, onCancel: nil) { [weak self] values in
            let title = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !title.isEmpty else { return }
            var body: [String: Any] = ["title": title]
            if let me = AdmScheduleMeta.me, AdmScheduleMeta.admins.contains(me) { body["assignee"] = me }
            self?.admRun("추가했어요", { try await AdmAPI.call("POST", "timelines", body: body) }, then: { self?.done() })
        }
    }

    private func patch(_ t: AdmTimeline, _ body: [String: Any]) {
        admRun(nil, { try await AdmAPI.call("PATCH", "timelines/\(t.id)", body: body) }, then: { [weak self] in self?.done() })
    }

    private func toggle(_ t: AdmTimeline) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        admRun(nil, { try await AdmAPI.call("POST", "timelines/\(t.id)/toggle") }, then: { [weak self] in self?.done() })
    }

    private func menu(_ t: AdmTimeline) {
        OLPopup.menu(t.title, message: [t.assignee, t.statusLabel].compactMap { $0 }.joined(separator: " · "), items: [
            OLPopup.MenuItem(t.statusIsDone ? "완료 취소" : "완료로 표시", symbol: "checkmark.circle") { [weak self] in self?.toggle(t) },
            OLPopup.MenuItem("상태 바꾸기", symbol: "tag") { [weak self] in self?.chooseStatus(t) },
            OLPopup.MenuItem("담당자 바꾸기", symbol: "person") { [weak self] in self?.chooseAssignee(t) },
            OLPopup.MenuItem("이름 바꾸기", symbol: "pencil") { [weak self] in self?.rename(t) },
            OLPopup.MenuItem("삭제", symbol: "trash", destructive: true) { [weak self] in
                self?.admConfirmDelete("타임라인을 지울까요?", message: t.title) {
                    self?.admRun("지웠어요", { try await AdmAPI.call("DELETE", "timelines/\(t.id)") }, then: { self?.done() })
                }
            },
        ], cancel: "닫기", from: self)
    }

    private func chooseStatus(_ t: AdmTimeline) {
        var items = AdmScheduleMeta.statuses.map { s in
            OLPopup.MenuItem(s.label + (s.key == t.status ? " ✓" : "")) { [weak self] in self?.patch(t, ["status": s.key]) }
        }
        items.append(OLPopup.MenuItem("상태 없음") { [weak self] in self?.patch(t, ["status": NSNull()]) })
        OLPopup.menu("상태", message: t.title, items: items, cancel: "취소", from: self)
    }

    private func chooseAssignee(_ t: AdmTimeline) {
        var items = AdmScheduleMeta.admins.map { name in
            OLPopup.MenuItem(name + (name == t.assignee ? " ✓" : "")) { [weak self] in self?.patch(t, ["assignee": name]) }
        }
        items.append(OLPopup.MenuItem("담당자 없음") { [weak self] in self?.patch(t, ["assignee": NSNull()]) })
        OLPopup.menu("담당자", message: t.title, items: items, cancel: "취소", from: self)
    }

    private func rename(_ t: AdmTimeline) {
        OLPopup.prompt("이름 바꾸기", message: nil, fields: [OLPopup.Field("할 일", text: t.title)], confirm: "저장", cancel: "취소", from: self, onCancel: nil) { [weak self] values in
            let title = values.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !title.isEmpty, title != t.title else { return }
            self?.patch(t, ["title": title])
        }
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 2 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { section == 0 ? timelines.count + 1 : 1 }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        section == 0 ? "누르면 상태·담당자를 바꿔요 · 왼쪽으로 밀면 완료" : nil
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 1 {
            return listCell(indexPath, text: "지난 완료 보기", icon: "AdmArchive", color: AdmTheme.inkSoft, subtitle: false)
        }
        guard indexPath.row < timelines.count else { return actionCell(indexPath, "타임라인 추가") }
        let t = timelines[indexPath.row]
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: AdmRowCell.id, for: indexPath)) as! AdmRowCell
        cell.configure(title: t.title, sub: t.assignee ?? "담당자 없음", chips: t.statusLabel.map { [($0, AdmTheme.tone(t.statusColor))] } ?? [],
                       dot: AdmTheme.tone(t.color).dot, strike: t.statusIsDone)
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 1 {
            navigationController?.pushViewController(AdminTimelineArchiveViewController(), animated: true)
        } else if indexPath.row < timelines.count {
            menu(timelines[indexPath.row])
        } else {
            newTimeline()
        }
    }

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard indexPath.section == 0, indexPath.row < timelines.count else { return nil }
        let t = timelines[indexPath.row]
        let action = UIContextualAction(style: .normal, title: t.statusIsDone ? "취소" : "완료") { [weak self] _, _, finish in
            finish(true)
            self?.toggle(t)
        }
        action.backgroundColor = AdmTheme.tone("green").dot
        return UISwipeActionsConfiguration(actions: [action])
    }
}
