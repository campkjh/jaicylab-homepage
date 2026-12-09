import UIKit

/// 앱의 모든 팝업(확인창·알림·입력창·고르기 목록)과 토스트는 이 두 타입으로만 띄운다.
/// 모양 = 원라인 네이티브 카드 팝업(가운데 유리 판 r34 + 흰 카드 r26 · 글 17 · 단추 52·r16 연한 파랑/로그인 그라데이션)
///      · 토스트 = 원라인 유리 알약(안전영역 바로 아래 · 종류 아이콘 · 위로 밀면 닫힘).
/// (지금 파일은 API 자리 — 같은 API 그대로 원라인 카드·유리 알약 구현으로 채운다.)
enum OLPopup {
    struct Button {
        enum Role { case normal, primary, destructive, cancel }
        let title: String
        let role: Role
        let action: (() -> Void)?

        init(_ title: String, role: Role = .normal, action: (() -> Void)? = nil) {
            self.title = title
            self.role = role
            self.action = action
        }
    }

    struct Field {
        let placeholder: String
        let text: String?
        let secure: Bool
        let keyboard: UIKeyboardType
        let contentType: UITextContentType?

        init(_ placeholder: String, text: String? = nil, secure: Bool = false, keyboard: UIKeyboardType = .default, contentType: UITextContentType? = nil) {
            self.placeholder = placeholder
            self.text = text
            self.secure = secure
            self.keyboard = keyboard
            self.contentType = contentType
        }
    }

    struct MenuItem {
        let title: String
        let symbol: String?
        let destructive: Bool
        let action: () -> Void

        init(_ title: String, symbol: String? = nil, destructive: Bool = false, action: @escaping () -> Void) {
            self.title = title
            self.symbol = symbol
            self.destructive = destructive
            self.action = action
        }
    }

    /// 제목·설명·단추(가로 나란히, cancel 은 왼쪽)
    static func show(_ title: String, message: String? = nil, buttons: [Button], from vc: UIViewController? = nil) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        for b in buttons {
            let style: UIAlertAction.Style = b.role == .cancel ? .cancel : (b.role == .destructive ? .destructive : .default)
            alert.addAction(UIAlertAction(title: b.title, style: style) { _ in b.action?() })
        }
        present(alert, from: vc)
    }

    /// 단추 하나짜리 알림
    static func alert(_ title: String, message: String? = nil, button: String = "확인", from vc: UIViewController? = nil, then: (() -> Void)? = nil) {
        show(title, message: message, buttons: [Button(button, role: .primary, action: then)], from: vc)
    }

    /// 취소 / 확인(destructive 면 지우기 같은 위험 동작)
    static func confirm(_ title: String, message: String? = nil, confirm: String = "확인", cancel: String = "취소", destructive: Bool = false,
                        from vc: UIViewController? = nil, onCancel: (() -> Void)? = nil, onConfirm: @escaping () -> Void) {
        show(title, message: message, buttons: [
            Button(cancel, role: .cancel, action: onCancel),
            Button(confirm, role: destructive ? .destructive : .primary, action: onConfirm),
        ], from: vc)
    }

    /// 글칸 입력(여러 칸) — 확인을 누르면 칸 순서대로 값을 돌려준다
    static func prompt(_ title: String, message: String? = nil, fields: [Field], confirm: String = "확인", cancel: String = "취소",
                       from vc: UIViewController? = nil, onCancel: (() -> Void)? = nil, onSubmit: @escaping ([String]) -> Void) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        for f in fields {
            alert.addTextField { t in
                t.placeholder = f.placeholder
                t.text = f.text
                t.isSecureTextEntry = f.secure
                t.keyboardType = f.keyboard
                t.textContentType = f.contentType
            }
        }
        alert.addAction(UIAlertAction(title: cancel, style: .cancel) { _ in onCancel?() })
        alert.addAction(UIAlertAction(title: confirm, style: .default) { [weak alert] _ in
            onSubmit(alert?.textFields?.map { $0.text ?? "" } ?? [])
        })
        present(alert, from: vc)
    }

    /// 고르기 목록(아래 시트 대신 카드 안 줄 목록 + 취소)
    static func menu(_ title: String?, message: String? = nil, items: [MenuItem], cancel: String = "취소", from vc: UIViewController? = nil) {
        let sheet = UIAlertController(title: title, message: message, preferredStyle: .actionSheet)
        for item in items {
            sheet.addAction(UIAlertAction(title: item.title, style: item.destructive ? .destructive : .default) { _ in item.action() })
        }
        sheet.addAction(UIAlertAction(title: cancel, style: .cancel))
        present(sheet, from: vc)
    }

    static func present(_ controller: UIViewController, from vc: UIViewController?) {
        guard let host = vc ?? topViewController() else { return }
        if let pop = controller.popoverPresentationController {
            pop.sourceView = host.view
            pop.sourceRect = CGRect(x: host.view.bounds.midX, y: host.view.bounds.maxY - 40, width: 1, height: 1)
        }
        host.present(controller, animated: true)
    }

    static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
            ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }
}

enum OLToast {
    enum Kind { case success, error, info, warning, plain }

    /// 유리 알약 토스트(안전영역 바로 아래) — 한 번에 하나, 새 것이 앞 것을 밀어낸다
    static func show(_ text: String, kind: Kind = .plain, description: String? = nil) {
        guard let host = OLPopup.topViewController()?.view.window else { return }
        let label = UILabel()
        label.text = description.map { "\(text)\n\($0)" } ?? text
        label.numberOfLines = 0
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.75)
        label.layer.cornerRadius = 20
        label.clipsToBounds = true
        let size = label.sizeThatFits(CGSize(width: host.bounds.width - 64, height: 200))
        label.frame = CGRect(x: (host.bounds.width - size.width - 32) / 2, y: host.safeAreaInsets.top + 8, width: size.width + 32, height: max(40, size.height + 20))
        host.addSubview(label)
        UIView.animate(withDuration: 0.3, delay: 2, options: []) { label.alpha = 0 } completion: { _ in label.removeFromSuperview() }
    }
}
