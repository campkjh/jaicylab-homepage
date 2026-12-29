import SwiftUI
import UIKit

/// 문의 탭(네이티브) — 웹 홈의 '프로젝트 문의' 양식과 같은 곳(/api/inquiry)으로 보낸다.
final class InquiryViewController: CustomerViewController<InquiryView> {
    init() { super.init(title: T.contact, large: true, InquiryView()) }

    @available(*, unavailable)
    @MainActor required dynamic init?(coder: NSCoder) { fatalError() }
}

struct InquiryView: View {
    @ObservedObject private var store = AppContentStore.shared
    @State private var company = ""
    @State private var name = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var message = ""
    @State private var sending = false
    private var c: AppContent.About { store.content.about }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                VStack(spacing: 10) {
                    JLTextField(placeholder: c.formCompany, text: $company, content: .organizationName)
                    JLTextField(placeholder: c.formName, text: $name, content: .name)
                    JLTextField(placeholder: c.formPhone, text: $phone, keyboard: .phonePad, content: .telephoneNumber)
                    JLTextField(placeholder: c.formEmail, text: $email, keyboard: .emailAddress, content: .emailAddress)
                    JLTextField(placeholder: c.formMessage, text: $message, multiline: true)
                    Button(sending ? c.formSending : c.formSubmit) { send() }
                        .buttonStyle(JLButtonStyle()).disabled(sending).padding(.top, 6)
                }
                JLCard {
                    info("envelope", T.mail, "jaicylab2009@gmail.com", "mailto:jaicylab2009@gmail.com")
                    JLDivider(leading: 62)
                    info("phone", T.call, "+82-10-9433-5674", "tel:+821094335674")
                    JLDivider(leading: 62)
                    info("mappin.and.ellipse", T.address, c.contactAddress, nil)
                }
            }
            .padding(.top, 8).padding(.bottom, 32)
            .jlColumn()
        }
        .scrollDismissesKeyboard(.interactively)
        .background(JL.background.ignoresSafeArea())
        .onAppear(perform: prefill)
        .onReceive(NotificationCenter.default.publisher(for: .jlAuthChanged)) { _ in prefill() }
    }

    private func info(_ icon: String, _ title: String, _ value: String, _ link: String?) -> some View {
        JLRow(title: value, sub: title, action: {
            let url = link.flatMap(URL.init(string:)) ?? {
                var maps = URLComponents(string: "https://maps.apple.com/")!
                maps.queryItems = [URLQueryItem(name: "q", value: value)]
                return maps.url
            }()
            guard let url else { return }
            // 메일 앱이 없거나 전화가 안 되는 기기면 대신 복사
            UIApplication.shared.open(url) { opened in
                guard !opened else { return }
                UIPasteboard.general.string = value
                OLToast.show(T.copied, kind: .success)
            }
        }) { Image(systemName: icon).font(.system(size: 18)).foregroundStyle(JL.text).frame(width: 30) }
        .contextMenu {
            Button { UIPasteboard.general.string = value; OLToast.show(T.copied, kind: .success) } label: { Label(T.s("복사", "Copy", "コピー", "复制"), systemImage: "doc.on.doc") }
        }
    }

    /// 로그인했으면 빈 칸만 채워 둔다
    private func prefill() {
        guard let m = AuthManager.shared.member else { return }
        if name.isEmpty, let v = m.name { name = v }
        if email.isEmpty, let v = m.email { email = v }
    }

    private func send() {
        let trimmed = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !trimmed(name).isEmpty, !trimmed(phone).isEmpty, !trimmed(message).isEmpty else { OLToast.show(c.formRequired, kind: .error); return }
        if !trimmed(email).isEmpty, !Contact.isEmail(trimmed(email)) { OLToast.show(store.content.estimate.text.toastBadEmail, kind: .error); return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        sending = true
        Task {
            defer { sending = false }
            do {
                let memo = (trimmed(company).isEmpty ? "" : "\(c.formCompanyLabel): \(trimmed(company))\n") + trimmed(message)
                let _: API.OK = try await API.request("/api/inquiry", method: "POST", json: ["name": trimmed(name), "phone": trimmed(phone), "email": trimmed(email), "memo": memo])
                OLToast.show(c.formSuccess, kind: .success)
                company = ""; message = ""
            } catch {
                OLToast.show((error as? LocalizedError)?.errorDescription ?? c.formFail, kind: .error)
            }
        }
    }
}

