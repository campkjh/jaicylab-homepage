import Combine
import SwiftUI
import UIKit

// 고객 화면(홈·자가견적·문의·가이드·개인정보) 공용 부품. 전부 앱이 직접 그린다(웹뷰 아님 — 사장 261229).

enum JL {
    static let background = Color(uiColor: Site.background)
    static let card = Color(uiColor: UIColor(red: 0x1B / 255, green: 0x1D / 255, blue: 0x21 / 255, alpha: 1))
    static let field = Color(uiColor: UIColor(red: 0x27 / 255, green: 0x2A / 255, blue: 0x30 / 255, alpha: 1))
    static let line = Color.white.opacity(0.08)
    static let brand = Color(uiColor: Site.brand)
    static let brandLight = Color(red: 0x7F / 255, green: 0xB2 / 255, blue: 1)
    static let text = Color.white
    static let soft = Color.white.opacity(0.62)
    static let faint = Color.white.opacity(0.4)
    static let side: CGFloat = 20
}

/// 고객 화면 하나 = 이 틀 + SwiftUI 내용. 머리는 네이티브 글래스, 탭을 다시 누르면 맨 위로.
class CustomerViewController<Content: View>: UIHostingController<Content>, Reselectable {
    init(title: String?, large: Bool = false, _ content: Content) {
        super.init(rootView: content)
        self.title = title
        navigationItem.largeTitleDisplayMode = large ? .always : .never
    }

    @available(*, unavailable)
    @MainActor required dynamic init?(coder: NSCoder) { fatalError() }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Site.background
        overrideUserInterfaceStyle = .dark
        if navigationItem.largeTitleDisplayMode == .always { navigationController?.navigationBar.prefersLargeTitles = true }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.navigationBar.overrideUserInterfaceStyle = .dark
    }

    func reselect() {
        guard isViewLoaded, let scroll = view.jlFirst(UIScrollView.self) else { return }
        scroll.setContentOffset(CGPoint(x: 0, y: -scroll.adjustedContentInset.top), animated: true)
    }
}

extension UIView {
    func jlFirst<V: UIView>(_ type: V.Type) -> V? {
        for sub in subviews {
            if let hit = sub as? V { return hit }
            if let hit = sub.jlFirst(type) { return hit }
        }
        return nil
    }
}

extension UIViewController {
    /// 언어 단추(지구본) — 고르면 고객 화면이 모두 그 언어로 바뀐다
    func jlLanguageItem() -> UIBarButtonItem {
        let menu = UIMenu(title: "", children: [UIDeferredMenuElement.uncached { done in
            done(Site.locales.map { item in
                UIAction(title: item.label, state: Site.locale == item.code ? .on : .off) { _ in AppContentStore.shared.setLocale(item.code) }
            })
        }])
        let item = UIBarButtonItem(image: UIImage(systemName: "globe"), menu: menu)
        item.accessibilityLabel = T.language
        return item
    }

    var customerTabs: MainTabBarController? {
        (tabBarController as? MainTabBarController) ?? (duoRoot?.primary as? MainTabBarController)
    }
}

// MARK: - 단추

struct JLButtonStyle: ButtonStyle {
    enum Look { case primary, soft }
    var look: Look = .primary
    var height: CGFloat = 52
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .lineLimit(1).minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: height)
            .padding(.horizontal, 12)
            .foregroundStyle(look == .primary ? Color.white : JL.brandLight)
            .background(look == .primary ? JL.brand : JL.brand.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(enabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

/// 줄·카드 누름 — 살짝 밝아지기
struct JLRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .background(Color.white.opacity(configuration.isPressed ? 0.06 : 0))
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - 묶음

struct JLCard<Content: View>: View {
    var padding: CGFloat = 0
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(JL.card)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct JLDivider: View {
    var leading: CGFloat = 18
    var body: some View { Rectangle().fill(JL.line).frame(height: 1 / UIScreen.main.scale).padding(.leading, leading) }
}

struct JLSectionTitle: View {
    let text: String
    var trailing: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(.system(size: 20, weight: .bold)).foregroundStyle(JL.text).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let trailing {
                if let action {
                    Button(trailing, action: action).font(.system(size: 15, weight: .medium)).foregroundStyle(JL.brandLight)
                } else {
                    Text(trailing).font(.system(size: 15)).monospacedDigit().foregroundStyle(JL.soft)
                }
            }
        }
        .padding(.horizontal, 4)
    }
}

/// 누르는 한 줄: 그림 · 제목(작은 글) · 오른쪽 값 · 꺾쇠
struct JLRow<Icon: View>: View {
    let title: String
    var sub: String?
    var value: String?
    var chevron = true
    var action: (() -> Void)?
    @ViewBuilder let icon: Icon

    var body: some View {
        Button { action?() } label: {
            HStack(spacing: 14) {
                icon
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 16, weight: .medium)).foregroundStyle(JL.text)
                    if let sub, !sub.isEmpty { Text(sub).font(.system(size: 13)).foregroundStyle(JL.soft) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if let value { Text(value).font(.system(size: 15)).monospacedDigit().foregroundStyle(JL.soft).multilineTextAlignment(.trailing) }
                if chevron { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(JL.faint) }
            }
            .padding(.horizontal, 18).padding(.vertical, 14)
            .frame(minHeight: 56)
        }
        .buttonStyle(JLRowStyle())
        .disabled(action == nil)
    }
}

