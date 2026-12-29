import Combine
import PDFKit
import SwiftUI
import UIKit

/// 자가견적 탭(네이티브) — 앱 견적 · 홈페이지 견적. 고를 때마다 아래 금액이 바로 바뀐다.
final class EstimateViewController: CustomerViewController<EstimateView> {
    private let bridge: EstimateBridge

    init() {
        let bridge = EstimateBridge(EstimateModel())
        self.bridge = bridge
        super.init(title: T.estimate, large: true, EstimateView(model: bridge.model, bridge: bridge))
        bridge.owner = self
    }

    @available(*, unavailable)
    @MainActor required dynamic init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.rightBarButtonItem = jlLanguageItem()
    }
}

/// 견적 화면들이 서로 여는 일. 화면마다 하나씩 갖고 같은 model 을 본다.
@MainActor
final class EstimateBridge: ObservableObject {
    let model: EstimateModel
    weak var owner: UIViewController?
    init(_ model: EstimateModel) { self.model = model }

    private func push<V: View>(_ title: String, _ make: (EstimateBridge) -> V) {
        let next = EstimateBridge(model)
        let vc = CustomerViewController(title: title, make(next))
        next.owner = vc
        owner?.navigationController?.pushViewController(vc, animated: true)
    }

    func packages() { push(T.package) { PackageListView(model: model, bridge: $0) } }
    func category(_ c: AppContent.Estimate.Category) { push(c.title) { CategoryView(category: c, model: model, bridge: $0) } }
    func summary() { push(T.summary) { SummaryView(model: model, bridge: $0) } }

    func request() {
        guard !model.isEmpty else { OLToast.show(model.text.toastNeedItem, kind: .error); return }
        push(T.sendQuote) { QuoteRequestView(model: model, bridge: $0) }
    }

    func pdf() {
        guard !model.isEmpty else { OLToast.show(model.text.toastNeedItem, kind: .error); return }
        let title = model.kind == .app ? model.text.quoteDocTitle : "홈페이지 제작 견적서 · 기능명세서"
        owner?.navigationController?.pushViewController(QuotePDFViewController(QuotePDF(model, title: title)), animated: true)
    }

    func close() { owner?.navigationController?.popViewController(animated: true) }

    /// 유형을 고른 뒤: 한 칸 화면이면 돌아가고, 펼친 듀오 오른쪽 칸이면 그대로 둔다(왼쪽이 바로 바뀐다)
    func closeIfAlone() {
        guard let owner, let nav = owner.navigationController else { return }
        if let duo = owner.duoRoot, duo.isInDetail(nav) { return }
        nav.popViewController(animated: true)
    }

    func requestSent() {
        guard let owner, let nav = owner.navigationController else { return }
        if let duo = owner.duoRoot, duo.isInDetail(nav) { duo.closeDetail(animated: true) } else { nav.popToRootViewController(animated: true) }
    }
}

// MARK: - 첫 화면

