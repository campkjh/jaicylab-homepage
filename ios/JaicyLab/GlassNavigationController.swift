import UIKit

/// 탭마다 쓰는 네이티브 머리. iOS 26 에서는 바 단추·제목이 Liquid Glass 로 떠 있고 배경은 투명(내용이 밑으로 흐르며
/// 스크롤 가장자리 효과로 흐려진다). 그 이전 iOS 는 흐린 바 배경으로 대신한다.
final class GlassNavigationController: UINavigationController {
    override var childForStatusBarStyle: UIViewController? { topViewController }

    /// 탭바는 탭 첫 화면에서만 — 안으로 들어간(푸시된) 화면은 전부 탭바를 숨긴다(사장 261209).
    /// 아이폰 듀오를 펼친 화면이면 주 화면에서 들어가는 화면은 오른쪽 상세 칸에 연다(사장 261221 "뭐 누르면 우측 화면이 펼쳐지게").
    override func pushViewController(_ viewController: UIViewController, animated: Bool) {
        if !viewControllers.isEmpty, let duo = duoRoot, duo.isInMain(self), duo.showDetail(viewController) { return }
        if !viewControllers.isEmpty { viewController.hidesBottomBarWhenPushed = true }
        super.pushViewController(viewController, animated: animated)
    }

    /// 상세 칸 첫 화면에서 뒤로 = 칸 닫기
    override func popViewController(animated: Bool) -> UIViewController? {
        if viewControllers.count == 1, let duo = duoRoot, duo.closeDetail(containing: self, animated: animated) { return nil }
        return super.popViewController(animated: animated)
    }

    override func setViewControllers(_ viewControllers: [UIViewController], animated: Bool) {
        viewControllers.dropFirst().forEach { $0.hidesBottomBarWhenPushed = true }
        super.setViewControllers(viewControllers, animated: animated)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationBar.tintColor = .label
        let large: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 30, weight: .bold)]
        let small: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 17, weight: .semibold)]
        if #available(iOS 26.0, *) {
            let a = UINavigationBarAppearance()
            a.configureWithTransparentBackground()
            a.largeTitleTextAttributes = large
            a.titleTextAttributes = small
            navigationBar.standardAppearance = a
            navigationBar.scrollEdgeAppearance = a
            navigationBar.compactAppearance = a
        } else {
            let standard = UINavigationBarAppearance()
            standard.configureWithDefaultBackground()
            standard.largeTitleTextAttributes = large
            standard.titleTextAttributes = small
            let edge = UINavigationBarAppearance()
            edge.configureWithTransparentBackground()
            edge.largeTitleTextAttributes = large
            edge.titleTextAttributes = small
            navigationBar.standardAppearance = standard
            navigationBar.scrollEdgeAppearance = edge
            navigationBar.compactAppearance = standard
        }
    }
}

enum Glass {
    /// 알약 칩: iOS 26 은 유리, 그 전은 회색/채움.
    static func chip(selected: Bool) -> UIButton.Configuration {
        var config: UIButton.Configuration
        if #available(iOS 26.0, *) {
            config = selected ? .prominentGlass() : .glass()
        } else {
            config = selected ? .filled() : .gray()
        }
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 14, bottom: 8, trailing: 14)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attrs in
            var a = attrs
            a.font = UIFont.systemFont(ofSize: 14, weight: selected ? .bold : .semibold)
            return a
        }
        return config
    }

    /// 크게 누르는 단추(로그인 등)
    static func bigButton(title: String, image: UIImage?, background: UIColor, foreground: UIColor) -> UIButton.Configuration {
        var config = UIButton.Configuration.filled()
        config.title = title
        config.image = image
        config.imagePadding = 8
        config.baseBackgroundColor = background
        config.baseForegroundColor = foreground
        config.cornerStyle = .fixed
        config.background.cornerRadius = 16
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attrs in
            var a = attrs
            a.font = UIFont.systemFont(ofSize: 17, weight: .semibold)
            return a
        }
        return config
    }
}
