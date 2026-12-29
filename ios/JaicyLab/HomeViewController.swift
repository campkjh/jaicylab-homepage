import Combine
import SwiftUI
import UIKit

/// 홈 탭(네이티브) — 회사소개. 글은 웹 홈과 같은 것(AppContent.about).
final class HomeViewController: CustomerViewController<HomeView> {
    private let bridge = HomeBridge()
    private var watch: AnyCancellable?

    init() {
        super.init(title: T.home, HomeView(bridge: bridge))
        bridge.owner = self
    }

    @available(*, unavailable)
    @MainActor required dynamic init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        let logo = UIImageView(image: UIImage(named: "LaunchLogo")?.withRenderingMode(.alwaysTemplate))
        logo.tintColor = .white
        logo.contentMode = .scaleAspectFit
        logo.isAccessibilityElement = true
        logo.accessibilityLabel = "JAICYLAB"
        logo.translatesAutoresizingMaskIntoConstraints = false
        logo.heightAnchor.constraint(equalToConstant: 22).isActive = true
        logo.widthAnchor.constraint(equalToConstant: 78).isActive = true
        navigationItem.titleView = logo
        navigationItem.rightBarButtonItem = jlLanguageItem()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        bridge.visible = true
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        bridge.visible = false
    }
}

/// 홈 화면이 바깥(탭·화면 이동)에 부탁하는 일
@MainActor
final class HomeBridge: ObservableObject {
    @Published var visible = true
    weak var owner: UIViewController?

    func contact() { owner?.customerTabs?.select(.contact) }
    func estimate() { owner?.customerTabs?.select(.estimate) }
    func guides() { push(GuideListViewController()) }
    func privacy() { push(DocumentViewController(.privacy)) }
    func terms() { push(DocumentViewController(.terms)) }
    private func push(_ vc: UIViewController) { owner?.navigationController?.pushViewController(vc, animated: true) }
}

