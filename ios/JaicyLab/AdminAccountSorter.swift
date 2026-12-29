import PhotosUI
import UIKit
import UniformTypeIdentifiers

// 계정 목록 + 아래에 떠 있는 AI 칸 — 대충 적은 글·캡처를 넣으면 폴더와 종류를 나눠 바로 넣는다(POST accounts/sort · 되돌리기 = accounts/unsort).

/// 계정 목록 화면 = 표(AdminAccountTable) 위에 유리 AI 칸을 띄운 것. 머리(제목·단추)는 표가 정한다.
final class AdminAccountListViewController: UIViewController, Reselectable {
    private let table: AdminAccountTable
    private let sorter: AdmSortBar

    init(folderId: Int?) {
        table = AdminAccountTable(folderId: folderId)
        sorter = AdmSortBar(folderId: folderId)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var navigationItem: UINavigationItem { table.navigationItem }

    func reselect() { table.reselect() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AdmTheme.canvas
        addChild(table)
        view.admPin(table.view)
        table.didMove(toParent: self)
        setContentScrollView(table.tableView)

        sorter.host = self
        sorter.onSorted = { [weak self] ids in
            self?.table.fresh = Set(ids)
            AdmWork.changed()
        }
        sorter.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(sorter)
        if #available(iOS 26.0, *) {   // 칸 뒤로 지나가는 줄은 시스템이 부드럽게 흐린다
            let edge = UIScrollEdgeElementContainerInteraction()
            edge.scrollView = table.tableView
            edge.edge = .bottom
            table.tableView.bottomEdgeEffect.style = .soft
            sorter.addInteraction(edge)
        }
        NSLayoutConstraint.activate([
            sorter.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            sorter.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            sorter.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -8),
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let room = sorter.bounds.height + 16   // 마지막 줄이 칸 뒤에 숨지 않게
        if abs(table.additionalSafeAreaInsets.bottom - room) > 0.5 { table.additionalSafeAreaInsets.bottom = room }
    }
}

/// 사진도 붙여 넣을 수 있는 글 칸
private final class AdmPasteTextView: UITextView {
    var onImages: (([UIImage]) -> Void)?

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(paste(_:)), UIPasteboard.general.hasImages { return true }
        return super.canPerformAction(action, withSender: sender)
    }

    override func paste(_ sender: Any?) {
        if UIPasteboard.general.hasImages, let images = UIPasteboard.general.images, !images.isEmpty { onImages?(images) } else { super.paste(sender) }
    }
}

final class AdmSortBar: UIView, UITextViewDelegate, PHPickerViewControllerDelegate, UIDropInteractionDelegate {
    weak var host: UIViewController?
    /// 넣은 계정 번호들(되돌리면 빈 목록)
    var onSorted: (([Int]) -> Void)?

    private static let limit = 6
    private let folderId: Int?
    private var shots: [UIImage] = []
    private var busy = false
    private var undo: (ids: [Int], made: [Int])?
    private var hideUndo: DispatchWorkItem?

    private let text = AdmPasteTextView()
    private let placeholder = UILabel()
    private let photo = UIButton(type: .system)
    private let send = UIButton(type: .system)
    private let shotRow = UIStackView()
    private let shotScroll = UIScrollView()
    private let undoButton = UIButton(configuration: AdmGlass.config("되돌리기", icon: AdmGlass.symbol("arrow.uturn.backward", 13, .semibold)))
    private lazy var textHeight = text.heightAnchor.constraint(equalToConstant: AdmMetric.inputH)

