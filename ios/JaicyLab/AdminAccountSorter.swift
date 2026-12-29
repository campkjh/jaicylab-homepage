import PhotosUI
import UIKit
import UniformTypeIdentifiers

// 아래에 떠 있는 AI 칸 — 계정 목록(대충 적은 글·캡처 → 폴더와 종류를 나눠 넣기)과 카톡 정리가 같이 쓴다.

/// 표 위에 유리 AI 칸을 띄운 화면. 머리(제목·단추)는 표가 정한다.
class AdmAskController: UIViewController, Reselectable {
    let table: AdmTableController
    let bar: AdmAskBar

    init(table: AdmTableController, label: String, hint: String) {
        self.table = table
        bar = AdmAskBar(label: label, hint: hint)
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

        bar.host = self
        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)
        if #available(iOS 26.0, *) {   // 칸 뒤로 지나가는 줄은 시스템이 부드럽게 흐린다
            let edge = UIScrollEdgeElementContainerInteraction()
            edge.scrollView = table.tableView
            edge.edge = .bottom
            table.tableView.bottomEdgeEffect.style = .soft
            bar.addInteraction(edge)
        }
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            bar.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            bar.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -8),
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let room = bar.bounds.height + 16   // 마지막 줄이 칸 뒤에 숨지 않게
        if abs(table.additionalSafeAreaInsets.bottom - room) > 0.5 { table.additionalSafeAreaInsets.bottom = room }
    }
}