struct EstimateView: View {
    @ObservedObject var model: EstimateModel
    @ObservedObject var bridge: EstimateBridge

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                Picker("", selection: $model.kind) {
                    Text(model.text.tabApp).tag(EstimateModel.Kind.app)
                    Text(model.text.tabWeb).tag(EstimateModel.Kind.web)
                }
                .pickerStyle(.segmented)
                if model.kind == .app { app } else { WebQuoteView(model: model) }
            }
            .padding(.top, 8).padding(.bottom, 28)
            .jlColumn()
        }
        .scrollDismissesKeyboard(.immediately)
        .jlBottomBar { TotalBar(model: model, onTotal: bridge.summary, onSubmit: bridge.request) }
        .ignoresSafeArea(.keyboard, edges: .bottom)   // 옆 칸에서 글을 쓸 때 왼쪽 합계 막대가 키보드 위로 튀지 않게
        .background(JL.background.ignoresSafeArea())
    }

    private var app: some View {
        Group {
            package
            VStack(alignment: .leading, spacing: 12) {
                JLSectionTitle(text: T.conditions)
                JLCard {
                    option(model.text.designLevel, model.data.designs, $model.design)
                    JLDivider()
                    option(model.text.timeline, model.data.timelines, $model.timeline)
                    JLDivider()
                    HStack {
                        Text(T.s("개발 방식", "Development", "開発方式", "开发方式")).font(.system(size: 16, weight: .medium)).foregroundStyle(JL.text)
                        Spacer(minLength: 12)
                        Text(model.modeLabel).font(.system(size: 15)).foregroundStyle(JL.soft).multilineTextAlignment(.trailing)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 14).frame(minHeight: 56)
                    .accessibilityElement(children: .combine)
                }
            }
            features
        }
    }

    // 서비스 유형 + 규모
    private var package: some View {
        VStack(alignment: .leading, spacing: 12) {
            JLSectionTitle(text: T.package)
            JLCard {
                Button { bridge.packages() } label: {
                    HStack(spacing: 14) {
                        if let p = model.package {
                            Image("Est\(p.icon)").resizable().scaledToFit().frame(width: 28, height: 28)
                                .frame(width: 50, height: 50).background(JL.field, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                        } else {
                            Image(systemName: "slider.horizontal.3").font(.system(size: 20, weight: .semibold)).foregroundStyle(JL.brandLight)
                                .frame(width: 50, height: 50).background(JL.field, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(model.package?.label ?? T.custom).font(.system(size: 19, weight: .bold)).foregroundStyle(JL.text)
                            Text(model.package?.sub ?? model.text.selectedCount.filled(model.selected.count)).font(.system(size: 14)).foregroundStyle(JL.soft).lineLimit(2)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(JL.faint)
                    }
                    .padding(18)
                }
                .buttonStyle(JLRowStyle())
                if let p = model.package {
                    JLDivider()
                    TierPicker(model: model, package: p)
                }
            }
        }
    }

    private func option(_ title: String, _ options: [AppContent.Estimate.Option], _ value: Binding<String>) -> some View {
        Menu {
            Picker(title, selection: value) {
                ForEach(options, id: \.id) { o in Text(o.mult > 1 ? "\(o.label)  +\(Int(((o.mult - 1) * 100).rounded()))%" : o.label).tag(o.id) }
            }
        } label: {
            HStack {
                Text(title).font(.system(size: 16, weight: .medium)).foregroundStyle(JL.text)
                Spacer(minLength: 12)
                Text(options.first { $0.id == value.wrappedValue }?.label ?? "").font(.system(size: 15)).foregroundStyle(JL.brandLight)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(JL.brandLight)
            }
            .padding(.horizontal, 18).frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .accessibilityValue(options.first { $0.id == value.wrappedValue }?.label ?? "")
    }

    // 기능 묶음 17개 — 찾으면 그 자리에 항목이 바로 나온다
    private var features: some View {
        VStack(alignment: .leading, spacing: 12) {
            JLSectionTitle(text: T.features, trailing: model.selected.isEmpty ? nil : model.text.clearAll, action: { JLTap.light(); model.clear() })
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium)).foregroundStyle(JL.faint)
                TextField("", text: $model.query, prompt: Text(model.text.searchPlaceholder).foregroundColor(JL.faint)).font(.system(size: 16)).tint(JL.brand).submitLabel(.search)
                if !model.query.isEmpty {
                    Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(JL.faint) }.accessibilityLabel(T.close)
                }
            }
            .padding(.horizontal, 16).frame(height: 50)
            .background(JL.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            let q = model.query.trimmingCharacters(in: .whitespaces).lowercased()
            if q.isEmpty {
                JLCard {
                    ForEach(model.data.categories, id: \.id) { c in
                        if c.id != model.data.categories.first?.id { JLDivider(leading: 62) }
                        let picked = model.picked(in: c)
                        JLRow(title: c.title,
                              value: picked.isEmpty ? nil : "\(model.text.selectedCount.filled(picked.count)) · \(Won.man(picked.reduce(0) { $0 + $1.price }))",
                              action: { bridge.category(c) }) {
                            Image("EstCat-\(c.id)").resizable().scaledToFit().frame(width: 26, height: 26).frame(width: 30)
                        }
                    }
                }
            } else {
                let hits = model.data.categories.compactMap { c -> (title: String, items: [AppContent.Estimate.Item])? in
                    let items = c.title.lowercased().contains(q) ? c.items : c.items.filter { $0.label.lowercased().contains(q) }
                    return items.isEmpty ? nil : (c.title, items)
                }
                if hits.isEmpty {
                    Text(T.noResult).font(.system(size: 15)).foregroundStyle(JL.soft).frame(maxWidth: .infinity).padding(.vertical, 40)
                }
                ForEach(hits, id: \.title) { hit in
                    Text(hit.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(JL.soft).padding(.horizontal, 4).padding(.top, 8)
                    ItemCard(items: hit.items, model: model)
                }
            }
        }
    }
}

/// 규모 5단계 — 누르면 항목이 통째로 바뀐다
private struct TierPicker: View {
    @ObservedObject var model: EstimateModel
    let package: AppContent.Estimate.Package

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(model.data.tiers, id: \.id) { t in
                        let on = model.tierID == t.id
                        Button {
                            JLTap.pick()
                            model.apply(package, tier: t.id)
                        } label: {
                            Text(t.label).font(.system(size: 15, weight: .semibold)).foregroundStyle(on ? Color.white : JL.soft)
                                .padding(.horizontal, 15).frame(height: 38).background(on ? JL.brand : JL.field, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 18)
            }
            HStack {
                Text(model.tier?.desc ?? "").font(.system(size: 14)).foregroundStyle(JL.soft)
                Spacer(minLength: 8)
                Text(model.text.selectedCount.filled(model.selected.count)).font(.system(size: 14)).monospacedDigit().foregroundStyle(JL.soft)
            }
            .padding(.horizontal, 18)
        }
        .padding(.vertical, 16)
    }
}