    init(folderId: Int?) {
        self.folderId = folderId
        super.init(frame: .zero)

        text.font = AdmType.body
        text.textColor = AdmTheme.ink
        text.tintColor = AdmThemes.solid
        text.backgroundColor = .clear
        text.isScrollEnabled = false
        text.autocorrectionType = .no
        text.autocapitalizationType = .none
        text.smartQuotesType = .no
        text.smartDashesType = .no
        text.textContainerInset = UIEdgeInsets(top: 12, left: 2, bottom: 12, right: 4)
        text.textContainer.lineFragmentPadding = 0
        text.accessibilityLabel = "AI로 계정 넣기"
        text.delegate = self
        text.onImages = { [weak self] in self?.attach($0) }
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        placeholder.text = "아이디·비밀번호를 대충 붙여 넣으세요"
        placeholder.font = AdmType.sub
        placeholder.textColor = AdmTheme.inkMuted
        placeholder.adjustsFontSizeToFitWidth = true
        placeholder.minimumScaleFactor = 0.8
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        text.addSubview(placeholder)

        shotRow.spacing = 8
        shotScroll.showsHorizontalScrollIndicator = false
        shotScroll.isHidden = true
        shotScroll.addSubview(shotRow)
        shotRow.translatesAutoresizingMaskIntoConstraints = false

        let line = UIStackView(arrangedSubviews: [photo, text, send])   // [+] 글 [↑] 이 한 칸 안에
        line.alignment = .bottom
        line.isLayoutMarginsRelativeArrangement = true
        line.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 6)
        let inside = UIStackView(arrangedSubviews: [shotScroll, line])
        inside.axis = .vertical
        let field = AdmGlass.panel(radius: AdmMetric.inputR)
        field.contentView.admPin(inside)

        photo.setImage(AdmGlass.symbol("plus", 18), for: .normal)
        photo.tintColor = AdmTheme.ink
        photo.accessibilityLabel = "사진 넣기"
        photo.addAction(UIAction { [weak self] _ in self?.pick() }, for: .touchUpInside)
        send.accessibilityLabel = "넣기"
        send.addAction(UIAction { [weak self] _ in self?.sort() }, for: .touchUpInside)
        undoButton.isHidden = true
        undoButton.addAction(UIAction { [weak self] _ in self?.revert() }, for: .touchUpInside)

        let all = UIStackView(arrangedSubviews: [undoButton, field])
        all.axis = .vertical
        all.alignment = .center
        all.spacing = 10
        let group = AdmGlass.group(spacing: 8)
        admPin(group)
        group.contentView.admPin(all)
        addInteraction(UIDropInteraction(delegate: self))

        NSLayoutConstraint.activate([
            field.widthAnchor.constraint(equalTo: all.widthAnchor),
            undoButton.heightAnchor.constraint(equalToConstant: 38),
            photo.widthAnchor.constraint(equalToConstant: 44),
            photo.heightAnchor.constraint(equalToConstant: AdmMetric.inputH),
            send.widthAnchor.constraint(equalToConstant: 32),
            send.heightAnchor.constraint(equalToConstant: AdmMetric.inputH),
            textHeight,
            placeholder.leadingAnchor.constraint(equalTo: text.leadingAnchor, constant: 2),
            placeholder.widthAnchor.constraint(lessThanOrEqualTo: text.widthAnchor, constant: -8),
            placeholder.centerYAnchor.constraint(equalTo: text.topAnchor, constant: AdmMetric.inputH / 2),
            shotScroll.heightAnchor.constraint(equalToConstant: 84),
            shotRow.topAnchor.constraint(equalTo: shotScroll.contentLayoutGuide.topAnchor, constant: 12),
            shotRow.leadingAnchor.constraint(equalTo: shotScroll.contentLayoutGuide.leadingAnchor, constant: 14),
            shotRow.trailingAnchor.constraint(equalTo: shotScroll.contentLayoutGuide.trailingAnchor, constant: -14),
            shotRow.heightAnchor.constraint(equalToConstant: 72),
        ])
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private var typed: String { text.text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func refresh() {
        placeholder.isHidden = !text.text.isEmpty
        let ready = !busy && (!typed.isEmpty || !shots.isEmpty)
        var c = UIButton.Configuration.filled()   // 유리 칸 안이라 유리를 겹치지 않는다(메시지 앱과 같은 모양)
        c.cornerStyle = .fixed
        c.background.cornerRadius = 8   // 바깥 14 − 여백 6
        c.baseBackgroundColor = AdmTheme.fill
        c.baseForegroundColor = ready ? AdmTheme.ink : AdmTheme.inkMuted
        c.background.backgroundInsets = NSDirectionalEdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0)
        c.contentInsets = .zero
        c.showsActivityIndicator = busy
        c.image = busy ? nil : AdmGlass.symbol("arrow.up", 16, .bold)
        send.configuration = c
        send.isUserInteractionEnabled = ready
        photo.isEnabled = !busy && shots.count < Self.limit
        text.isEditable = !busy
        fit()
    }