struct HomeView: View {
    @ObservedObject var bridge: HomeBridge
    @ObservedObject private var store = AppContentStore.shared
    @State private var heroShown = true
    private var c: AppContent.About { store.content.about }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > 620
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        hero(geo, reader, wide)
                        VStack(spacing: 72) {
                            about(wide)
                            services(wide).id("services")
                            portfolio
                            tech
                            process(wide)
                            vision(wide)
                            closing(wide)
                        }
                        .padding(.top, 24).padding(.bottom, 40)
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .background(JL.background.ignoresSafeArea())
        .id(store.content.locale)
    }

    // MARK: 첫 장

    private func hero(_ geo: GeometryProxy, _ reader: ScrollViewProxy, _ wide: Bool) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Text(c.heroKicker).font(.system(size: 12, weight: .bold)).kerning(1).foregroundStyle(JL.faint).jlReveal(0.05)
            VStack(spacing: 2) {
                Text(c.heroTitle1).foregroundStyle(LinearGradient(colors: [.white, .white.opacity(0.7)], startPoint: .leading, endPoint: .trailing))
                Text(c.heroTitle2).foregroundStyle(LinearGradient(colors: [Color(red: 0.2, green: 0.5, blue: 1), JL.brandLight], startPoint: .leading, endPoint: .trailing))
            }
            .font(.system(size: wide ? 52 : 36, weight: .bold)).kerning(-0.8)
            .minimumScaleFactor(0.7)
            .padding(.top, 14)
            .jlReveal(0.12)
            ViewThatFits(in: .horizontal) {
                VStack(spacing: 6) { Text(c.heroDesc1); Text(c.heroDesc2) }.lineLimit(1).fixedSize()
                Text(c.heroDesc1 + " " + c.heroDesc2).lineSpacing(5)   // 좁으면 한 문단으로 자연스럽게
            }
            .font(.system(size: 15)).foregroundStyle(JL.text.opacity(0.8))
            .frame(maxWidth: 480)
                .padding(.top, 20).jlReveal(0.2)
            HStack(spacing: 10) {
                Button(c.heroCta1) { bridge.contact() }.buttonStyle(JLButtonStyle())
                Button(c.heroCta2) { withAnimation(.easeInOut(duration: 0.5)) { reader.scrollTo("services", anchor: .top) } }.buttonStyle(JLButtonStyle(look: .soft))
            }
            .frame(maxWidth: 440)
            .padding(.top, 32).jlReveal(0.28)
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .frame(height: max(geo.size.height, 460))
        .background {
            HomeChainView(playing: bridge.visible && heroShown)
                .opacity(0.66)
                .padding(.top, -geo.safeAreaInsets.top).padding(.bottom, -40)
                .padding(.leading, -geo.safeAreaInsets.leading).padding(.trailing, -geo.safeAreaInsets.trailing)   // 접은 듀오의 세로 줄 뒤까지
                .overlay(alignment: .bottom) {
                    LinearGradient(colors: [JL.background.opacity(0), JL.background], startPoint: .top, endPoint: .bottom).frame(height: 180).padding(.bottom, -41)
                }
                .overlay { RadialGradient(colors: [.black.opacity(0.55), .black.opacity(0)], center: .center, startRadius: 30, endRadius: 330) }
                .allowsHitTesting(false)
        }
        .onAppear { heroShown = true }
        .onDisappear { heroShown = false }
    }

    private func head(_ kicker: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(kicker).font(.system(size: 12, weight: .bold)).kerning(0.6).foregroundStyle(JL.brandLight)
            Text(title).font(.system(size: 26, weight: .bold)).kerning(-0.5).lineSpacing(3).foregroundStyle(JL.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func columns(_ wide: Bool, _ count: Int = 2) -> [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: wide ? count : 1) }

    // MARK: 회사 · 숫자

    private func about(_ wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            head(c.aboutKicker, c.aboutTitle)
            Text(c.aboutDesc).font(.system(size: 16)).lineSpacing(7).foregroundStyle(JL.soft)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: wide ? 4 : 2), spacing: 12) {
                stat(30, "+", c.statLaunched)
                stat(100, "k+", c.statUsers)
                stat(99, ".9%", c.statUptime)
                stat(24, "/7", c.statIssue)
            }
            JLCard {
                value("target", c.value1Title, c.value1Desc)
                JLDivider(leading: 62)
                value("person.2.fill", c.value2Title, c.value2Desc)
                JLDivider(leading: 62)
                value("chart.bar.fill", c.value3Title, c.value3Desc)
            }
        }
        .jlColumn().jlReveal()
    }

    private func stat(_ number: Int, _ suffix: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            CountUpText(target: number, suffix: suffix)
            Text(label).font(.system(size: 13)).foregroundStyle(JL.soft)
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(JL.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(number)\(suffix)")
    }

    private func value(_ icon: String, _ title: String, _ desc: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(JL.brandLight).frame(width: 30, height: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(JL.text)
                Text(desc).font(.system(size: 14)).lineSpacing(4).foregroundStyle(JL.soft)
            }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: 서비스

    private func services(_ wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            head(c.servicesKicker, c.servicesTitle1 + "\n" + c.servicesTitle2)
            LazyVGrid(columns: columns(wide), spacing: 12) {
                service("iphone", c.service1Title, c.service1Desc)
                service("macwindow", c.service2Title, c.service2Desc)
                service("server.rack", c.service3Title, c.service3Desc)
                service("sparkles", c.service4Title, c.service4Desc)
            }
            Button(c.extraSelfEstimate) { bridge.estimate() }.buttonStyle(JLButtonStyle())
        }
        .jlColumn().jlReveal()
    }

    private func service(_ icon: String, _ title: String, _ desc: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon).font(.system(size: 20, weight: .semibold)).foregroundStyle(JL.brandLight)
                .frame(width: 46, height: 46).background(JL.brand.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(JL.text)
                Text(desc).font(.system(size: 14)).lineSpacing(4).foregroundStyle(JL.soft)
            }
            Spacer(minLength: 0)
        }
        .padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(JL.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: 포트폴리오

    private var portfolio: some View {
        VStack(alignment: .leading, spacing: 24) {
            head("PORTFOLIO", c.nav["portfolio"] ?? "").jlColumn()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(c.portfolio, id: \.self) { p in
                        VStack(alignment: .leading, spacing: 0) {
                            JLRemoteImage(path: p.image).frame(width: 296, height: 166).clipped()
                            HStack {
                                Text(p.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(JL.text)
                                Spacer(minLength: 8)
                                Text(p.category).font(.system(size: 13)).foregroundStyle(JL.soft)
                            }
                            .padding(.horizontal, 16).frame(height: 54)
                        }
                        .frame(width: 296)
                        .background(JL.card)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, JL.side)
            }
            .jlSideScroll()
        }
        .jlReveal()
    }

    // MARK: 기술

    private static let stacks = ["Swift / SwiftUI", "Kotlin / Compose", "React Native", "Flutter", "Next.js / React", "Vue.js / Nuxt", "Node.js / NestJS",
                                 "Spring Boot", "Ionic / Capacitor", "Supabase / Firebase", "PostgreSQL / MongoDB", "AWS / GCP / Vercel"]

    private var tech: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                head(c.techKicker, c.techTitle)
                Text(c.techDesc).font(.system(size: 15)).lineSpacing(5).foregroundStyle(JL.soft)
            }
            LogoMarquee()
                .frame(height: 96)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .accessibilityHidden(true)
            JLFlow {
                ForEach(Self.stacks, id: \.self) { name in
                    Text(name).font(.system(size: 13, weight: .medium)).foregroundStyle(JL.soft)
                        .padding(.horizontal, 12).padding(.vertical, 7).background(JL.card, in: Capsule())
                }
            }
        }
        .jlColumn().jlReveal()
    }

    // MARK: 진행 · 차이

    private func process(_ wide: Bool) -> some View {
        let steps = [("01", "Discovery", c.step1Items), ("02", "Design", c.step2Items), ("03", "Build", c.step3Items), ("04", "Launch & Grow", c.step4Items)]
        return VStack(alignment: .leading, spacing: 24) {
            head(c.processKicker, c.processTitle)
            JLCard {
                ForEach(steps, id: \.0) { step in
                    if step.0 != "01" { JLDivider(leading: 62) }
                    HStack(alignment: .top, spacing: 14) {
                        Text(step.0).font(.system(size: 15, weight: .bold)).monospacedDigit().foregroundStyle(JL.brandLight).frame(width: 30, alignment: .leading)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(step.1).font(.system(size: 17, weight: .semibold)).foregroundStyle(JL.text)
                            Text(step.2.joined(separator: " · ")).font(.system(size: 14)).lineSpacing(4).foregroundStyle(JL.soft)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(18)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .jlColumn().jlReveal()
    }

    private func vision(_ wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            head(c.visionKicker, c.visionTitle1 + "\n" + c.visionTitle2)
            LazyVGrid(columns: columns(wide), spacing: 12) {
                ForEach(Array(c.visionPairs.enumerated()), id: \.offset) { _, pair in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(pair.before).font(.system(size: 14)).strikethrough(true, color: JL.faint).foregroundStyle(JL.faint)
                        Text(pair.after).font(.system(size: 16, weight: .semibold)).lineSpacing(3).foregroundStyle(JL.text)
                    }
                    .padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(JL.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Before, \(pair.before). After, \(pair.after)")
                }
            }
        }
        .jlColumn().jlReveal()
    }

    // MARK: 끝

    private func closing(_ wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            head("CONTACT", c.contactTitle)
            Button(c.heroCta1) { bridge.contact() }.buttonStyle(JLButtonStyle())
            JLCard {
                row(c.extraGuides, "book") { bridge.guides() }
                JLDivider(leading: 62)
                row(c.resPrivacy, "hand.raised") { bridge.privacy() }
                JLDivider(leading: 62)
                row(c.resTerms, "doc.text") { bridge.terms() }
            }
            Text(c.footerCopy).font(.system(size: 12)).foregroundStyle(JL.faint).frame(maxWidth: .infinity)
        }
        .jlColumn().jlReveal()
    }

    private func row(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        JLRow(title: title, action: action) { Image(systemName: icon).font(.system(size: 18)).foregroundStyle(JL.text).frame(width: 30) }
    }
}

/// 화면에 들어오면 0부터 한 번 올라가는 숫자
private struct CountUpText: View {
    let target: Int
    let suffix: String
    @State private var value = 0.0
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Counter(value: value, suffix: suffix)
            .onAppear {
                guard value == 0 else { return }
                if still { value = Double(target) } else { withAnimation(.easeOut(duration: 1.1)) { value = Double(target) } }
            }
    }

    private struct Counter: View, Animatable {
        var value: Double
        let suffix: String
        var animatableData: Double { get { value } set { value = newValue } }
        var body: some View { Text("\(Int(value.rounded()))\(suffix)").font(.system(size: 28, weight: .bold)).monospacedDigit().foregroundStyle(JL.text) }
    }
}