/// 아래에 붙는 합계 막대
struct TotalBar: View {
    @ObservedObject var model: EstimateModel
    var onTotal: (() -> Void)?
    let onSubmit: () -> Void
    private var amount: String { model.kind == .app ? Won.man(model.result.total) : Won.full(model.webResult.total) }

    var body: some View {
        HStack(spacing: 12) {
            Button { onTotal?() } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(T.total).font(.system(size: 13)).foregroundStyle(JL.soft)
                        if onTotal != nil { Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(JL.faint) }
                    }
                    JLMoney(text: amount, size: 22).foregroundStyle(JL.text)
                }
                .padding(.leading, 8).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(onTotal != nil)   // disabled 를 쓰면 금액 글자가 흐려진다
            .accessibilityLabel("\(T.total) \(amount)")
            Button(model.text.ctaSubmit, action: onSubmit).buttonStyle(JLButtonStyle(height: 50)).frame(width: 124)
        }
    }
}

/// 항목 고르기 카드
struct ItemCard: View {
    let items: [AppContent.Estimate.Item]
    @ObservedObject var model: EstimateModel

    var body: some View {
        JLCard {
            ForEach(items, id: \.id) { item in
                if item.id != items.first?.id { JLDivider(leading: 56) }
                let on = model.selected.contains(item.id)
                Button {
                    JLTap.pick()
                    model.toggle(item.id)
                } label: {
                    HStack(spacing: 14) {
                        JLCheck(on: on)
                        Text(item.label).font(.system(size: 16)).foregroundStyle(on ? JL.text : JL.text.opacity(0.78)).multilineTextAlignment(.leading)
                        Spacer(minLength: 10)
                        Text(Won.man(item.price)).font(.system(size: 15)).monospacedDigit().foregroundStyle(on ? JL.brandLight : JL.soft)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 14).frame(minHeight: 54)
                }
                .buttonStyle(JLRowStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

// MARK: - 기능 묶음 하나

struct CategoryView: View {
    let category: AppContent.Estimate.Category
    @ObservedObject var model: EstimateModel
    @ObservedObject var bridge: EstimateBridge

    var body: some View {
        let all = category.items.allSatisfy { model.selected.contains($0.id) }
        let current = model.data.categories.first { $0.id == category.id } ?? category
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                JLSectionTitle(text: model.text.selectedCount.filled("\(model.picked(in: current).count) / \(current.items.count)"),
                               trailing: all ? model.text.clearAll : model.text.selectAll,
                               action: { JLTap.light(); model.setAll(current, on: !all) })
                ItemCard(items: current.items, model: model)
            }
            .padding(.vertical, 12)
            .jlColumn()
        }
        .jlBottomBar { TotalBar(model: model, onTotal: bridge.summary, onSubmit: bridge.request) }
        .background(JL.background.ignoresSafeArea())
    }
}

// MARK: - 서비스 유형 고르기

struct PackageListView: View {
    @ObservedObject var model: EstimateModel
    @ObservedObject var bridge: EstimateBridge
    @State private var category = "all"
    @State private var query = ""
    @State private var prices: [String: Double] = [:]

    private var list: [AppContent.Estimate.Package] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return model.data.packages.filter { p in
            (category == "all" || p.category == category || !q.isEmpty) && (q.isEmpty || "\(p.label) \(p.sub) \(p.similar.joined(separator: " "))".lowercased().contains(q))
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium)).foregroundStyle(JL.faint)
                    TextField("", text: $query, prompt: Text(model.text.presetSearchPlaceholder).foregroundColor(JL.faint)).font(.system(size: 16)).tint(JL.brand).submitLabel(.search)
                    if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(JL.faint) }.accessibilityLabel(T.close) }
                }
                .padding(.horizontal, 16).frame(height: 50)
                .background(JL.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .jlColumn()
                if query.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(model.data.packageCategories, id: \.id) { c in
                                JLChip(title: c.label, on: category == c.id) { JLTap.pick(); withAnimation(.easeOut(duration: 0.2)) { category = c.id } }
                            }
                        }
                        .padding(.horizontal, JL.side)
                    }
                    .jlSideScroll()
                }
                if list.isEmpty {
                    Text(T.noResult).font(.system(size: 15)).foregroundStyle(JL.soft).frame(maxWidth: .infinity).padding(.vertical, 60)
                } else {
                    JLCard {
                        ForEach(list, id: \.id) { p in
                            if p.id != list.first?.id { JLDivider(leading: 76) }
                            row(p)
                        }
                    }
                    .jlColumn()
                }
            }
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(JL.background.ignoresSafeArea())
        .onAppear(perform: reprice)
    }

    private func row(_ p: AppContent.Estimate.Package) -> some View {
        let on = model.packageID == p.id
        return Button {
            JLTap.light()
            model.apply(p, tier: model.tierID ?? "basic")
            bridge.closeIfAlone()
        } label: {
            HStack(spacing: 14) {
                Image("Est\(p.icon)").resizable().scaledToFit().frame(width: 25, height: 25)
                    .frame(width: 44, height: 44).background(JL.field, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(p.label).font(.system(size: 16, weight: .semibold)).foregroundStyle(JL.text)
                    Text(p.similar.isEmpty ? p.sub : p.similar.joined(separator: " · ")).font(.system(size: 13)).foregroundStyle(JL.soft).lineLimit(1)
                }
                Spacer(minLength: 8)
                if on {
                    Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundStyle(JL.brandLight)
                } else if let price = prices[p.id] {
                    Text("\(Won.man(price))~").font(.system(size: 14)).monospacedDigit().foregroundStyle(JL.soft)
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 13)
        }
        .buttonStyle(JLRowStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// 가장 작은 규모(MVP)의 공급가 — 지금 고른 디자인·일정 기준
    private func reprice() {
        let first = model.data.tiers.first?.id ?? "mvp"
        prices = Dictionary(uniqueKeysWithValues: model.data.packages.map {
            ($0.id, EstimateMath.calc(model.data, selected: Set($0.tiers[first] ?? []), design: model.design, timeline: model.timeline).subtotal)
        })
    }
}

// MARK: - 견적 요약

struct SummaryView: View {
    @ObservedObject var model: EstimateModel
    @ObservedObject var bridge: EstimateBridge
    @State private var discount = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                if model.kind == .app { app } else { web }
                Button(model.text.printQuote) { bridge.pdf() }.buttonStyle(JLButtonStyle(look: .soft))
                Text(model.text.disclaimer).font(.system(size: 12)).lineSpacing(4).foregroundStyle(JL.faint)
            }
            .padding(.vertical, 12)
            .jlColumn()
        }
        .scrollDismissesKeyboard(.interactively)
        .jlBottomBar { TotalBar(model: model, onSubmit: bridge.request) }
        .background(JL.background.ignoresSafeArea())
        .onAppear { if model.web.discount > 0 { discount = Won.number(model.web.discount) } }
    }

    private func line(_ title: String, _ value: String, strong: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(size: 15, weight: strong ? .semibold : .regular)).foregroundStyle(strong ? JL.text : JL.soft)
            Spacer(minLength: 12)
            Text(value).font(.system(size: strong ? 18 : 15, weight: strong ? .bold : .medium)).monospacedDigit().foregroundStyle(strong ? JL.brandLight : JL.text)
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }

    private func facts(_ pairs: [(String, String)]) -> some View {
        HStack(spacing: 10) {
            ForEach(pairs, id: \.0) { p in
                VStack(alignment: .leading, spacing: 5) {
                    Text(p.0).font(.system(size: 13)).foregroundStyle(JL.soft)
                    Text(p.1).font(.system(size: 18, weight: .bold)).monospacedDigit().foregroundStyle(JL.text)
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(JL.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func team(_ list: [(role: String, mm: Double)]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            JLSectionTitle(text: T.team)
            JLCard(padding: 18) {
                let top = list.map(\.mm).max() ?? 1
                VStack(spacing: 15) {
                    ForEach(list, id: \.role) { t in
                        VStack(spacing: 7) {
                            HStack {
                                Text(t.role).font(.system(size: 15)).foregroundStyle(JL.text)
                                Spacer()
                                Text(QuoteText.mm(t.mm)).font(.system(size: 14)).monospacedDigit().foregroundStyle(JL.soft)
                            }
                            GeometryReader { g in
                                Capsule().fill(JL.field).overlay(alignment: .leading) { Capsule().fill(JL.brand).frame(width: max(6, g.size.width * t.mm / top)) }
                            }
                            .frame(height: 6)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    // 앱 견적
    @ViewBuilder private var app: some View {
        let r = model.result, t = model.text
        JLCard(padding: 18) {
            line(t.itemsTotal, Won.man(r.baseSum))
            if r.nativeAdd > 0 { line(t.nativeAdjust, "+\(Won.man(r.nativeAdd))") }
            if r.designAdd > 0 { line(t.designAdjust, "+\(Won.man(r.designAdd))") }
            if r.timeAdd > 0 { line(t.timelineAdjust, "+\(Won.man(r.timeAdd))") }
            JLDivider(leading: 0).padding(.vertical, 6)
            line(t.supplyPrice, Won.man(r.subtotal))
            line(t.vatLine, Won.man(r.vat))
            line(T.total, Won.man(r.total), strong: true)
        }
        facts([(t.estDuration, String(format: "%.1f", r.months) + t.monthsUnit), (t.totalMM, QuoteText.mm(r.totalMM))])
        if !r.team.isEmpty { team(r.team.map { (model.data.roles[$0.id] ?? $0.id, $0.mm) }) }
        VStack(alignment: .leading, spacing: 12) {
            JLSectionTitle(text: T.selectedFeatures, trailing: t.selectedCount.filled(model.selected.count))
            if model.selected.isEmpty {
                Text(T.noSelection).font(.system(size: 15)).foregroundStyle(JL.soft).frame(maxWidth: .infinity).padding(.vertical, 30)
            }
            ForEach(model.data.categories.filter { !model.picked(in: $0).isEmpty }, id: \.id) { c in
                Text(c.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(JL.soft).padding(.horizontal, 4).padding(.top, 8)
                JLCard {
                    let items = model.picked(in: c)
                    ForEach(items, id: \.id) { i in
                        if i.id != items.first?.id { JLDivider() }
                        picked(i.label, nil, Won.man(i.price)) { model.toggle(i.id) }
                    }
                }
            }
        }
    }

    private func picked(_ title: String, _ sub: String?, _ price: String, remove: (() -> Void)?) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 15)).foregroundStyle(JL.text)
                if let sub { Text(sub).font(.system(size: 13)).foregroundStyle(JL.soft) }
            }
            Spacer(minLength: 8)
            Text(price).font(.system(size: 14)).monospacedDigit().foregroundStyle(JL.soft)
            if let remove {
                Button { JLTap.light(); withAnimation(.easeOut(duration: 0.2)) { remove() } } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(JL.faint).frame(width: 30, height: 30).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(T.s("빼기", "Remove", "外す", "移除") + " " + title)
            }
        }
        .padding(.leading, 18).padding(.trailing, remove == nil ? 18 : 8).padding(.vertical, 12)
    }

    // 홈페이지 견적
    @ViewBuilder private var web: some View {
        let r = model.webResult
        JLCard(padding: 18) {
            line(model.text.supplyPrice, Won.full(r.subtotal))
            HStack {
                Text("할인").font(.system(size: 15)).foregroundStyle(JL.soft)
                Spacer(minLength: 12)
                if r.discount > 0 { Text("−").foregroundStyle(JL.text) }
                TextField("", text: $discount, prompt: Text("0").foregroundColor(JL.faint))
                    .keyboardType(.numberPad).multilineTextAlignment(.trailing).font(.system(size: 15, weight: .medium)).monospacedDigit()
                    .foregroundStyle(JL.text).tint(JL.brand).padding(.horizontal, 12).frame(width: 130, height: 38)
                    .background(JL.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .onChange(of: discount) { new in
                        let n = Double(new.filter(\.isNumber).prefix(12)) ?? 0
                        let shown = n > 0 ? Won.number(n) : ""
                        if shown != new { discount = shown }
                        model.web.discount = n
                    }
                    .accessibilityLabel("할인 금액")
                Text("원").font(.system(size: 15)).foregroundStyle(JL.soft)
            }
            .padding(.vertical, 5)
            if model.web.discount > r.subtotal {
                Text("할인은 공급가(\(Won.full(r.subtotal)))까지만 적용됩니다").font(.system(size: 12)).foregroundStyle(Color(red: 1, green: 0.45, blue: 0.45)).frame(maxWidth: .infinity, alignment: .trailing)
            }
            line(model.text.vatLine, Won.full(r.vat))
            line(T.total, Won.full(r.total), strong: true)
        }
        facts([(model.text.estDuration, String(format: "%.1f", r.months) + model.text.monthsUnit), (model.text.totalMM, QuoteText.mm(r.totalMM))])
        if r.subtotal > 0 { team(r.team) }
        VStack(alignment: .leading, spacing: 12) {
            JLSectionTitle(text: T.selectedFeatures, trailing: model.text.selectedCount.filled(r.lines.count))
            JLCard {
                ForEach(r.lines) { l in
                    if l.id != r.lines.first?.id { JLDivider() }
                    picked(l.label, l.sub, QuoteText.price(l.label, l.price), remove: l.id == "googlemap" ? { model.web.googleMap = false } : nil)
                }
            }
        }
    }
}