    /// 다섯 줄까지 커지고 그 뒤로는 칸 안에서 민다
    private func fit() {
        guard text.bounds.width > 0 else { return }
        let want = text.sizeThatFits(CGSize(width: text.bounds.width, height: .greatestFiniteMagnitude)).height
        let height = min(max(AdmMetric.inputH, ceil(want)), 130)
        text.isScrollEnabled = want > 130
        if abs(textHeight.constant - height) > 0.5 { textHeight.constant = height }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        fit()
    }

    func textViewDidChange(_ textView: UITextView) { refresh() }

    // MARK: 사진

    private func pick() {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = Self.limit - shots.count
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        host?.present(picker, animated: true)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        load(results.map(\.itemProvider))
    }

    private func load(_ providers: [NSItemProvider]) {
        for p in providers where p.canLoadObject(ofClass: UIImage.self) {
            p.loadObject(ofClass: UIImage.self) { object, _ in
                guard let image = object as? UIImage else { return }
                DispatchQueue.main.async { [weak self] in self?.attach([image]) }
            }
        }
    }

    private func attach(_ images: [UIImage]) {
        shots += images.prefix(Self.limit - shots.count).map { $0.admResized(maxSide: 1600) }
        drawShots()
    }

    private func drawShots() {
        shotRow.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (i, image) in shots.enumerated() {
            let v = UIImageView(image: image)
            v.contentMode = .scaleAspectFill
            v.clipsToBounds = true
            v.layer.cornerRadius = 12
            v.layer.cornerCurve = .continuous
            v.isUserInteractionEnabled = true
            let x = UIButton(configuration: AdmGlass.config(icon: AdmGlass.symbol("xmark", 9, .bold), side: 0))
            x.accessibilityLabel = "사진 빼기"
            x.addAction(UIAction { [weak self] _ in
                self?.shots.remove(at: i)
                self?.drawShots()
            }, for: .touchUpInside)
            x.translatesAutoresizingMaskIntoConstraints = false
            v.addSubview(x)
            NSLayoutConstraint.activate([
                v.widthAnchor.constraint(equalToConstant: 72),
                x.topAnchor.constraint(equalTo: v.topAnchor, constant: 4),
                x.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -4),
                x.widthAnchor.constraint(equalToConstant: 24),
                x.heightAnchor.constraint(equalToConstant: 24),
            ])
            shotRow.addArrangedSubview(v)
        }
        shotScroll.isHidden = shots.isEmpty
        refresh()
    }

    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool { !busy && session.canLoadObjects(ofClass: UIImage.self) }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal { UIDropProposal(operation: .copy) }
    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) { load(session.items.map(\.itemProvider)) }

    // MARK: 넣기 · 되돌리기

    private func sort() {
        guard !busy, !typed.isEmpty || !shots.isEmpty else { return }
        busy = true
        refresh()
        var body: [String: Any] = ["text": text.text ?? "", "images": shots.compactMap { s in
            s.jpegData(compressionQuality: 0.86).map { ["media_type": "image/jpeg", "data": $0.base64EncodedString()] }
        }]
        if let folderId { body["client_id"] = folderId }
        Task { @MainActor in
            do {
                let r = try await AdmAPI.call("POST", "accounts/sort", body: body, timeout: 90)
                let added = r["added"].array
                let ids = added.compactMap { $0["id"].int }
                var folders: [String] = []
                for name in added.compactMap({ $0["folder"].text }) where !folders.contains(name) { folders.append(name) }
                text.text = ""
                shots = []
                busy = false
                drawShots()
                text.resignFirstResponder()
                undo = (ids, r["made"].array.compactMap(\.int))
                showUndo(true)
                OLToast.show("\(folders.joined(separator: " · "))에 \(ids.count)개 넣었어요", kind: .success)
                onSorted?(ids)
            } catch {
                busy = false
                refresh()
                host?.admHandle(error)
            }
        }
    }

    private func showUndo(_ on: Bool) {
        hideUndo?.cancel()
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0) {
            self.undoButton.isHidden = !on
            self.undoButton.alpha = on ? 1 : 0
            self.host?.view.layoutIfNeeded()
        }
        guard on else { return }
        let work = DispatchWorkItem { [weak self] in self?.showUndo(false) }
        hideUndo = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 9, execute: work)
    }

    private func revert() {
        guard let undo else { return }
        self.undo = nil
        showUndo(false)
        host?.admRun("되돌렸어요", { try await AdmAPI.call("POST", "accounts/unsort", body: ["ids": undo.ids, "made": undo.made]) }, then: { [weak self] in self?.onSorted?([]) })
    }
}