enum Contact {
    static func isEmail(_ s: String) -> Bool { s.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) != nil }
}

/// 견적 요청 — 고른 구성과 금액을 그대로 붙여 보낸다. 견적서는 적은 이메일로도 간다.
struct QuoteRequestView: View {
    @ObservedObject var model: EstimateModel
    @ObservedObject var bridge: EstimateBridge
    @State private var sending = false
    @State private var drafting = false
    private var t: AppContent.Estimate.Text { model.text }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                JLCard(padding: 18) {
                    Text(headline).font(.system(size: 15)).foregroundStyle(JL.soft)
                    JLMoney(text: model.kind == .app ? Won.man(model.result.total) : Won.full(model.webResult.total), size: 28).foregroundStyle(JL.text).padding(.top, 4)
                }
                VStack(spacing: 10) {
                    JLTextField(placeholder: "\(t.quickPhone)  \(t.quickPhonePh)", text: $model.phone, keyboard: .phonePad, content: .telephoneNumber)
                    JLTextField(placeholder: "\(t.quickEmail)  \(t.quickEmailPh)", text: $model.email, keyboard: .emailAddress, content: .emailAddress)
                    JLTextField(placeholder: t.requestNote, text: $model.memo, multiline: true)
                        .overlay(alignment: .bottomTrailing) {
                            Button { draft() } label: {
                                HStack(spacing: 6) {
                                    if drafting { ProgressView().controlSize(.small).tint(.white) } else { Image(systemName: "sparkles").font(.system(size: 13, weight: .semibold)) }
                                    Text(drafting ? t.aiDraftWriting : t.aiDraftLabel).font(.system(size: 14, weight: .semibold))
                                }
                                .foregroundStyle(JL.brandLight).padding(.horizontal, 12).frame(height: 34)
                                .background(Color(red: 0x24 / 255, green: 0x34 / 255, blue: 0x50 / 255), in: Capsule())
                            }
                            .buttonStyle(.plain).disabled(drafting).padding(10)
                        }
                }
                Button { JLTap.pick(); model.agreed.toggle() } label: {
                    HStack(spacing: 12) {
                        JLCheck(on: model.agreed)
                        Text(t.quickConsent).font(.system(size: 15)).foregroundStyle(JL.text).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.agreed ? .isSelected : [])
                Button(sending ? t.quickSending : t.ctaSubmit) { send() }.buttonStyle(JLButtonStyle()).disabled(sending)
            }
            .padding(.vertical, 12)
            .jlColumn()
        }
        .scrollDismissesKeyboard(.interactively)
        .background(JL.background.ignoresSafeArea())
        .onAppear { if model.email.isEmpty, let mail = AuthManager.shared.member?.email { model.email = mail } }
    }

    private var headline: String {
        if model.kind == .web { return "\(t.tabWeb) · \(t.selectedCount.filled(model.webResult.lines.count))" }
        let name = model.package.map { [$0.label, model.tier?.label].compactMap { $0 }.joined(separator: " · ") } ?? T.custom
        return "\(name) · \(t.selectedCount.filled(model.selected.count))"
    }

    private func draft() {
        guard !model.isEmpty else { OLToast.show(t.toastNeedItemFirst, kind: .error); return }
        drafting = true
        Task {
            defer { drafting = false }
            do { OLToast.show(try await model.draft() ? t.toastAiOk : t.toastAiTemplateOk, kind: .success) } catch { OLToast.show(t.toastAiFail, kind: .error) }
        }
    }

    private func send() {
        let mail = model.email.trimmingCharacters(in: .whitespaces)
        guard !model.phone.trimmingCharacters(in: .whitespaces).isEmpty, !mail.isEmpty else { OLToast.show(t.toastNeedContact, kind: .error); return }
        guard Contact.isEmail(mail) else { OLToast.show(t.toastBadEmail, kind: .error); return }
        guard model.agreed else { OLToast.show(t.toastNeedConsent, kind: .error); return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        sending = true
        Task {
            defer { sending = false }
            do {
                try await model.send()
                OLToast.show(t.toastQuickOk, kind: .success)
                bridge.requestSent()
            } catch {
                OLToast.show((error as? LocalizedError)?.errorDescription ?? t.toastSendFailed, kind: .error)
            }
        }
    }
}