/// 고르는 표시(네모 체크)
struct JLCheck: View {
    let on: Bool
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous).fill(on ? JL.brand : Color.clear)
            RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(on ? Color.clear : Color.white.opacity(0.28), lineWidth: 1.5)
            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white).scaleEffect(on ? 1 : 0.3).opacity(on ? 1 : 0)
        }
        .frame(width: 24, height: 24)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: on)
    }
}

/// 옆으로 고르는 알약
struct JLChip: View {
    let title: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 15, weight: .semibold))
                .foregroundStyle(on ? Color.black : JL.soft)
                .padding(.horizontal, 15).frame(height: 38)
                .background(on ? Color.white : JL.card, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 굴러가는 금액
struct JLMoney: View {
    let text: String
    var size: CGFloat = 24
    var weight: Font.Weight = .bold
    var body: some View {
        Text(text).font(.system(size: size, weight: weight)).monospacedDigit().kerning(-0.3)
            .contentTransition(.numericText())
            .animation(.spring(response: 0.35, dampingFraction: 0.9), value: text)
            .lineLimit(1).minimumScaleFactor(0.6)
    }
}

struct JLTextField: View {
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var content: UITextContentType?
    var multiline = false

    var body: some View {
        Group {
            if multiline {
                TextField(placeholder, text: $text, prompt: prompt, axis: .vertical).lineLimit(5...14).padding(.vertical, 14)
            } else {
                TextField(placeholder, text: $text, prompt: prompt).frame(minHeight: 54)
            }
        }
        .font(.system(size: 16)).foregroundStyle(JL.text).tint(JL.brand)
        .keyboardType(keyboard).textContentType(content)
        .textInputAutocapitalization(keyboard == .emailAddress ? .never : .sentences)
        .autocorrectionDisabled(keyboard == .emailAddress)
        .padding(.horizontal, 16)
        .jlInputGlass()
    }

    private var prompt: Text { Text(placeholder).foregroundColor(JL.faint) }
}

// MARK: - 그림·배치·움직임

/// 사이트 그림(한 번 받으면 기억)
struct JLRemoteImage: View {
    let path: String
    @State private var image: UIImage?
    private var url: URL { Site.url(path, localized: false) }

    var body: some View {
        ZStack {
            JL.field
            if let image { Image(uiImage: image).resizable().scaledToFill().transition(.opacity) }
        }
        .task(id: path) {
            if let hit = AdmImageCache.cached(url) { image = hit; return }
            let loaded = await AdmImageCache.load(url)
            withAnimation(.easeOut(duration: 0.25)) { image = loaded }
        }
        .accessibilityHidden(true)
    }
}

/// 넘치면 다음 줄로 넘어가는 배치(기술 이름표)
struct JLFlow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { arrange(proposal.width ?? 320, subviews).size }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (point, view) in zip(arrange(bounds.width, subviews).points, subviews) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (size: CGSize, points: [CGPoint]) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for view in subviews {
            let s = view.sizeThatFits(.unspecified)
            if x > 0, x + s.width > width { x = 0; y += row + spacing; row = 0 }
            points.append(CGPoint(x: x, y: y))
            x += s.width + spacing
            row = max(row, s.height)
        }
        return (CGSize(width: width, height: y + row), points)
    }
}

/// 화면에 들어올 때 한 번 떠오르기
private struct JLReveal: ViewModifier {
    let delay: Double
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        content
            .opacity(shown || still ? 1 : 0)
            .offset(y: shown || still ? 0 : 22)
            .onAppear {
                guard !shown else { return }
                withAnimation(.spring(response: 0.6, dampingFraction: 0.9).delay(delay)) { shown = true }
            }
    }
}

extension View {
    func jlReveal(_ delay: Double = 0) -> some View { modifier(JLReveal(delay: delay)) }

    /// 가로로 넘기는 줄을 본문 폭 안에서 끊는다 — 접은 듀오에서 오른쪽 세로 줄(뒤로 단추·탭) 밑으로 들어가지 않게
    func jlSideScroll() -> some View {
        mask {
            HStack(spacing: 0) {
                Rectangle()
                LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .leading, endPoint: .trailing).frame(width: 18)
            }
        }
    }

    /// 넓은 화면(펼친 듀오·아이패드)에서도 글이 너무 길어지지 않게
    func jlColumn(_ max: CGFloat = 900) -> some View {
        padding(.horizontal, JL.side).frame(maxWidth: max).frame(maxWidth: .infinity)
    }

    /// 입력 칸 바탕 — 애플 시스템 유리(사장 261229 "인풋은 네이티브 리퀴드 글래스로"). iOS 25 이하는 옅은 채움
    @ViewBuilder func jlInputGlass(_ radius: CGFloat = 14) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if #available(iOS 26.0, *) {
            contentShape(shape).glassEffect(.regular.interactive(), in: shape)
        } else {
            background(JL.field, in: shape)
        }
    }

    /// 아래에 붙는 유리 막대
    @ViewBuilder func jlBottomBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        let content = bar()
        safeAreaInset(edge: .bottom, spacing: 0) {
            Group {
                if #available(iOS 26.0, *) {
                    content.padding(10).glassEffect(.regular.tint(JL.card.opacity(0.72)), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                } else {
                    content.padding(10).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
            }
            .frame(maxWidth: 900)
            .padding(.horizontal, 12).padding(.bottom, 8)
        }
    }
}

enum JLTap {
    static func light() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func pick() { UISelectionFeedbackGenerator().selectionChanged() }
}
