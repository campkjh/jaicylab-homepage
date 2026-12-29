import SafariServices
import SwiftUI
import UIKit

// 개발 가이드 목록·한 편, 개인정보처리방침·이용약관 — 전부 네이티브.

final class GuideListViewController: CustomerViewController<GuideListView> {
    private let bridge = GuideBridge()

    init() {
        super.init(title: AppContentStore.shared.content.about.extraGuides, GuideListView(bridge: bridge))
        bridge.owner = self
    }

    @available(*, unavailable)
    @MainActor required dynamic init?(coder: NSCoder) { fatalError() }
}

@MainActor
final class GuideBridge: ObservableObject {
    weak var owner: UIViewController?

    func open(_ slug: String) {
        guard let guide = AppContentStore.shared.content.guides.first(where: { $0.slug == slug }) else { return }
        owner?.navigationController?.pushViewController(GuideViewController(guide), animated: true)
    }

    func link(_ href: String) {
        guard let url = URL(string: href), url.scheme == "https" else { return }
        let safari = SFSafariViewController(url: url)
        safari.preferredControlTintColor = .white
        safari.preferredBarTintColor = Site.background
        safari.dismissButtonStyle = .close
        owner?.present(safari, animated: true)
    }

    func contact() {
        guard let owner, let tabs = owner.customerTabs else { return }
        tabs.duoRoot?.closeDetail(animated: true)
        owner.navigationController?.popToRootViewController(animated: false)
        tabs.select(.contact)
    }
}

struct GuideListView: View {
    @ObservedObject var bridge: GuideBridge
    @ObservedObject private var store = AppContentStore.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                ForEach(store.content.guideGroups, id: \.label) { group in
                    VStack(alignment: .leading, spacing: 12) {
                        JLSectionTitle(text: group.label)
                        JLCard {
                            ForEach(group.items, id: \.slug) { item in
                                if item != group.items.first { JLDivider(leading: 76) }
                                JLRow(title: item.title, sub: item.meta, action: { bridge.open(item.slug) }) { GuideIcon(slug: item.slug) }
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 12)
            .jlColumn()
        }
        .background(JL.background.ignoresSafeArea())
    }
}

struct GuideIcon: View {
    let slug: String
    var size: CGFloat = 44
    private var tint: Color {
        switch slug {
        case "apple-developer": return .black
        case "kakao-developers": return Color(red: 1, green: 0xCA / 255, blue: 0x2C / 255)
        case "naver-developers": return Color(red: 0, green: 0xE2 / 255, blue: 0x61 / 255)
        default: return .white
        }
    }