/// 기술 로고가 옆으로 천천히 흐르는 띠. Core Animation 이 그려서 앱은 쉬고 있다.
private struct LogoMarquee: UIViewRepresentable {
    func makeUIView(context: Context) -> MarqueeView { MarqueeView() }
    func updateUIView(_ view: MarqueeView, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: MarqueeView, context: Context) -> CGSize? { proposal.replacingUnspecifiedDimensions() }

    final class MarqueeView: UIView {
        private static let logos: [(String, CGFloat)] = [("swift", 28), ("kotlin", 28), ("react", 36), ("nextjs", 20), ("vue", 30), ("flutter", 26),
                                                         ("ionic", 24), ("capacitor", 24), ("spring", 26), ("github", 24)]
        private let belt = UIView()
        private var loop: CGFloat = 0

        override init(frame: CGRect) {
            super.init(frame: frame)
            clipsToBounds = true
            addSubview(belt)
            var x: CGFloat = 0
            for round in 0..<3 {
                if round == 1 { loop = x }
                for (name, height) in Self.logos {
                    guard let image = UIImage(named: "Tech-\(name)"), image.size.height > 0 else { continue }
                    let width = image.size.width * height / image.size.height
                    let v = UIImageView(image: image)
                    v.contentMode = .scaleAspectFit
                    v.frame = CGRect(x: x, y: (96 - height) / 2, width: width, height: height)
                    belt.addSubview(v)
                    x += width + 44
                }
            }
            NotificationCenter.default.addObserver(self, selector: #selector(run), name: UIApplication.didBecomeActiveNotification, object: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            run()
        }

        @objc private func run() {
            belt.layer.removeAnimation(forKey: "flow")
            guard window != nil, !UIAccessibility.isReduceMotionEnabled, loop > 0 else { return }
            let a = CABasicAnimation(keyPath: "transform.translation.x")
            a.fromValue = 0
            a.toValue = -loop
            a.duration = CFTimeInterval(loop / 34)
            a.repeatCount = .infinity
            belt.layer.add(a, forKey: "flow")
        }
    }
}
