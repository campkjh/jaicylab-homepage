import SwiftUI

/// 홈페이지 견적 고르기 — 웹 '홈페이지 견적' 탭과 같은 항목·가격. 여러 언어로 제공하지 않아 글은 한국어 그대로다(웹과 같음).
struct WebQuoteView: View {
    @ObservedObject var model: EstimateModel
    private typealias Quote = AppContent.WebQuote

    var body: some View {
        let q = model.quote, state = model.web, pages = model.webResult.totalPages
        let included = state.included(q)
        ForEach(q.sections, id: \.id) { s in
            // 추가 페이지가 없으면 섹션 추가금은 뜻이 없다
            if !(s.id == "pages-dense" && state.extraPages == 0) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Image("Web-\(s.icon)").resizable().scaledToFit().frame(width: 22, height: 22).padding(.leading, 4)
                        JLSectionTitle(text: s.title, trailing: trailing(s, pages))
                    }
                    JLCard {
                        ForEach(s.choices ?? [], id: \.id) { c in
                            if c.id != s.choices?.first?.id { JLDivider(leading: 56) }
                            choice(c, s, pages, included.contains(c.id))
                        }
                        if let st = s.stepper { stepper(st) }
                    }
                }
            }
        }
    }

    private func trailing(_ s: AppContent.WebQuote.Section, _ pages: Int) -> String? {
        switch s.id {
        case "i18n": return "언어당 \(Won.full(WebQuoteState.languageUnit(pages)))"
        case "pages": return "총 \(pages)페이지"
        default: return nil
        }
    }

    private func amount(_ c: AppContent.WebQuote.Choice, _ s: AppContent.WebQuote.Section, _ pages: Int, _ free: Bool) -> String {
        if free { return T.included }
        let price = model.web.price(c, pages: pages, model.quote)
        return price == 0 ? "0원" : (s.mode == "single" ? "" : "+") + Won.full(price)
    }

    @ViewBuilder
    private func choice(_ c: AppContent.WebQuote.Choice, _ s: AppContent.WebQuote.Section, _ pages: Int, _ free: Bool) -> some View {
        let on = s.mode == "single" ? model.web.singles[s.id] == c.id : model.web.multi.contains(c.id)
        row(on: on, title: c.name, desc: c.desc, price: amount(c, s, pages, free)) {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) {
                if s.mode == "single" { model.web.pick(c.id, in: s.id, model.quote) } else { model.web.toggle(c) }
            }
        }
        if on, let children = c.children {
            ForEach(children, id: \.id) { child in
                row(on: model.web.multi.contains(child.id), title: child.name, desc: child.desc, price: "+\(Won.full(child.price))", inset: 38) { model.web.toggle(child) }
            }
        }
        if c.id == "int-navermap", !on {
            row(on: model.web.googleMap, title: "구글 지도 연동", desc: nil, price: T.included, inset: 38) { model.web.googleMap.toggle() }
        }
    }

    private func row(on: Bool, title: String, desc: String?, price: String, inset: CGFloat = 0, action: @escaping () -> Void) -> some View {
        Button {
            JLTap.pick()
            action()
        } label: {
            HStack(alignment: .top, spacing: 14) {
                JLCheck(on: on)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(title).font(.system(size: 16, weight: .medium)).foregroundStyle(JL.text)
                        Spacer(minLength: 0)
                        Text(price).font(.system(size: 15)).monospacedDigit().foregroundStyle(on ? JL.brandLight : JL.soft).fixedSize()
                    }
                    .padding(.top, 2)
                    if let desc { Text(desc).font(.system(size: 13)).lineSpacing(3).foregroundStyle(JL.soft) }
                }
                .multilineTextAlignment(.leading)
            }
            .padding(.leading, 18 + inset).padding(.trailing, 18).padding(.vertical, 14)
        }
        .buttonStyle(JLRowStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func stepper(_ st: AppContent.WebQuote.Stepper) -> some View {
        let n = model.web.quantity(st), limit = model.web.limit(st)
        func set(_ value: Int) {
            JLTap.pick()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { model.web.steppers[st.id] = min(limit, max(st.min, value)) }
        }
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(st.name).font(.system(size: 16, weight: .medium)).foregroundStyle(JL.text)
                Text((st.freeUnits.map { "\($0)\(st.unit)까지 무료 · " } ?? "") + "\(Won.full(st.unitPrice)) / \(st.unit)").font(.system(size: 13)).foregroundStyle(JL.soft)
            }
            Spacer(minLength: 8)
            HStack(spacing: 0) {
                step("minus", n > st.min) { set(n - 1) }
                Text("\(n)").font(.system(size: 18, weight: .bold)).monospacedDigit().contentTransition(.numericText()).foregroundStyle(JL.text).frame(minWidth: 34)
                step("plus", n < limit) { set(n + 1) }
            }
            .background(JL.field, in: Capsule())
        }
        .padding(18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(st.name)
        .accessibilityValue("\(n)\(st.unit)")
        .accessibilityAdjustableAction { set($0 == .increment ? n + 1 : n - 1) }
    }

    private func step(_ icon: String, _ enabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 15, weight: .bold)).foregroundStyle(enabled ? JL.text : JL.faint.opacity(0.5)).frame(width: 44, height: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