    var body: some View {
        Image("Guide-\(slug)").resizable().scaledToFit().frame(width: size * 0.58, height: size * 0.58)
            .frame(width: size, height: size).background(tint, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// 가이드 한 편
final class GuideViewController: CustomerViewController<GuideView> {
    private let bridge = GuideBridge()

    init(_ guide: AppContent.Guide) {
        super.init(title: guide.titleTop, GuideView(guide: guide, bridge: bridge))
        bridge.owner = self
    }

    @available(*, unavailable)
    @MainActor required dynamic init?(coder: NSCoder) { fatalError() }
}

struct GuideView: View {
    let guide: AppContent.Guide
    @ObservedObject var bridge: GuideBridge
    @State private var open: Set<String> = ["01"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                VStack(alignment: .leading, spacing: 16) {
                    GuideIcon(slug: guide.slug, size: 60)
                    Text("\(guide.titleTop)\n\(guide.titleBottom)").font(.system(size: 28, weight: .bold)).kerning(-0.5).lineSpacing(2).foregroundStyle(JL.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(guide.description).font(.system(size: 15)).lineSpacing(6).foregroundStyle(JL.soft)
                    if let stats = guide.stats, !stats.isEmpty { statRow(stats) }
                    if let cta = guide.primaryCta { Button(cta.label) { bridge.link(cta.href) }.buttonStyle(JLButtonStyle()).padding(.top, 4) }
                }
                if !guide.overviewItems.isEmpty { overview }
                steps
                if let pitfalls = guide.pitfalls, !pitfalls.isEmpty { notes(T.pitfalls, pitfalls) }
                if let links = guide.resources, !links.isEmpty { resources(links) }
                Button(T.askUs) { bridge.contact() }.buttonStyle(JLButtonStyle(look: .soft))
            }
            .padding(.top, 12).padding(.bottom, 36)
            .jlColumn()
        }
        .background(JL.background.ignoresSafeArea())
    }

    private func statRow(_ stats: [AppContent.Guide.Stat]) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(stats, id: \.self) { s in
                VStack(alignment: .leading, spacing: 5) {
                    Text(s.label).font(.system(size: 12)).foregroundStyle(JL.soft)
                    Text(s.value).font(.system(size: 15, weight: .semibold)).foregroundStyle(JL.text)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(JL.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 12) {
            JLSectionTitle(text: T.checklist)
            if let desc = guide.overviewDesc { Text(desc).font(.system(size: 14)).lineSpacing(5).foregroundStyle(JL.soft).padding(.horizontal, 4) }
            noteCard(guide.overviewItems)
        }
    }

    private func notes(_ title: String, _ list: [AppContent.Guide.Note]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            JLSectionTitle(text: title)
            noteCard(list)
        }
    }

    private func noteCard(_ list: [AppContent.Guide.Note]) -> some View {
        JLCard {
            ForEach(list, id: \.self) { n in
                if n != list.first { JLDivider() }
                VStack(alignment: .leading, spacing: 5) {
                    Text(n.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(JL.text)
                    Text(n.desc).font(.system(size: 14)).lineSpacing(4).foregroundStyle(JL.soft)
                }
                .padding(18)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 12) {
            JLSectionTitle(text: T.steps)
            JLCard {
                ForEach(guide.steps, id: \.no) { step in
                    if step.no != guide.steps.first?.no { JLDivider(leading: 62) }
                    let on = open.contains(step.no)
                    Button {
                        JLTap.pick()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { if on { open.remove(step.no) } else { open.insert(step.no) } }
                    } label: {
                        HStack(alignment: .top, spacing: 14) {
                            Text(step.no).font(.system(size: 15, weight: .bold)).monospacedDigit().foregroundStyle(JL.brandLight).frame(width: 30, alignment: .leading).padding(.top, 1)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(step.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(JL.text)
                                Text(step.desc).font(.system(size: 14)).lineSpacing(4).foregroundStyle(JL.soft)
                                if on {
                                    VStack(alignment: .leading, spacing: 9) {
                                        ForEach(step.details, id: \.self) { line in
                                            HStack(alignment: .firstTextBaseline, spacing: 9) {
                                                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(JL.brandLight)
                                                Text(line).font(.system(size: 14)).lineSpacing(3).foregroundStyle(JL.text.opacity(0.86))
                                            }
                                        }
                                    }
                                    .padding(.top, 9)
                                    .transition(.opacity)
                                }
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(JL.faint).rotationEffect(.degrees(on ? 180 : 0)).padding(.top, 4)
                        }
                        .padding(18)
                    }
                    .buttonStyle(JLRowStyle())
                }
            }
        }
    }

    private func resources(_ links: [AppContent.Guide.Resource]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            JLSectionTitle(text: T.links)
            JLCard {
                ForEach(links, id: \.self) { link in
                    if link != links.first { JLDivider(leading: 62) }
                    JLRow(title: link.title, sub: link.desc, action: { bridge.link(link.href) }) {
                        Image(systemName: "safari").font(.system(size: 19)).foregroundStyle(JL.text).frame(width: 30)
                    }
                }
            }
        }
    }
}

/// 긴 글(개인정보처리방침 · 이용약관)
final class DocumentViewController: CustomerViewController<DocumentView> {
    enum Kind { case privacy, terms }

    init(_ kind: Kind) {
        let c = AppContentStore.shared.content
        super.init(title: kind == .privacy ? c.privacy.title : c.about.termsTitle, DocumentView(kind: kind))
    }

    @available(*, unavailable)
    @MainActor required dynamic init?(coder: NSCoder) { fatalError() }
}

struct DocumentView: View {
    let kind: DocumentViewController.Kind
    @ObservedObject private var store = AppContentStore.shared

    var body: some View {
        let c = store.content
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if kind == .privacy {
                    Text(c.privacy.intro).modifier(Paragraph())
                    ForEach(c.privacy.articles, id: \.h) { a in article(a.h, a.b) }
                    Text(c.privacy.effective).font(.system(size: 13)).foregroundStyle(JL.faint)
                } else {
                    ForEach(c.about.termsArticles, id: \.h) { a in article(a.h, [a.b]) }
                    Text(c.about.termsEffective).font(.system(size: 13)).foregroundStyle(JL.faint)
                }
            }
            .textSelection(.enabled)
            .padding(.top, 12).padding(.bottom, 36)
            .jlColumn()
        }
        .background(JL.background.ignoresSafeArea())
    }

    private func article(_ title: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(JL.text).accessibilityAddTraits(.isHeader)
            ForEach(lines, id: \.self) { Text($0).modifier(Paragraph()) }
        }
    }

    private struct Paragraph: ViewModifier {
        func body(content: Content) -> some View { content.font(.system(size: 15)).lineSpacing(6).foregroundStyle(JL.soft) }
    }
}