/// 계정 목록 화면(POST accounts/sort · 되돌리기 = accounts/unsort)
final class AdminAccountListViewController: AdmAskController {
    init(folderId: Int?) {
        let list = AdminAccountTable(folderId: folderId)
        super.init(table: list, label: "AI로 계정 넣기", hint: "계정·연락처를 대충 붙여 넣으세요")
        bar.onSend = { [weak self, weak list] body in
            var body = body
            if let folderId { body["client_id"] = folderId }
            let r = try await AdmAPI.call("POST", "accounts/sort", body: body, timeout: 90)
            func ids(_ key: String) -> [Int] { r[key].array.compactMap { $0["id"].int } }
            let added = ids("added"), filled = ids("filled"), contacts = ids("contacts"), made = r["made"].array.compactMap(\.int)
            let some = !(added + filled + contacts).isEmpty
            OLToast.show(r["say"].str, kind: some ? .success : .info)
            guard some else { return }
            list?.fresh = Set(added + filled)
            list?.met = Set(contacts)
            AdmWork.changed()
            self?.bar.offerUndo {
                try await AdmAPI.call("POST", "accounts/unsort", body: ["ids": added, "contacts": contacts, "filled": filled, "made": made])
                list?.fresh = []
                list?.met = []
                AdmWork.changed()
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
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

final class AdmAskBar: UIView, UITextViewDelegate, PHPickerViewControllerDelegate, UIDocumentPickerDelegate, UIDropInteractionDelegate {
    weak var host: UIViewController?
    /// 보내기 — {text, images} 에 파일이면 {file, note, cut}. 던지면 적은 것을 그대로 둔다
    var onSend: (([String: Any]) async throws -> Void)?

    private static let limit = 6
    private var shots: [UIImage] = []
    private var paper: AdmPaper?
    private var busy = false
    private var undo: (() async throws -> Void)?
    private var hideUndo: DispatchWorkItem?

    private let text = AdmPasteTextView()
    private let placeholder = UILabel()
    private let plus = UIButton(type: .system)
    private let send = UIButton(type: .system)
    private let paperRow = UIStackView()
    private let paperName = UILabel()
    private let shotRow = UIStackView()
    private let shotScroll = UIScrollView()
    private let undoButton = UIButton(configuration: AdmGlass.config("되돌리기", icon: AdmGlass.symbol("arrow.uturn.backward", 13, .semibold)))
    private lazy var textHeight = text.heightAnchor.constraint(equalToConstant: AdmMetric.inputH)

    init(label: String, hint: String) {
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
        text.accessibilityLabel = label
        text.delegate = self
        text.onImages = { [weak self] in self?.attach($0) }
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        placeholder.text = hint
        placeholder.font = AdmType.sub
        placeholder.textColor = AdmTheme.inkMuted
        placeholder.adjustsFontSizeToFitWidth = true
        placeholder.minimumScaleFactor = 0.8
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        text.addSubview(placeholder)

        // 넣은 파일 한 줄
        let page = UIImageView(image: AdmGlass.symbol("doc.text", 14))
        page.tintColor = AdmTheme.inkSoft
        page.setContentHuggingPriority(.required, for: .horizontal)
        paperName.font = AdmType.chip
        paperName.textColor = AdmTheme.ink
        paperName.lineBreakMode = .byTruncatingMiddle
        paperName.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let out = UIButton(type: .system)
        out.setImage(AdmGlass.symbol("xmark", 11, .semibold), for: .normal)
        out.tintColor = AdmTheme.inkSoft
        out.accessibilityLabel = "파일 빼기"
        out.addAction(UIAction { [weak self] _ in self?.setPaper(nil) }, for: .touchUpInside)
        let chip = UIStackView(arrangedSubviews: [page, paperName, out])
        chip.spacing = 7
        chip.alignment = .center
        chip.backgroundColor = AdmTheme.fill
        chip.layer.cornerRadius = 8
        chip.layer.cornerCurve = .continuous
        chip.isLayoutMarginsRelativeArrangement = true
        chip.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 0)
        paperRow.addArrangedSubview(chip)
        paperRow.addArrangedSubview(UIView())
        paperRow.isLayoutMarginsRelativeArrangement = true
        paperRow.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 6, leading: 6, bottom: 0, trailing: 6)
        paperRow.isHidden = true

        shotRow.spacing = 8
        shotScroll.showsHorizontalScrollIndicator = false
        shotScroll.isHidden = true
        shotScroll.addSubview(shotRow)
        shotRow.translatesAutoresizingMaskIntoConstraints = false

        let line = UIStackView(arrangedSubviews: [plus, text, send])   // [+] 글 [↑] 이 한 칸 안에
        line.alignment = .bottom
        line.isLayoutMarginsRelativeArrangement = true
        line.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 6)
        let inside = UIStackView(arrangedSubviews: [paperRow, shotScroll, line])
        inside.axis = .vertical
        let field = AdmGlass.panel(radius: AdmMetric.inputR)
        field.contentView.admPin(inside)

        plus.setImage(AdmGlass.symbol("plus", 18), for: .normal)
        plus.tintColor = AdmTheme.ink
        plus.accessibilityLabel = "사진·파일 넣기"
        plus.showsMenuAsPrimaryAction = true
        plus.menu = UIMenu(children: [
            UIAction(title: "사진", image: UIImage(systemName: "photo")) { [weak self] _ in self?.pick() },
            UIAction(title: "파일", image: UIImage(systemName: "doc")) { [weak self] _ in self?.pickFile() },
        ])
        send.accessibilityLabel = "보내기"
        send.addAction(UIAction { [weak self] _ in self?.go() }, for: .touchUpInside)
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
            chip.heightAnchor.constraint(equalToConstant: 32),
            out.widthAnchor.constraint(equalToConstant: 32),
            out.heightAnchor.constraint(equalToConstant: 32),
            plus.widthAnchor.constraint(equalToConstant: 44),
            plus.heightAnchor.constraint(equalToConstant: AdmMetric.inputH),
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
        let ready = !busy && (!typed.isEmpty || !shots.isEmpty || paper != nil)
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
        plus.isEnabled = !busy
        paperRow.isUserInteractionEnabled = !busy
        shotScroll.isUserInteractionEnabled = !busy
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

    // MARK: 사진 · 파일

    private func pick() {
        guard shots.count < Self.limit else { return OLToast.show("사진은 \(Self.limit)장까지예요", kind: .info) }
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

    private func pickFile() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.plainText, .commaSeparatedText, .image], asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = true
        host?.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { take(urls) }

    private func take(_ urls: [URL]) {
        let pictures = urls.compactMap { UIImage(contentsOfFile: $0.path) }
        let page = urls.compactMap { AdmPaper($0) }.first
        guard page != nil || !pictures.isEmpty else { return OLToast.show("카톡에서 내보낸 .txt · .csv 파일이나 캡처를 넣어 주세요", kind: .warning) }
        if let page { setPaper(page) }
        attach(pictures)
    }

    func setPaper(_ page: AdmPaper?) {
        paper = page
        paperName.text = page?.name
        paperRow.isHidden = page == nil
        refresh()
    }

    private func load(_ providers: [NSItemProvider]) {
        for p in providers {
            if p.canLoadObject(ofClass: UIImage.self) {
                p.loadObject(ofClass: UIImage.self) { object, _ in
                    guard let image = object as? UIImage else { return }
                    DispatchQueue.main.async { [weak self] in self?.attach([image]) }
                }
            } else if let type = [UTType.commaSeparatedText, .plainText].first(where: { p.hasItemConformingToTypeIdentifier($0.identifier) }) {
                p.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, _ in
                    guard let url, let page = AdmPaper(url) else { return }
                    DispatchQueue.main.async { [weak self] in self?.setPaper(page) }
                }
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

    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool { !busy && session.hasItemsConforming(toTypeIdentifiers: [UTType.image.identifier, UTType.plainText.identifier, UTType.commaSeparatedText.identifier]) }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal { UIDropProposal(operation: .copy) }
    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) { load(session.items.map(\.itemProvider)) }

    // MARK: 보내기 · 되돌리기

    private func go() {
        guard !busy, let onSend, !typed.isEmpty || !shots.isEmpty || paper != nil else { return }
        busy = true
        refresh()
        var body: [String: Any] = ["text": paper?.text ?? typed, "images": shots.compactMap { s in
            s.jpegData(compressionQuality: 0.86).map { ["media_type": "image/jpeg", "data": $0.base64EncodedString()] }
        }]
        if let paper {
            body["file"] = paper.name
            body["note"] = typed
            body["cut"] = paper.cut
        }
        Task { @MainActor in
            do {
                try await onSend(body)
                text.text = ""
                shots = []
                busy = false
                setPaper(nil)
                drawShots()
                text.resignFirstResponder()
            } catch {
                busy = false
                refresh()
                host?.admHandle(error)
            }
        }
    }

    /// 9초 동안 되돌리기 단추를 띄운다
    func offerUndo(_ action: @escaping () async throws -> Void) {
        undo = action
        showUndo(true)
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
        host?.admRun("되돌렸어요", undo)
    }
}
