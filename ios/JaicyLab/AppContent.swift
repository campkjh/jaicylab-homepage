import Combine
import Foundation

/// 고객 화면(홈·자가견적·문의·가이드·개인정보)이 그리는 내용. 글·가격은 웹과 같은 파일에서 나온다(/api/app/content).
struct AppContent: Decodable {
    let version: Int
    let locale: String
    let about: About
    let privacy: PrivacyDoc
    let guideGroups: [GuideGroup]
    let guides: [Guide]
    let estimate: Estimate
    let webQuote: WebQuote

    struct About: Decodable {
        let extraSelfEstimate, extraGuides, ctaInquiry: String
        let heroKicker, heroTitle1, heroTitle2, heroDesc1, heroDesc2, heroCta1, heroCta2: String
        let aboutKicker, aboutTitle, aboutDesc: String
        let ourTrackTitle1, ourTrackTitle2, statLaunched, statUsers, statUptime, statIssue: String
        let value1Title, value1Desc, value2Title, value2Desc, value3Title, value3Desc: String
        let techKicker, techTitle, techDesc: String
        let servicesKicker, servicesTitle1, servicesTitle2: String
        let service1Title, service1Desc, service2Title, service2Desc: String
        let service3Title, service3Desc, service4Title, service4Desc: String
        let processKicker, processTitle: String
        let step1Items, step2Items, step3Items, step4Items: [String]
        let visionKicker, visionTitle1, visionTitle2: String
        let visionPairs: [VisionPair]
        let resPrivacy, resTerms: String
        let contactTitle, contactDesc1, contactDesc2, contactAddress: String
        let formCompany, formName, formPhone, formEmail, formMessage, formSubmit, formSending: String
        let formRequired, formSuccess, formFail, formCompanyLabel: String
        let footerCopy: String
        let termsTitle, termsEffective: String
        let termsArticles: [TermsArticle]
        let nav: [String: String]
        let portfolio: [Portfolio]
    }

    struct VisionPair: Decodable { let before, after: String }
    struct TermsArticle: Decodable { let h, b: String }
    struct Portfolio: Decodable, Hashable { let name, image, category: String }

    struct PrivacyDoc: Decodable {
        struct Article: Decodable { let h: String; let b: [String] }
        let title, intro, effective: String
        let articles: [Article]
    }

    struct GuideGroup: Decodable { let label: String; let items: [GuideCard] }
    struct GuideCard: Decodable, Hashable {
        let slug, category, title, desc, meta, keywords: String
    }

    struct Guide: Decodable {
        struct Cta: Decodable { let label, href: String }
        struct Stat: Decodable, Hashable { let label, value: String }
        struct Note: Decodable, Hashable { let title, desc: String }
        struct Step: Decodable, Hashable { let no, title: String; let tag: String?; let desc: String; let details: [String] }
        struct Resource: Decodable, Hashable { let title, desc, href: String }
        let slug, badge, titleTop, titleBottom, description: String
        let primaryCta: Cta?
        let stats: [Stat]?
        let overviewTitle, overviewDesc: String?
        let overviewItems: [Note]
        let steps: [Step]
        let pitfalls: [Note]?
        let resources: [Resource]?
    }

    struct Estimate: Decodable {
        struct Item: Decodable, Hashable { let id, label: String; let price: Double }
        struct Category: Decodable, Hashable { let id, title: String; let items: [Item] }
        /// label = 고른 언어, base = 한국어(서버 문의 메일에 쓰는 이름)
        struct Option: Decodable, Hashable { let id, label, base: String; let mult: Double }
        struct Tier: Decodable, Hashable { let id, label, desc: String }
        struct PackageCategory: Decodable, Hashable { let id, label: String }
        struct Package: Decodable, Hashable {
            let id, label, sub, category, icon: String
            let tiers: [String: [String]]
            let similar: [String]
        }
        struct Text: Decodable {
            let heroTitle, packageCountTitle, resetSelection, avgDevPeriod, avgPriceLabel, selectedCount: String
            let presetSearchPlaceholder, ctaSubmit, tabApp, tabWeb, printQuote, quoteDocTitle, monthsSuffix, manwonSuffix: String
            let similarService, includedItems: String
            let toastNeedContact, toastBadEmail, toastNeedConsent, toastNeedItem, toastNeedItemFirst: String
            let toastSendFailed, toastQuickOk, toastAiOk, toastAiTemplateOk, toastAiFail: String
            let devModeLabel, devModeBothNative, devModeSingleNative, devModeCross, designLevel, timeline: String
            let searchPlaceholder, selectAll, clearAll: String
            let supplyPrice, itemsTotal, nativeAdjust, designAdjust, timelineAdjust, vatLine, vatIncludedFinal: String
            let totalMM, estDuration, monthsUnit, mmFootnote, disclaimer: String
            let quickPhone, quickPhonePh, quickEmail, quickEmailPh, requestNote, aiDraftLabel, aiDraftWriting: String
            let quickSending, quickConsent: String
        }
        let text: Text
        let categories: [Category]
        let designs, timelines: [Option]
        let manMonthRate: Double
        let rolesByCategory: [String: [String]]
        let roles: [String: String]
        let tiers: [Tier]
        let packageCategories: [PackageCategory]
        let packages: [Package]
    }

    struct WebQuote: Decodable {
        struct Choice: Decodable, Hashable {
            let id, name: String
            let desc: String?
            let price: Double
            let perPage: Double?
            let pages: Int?
            let perLang: Bool?
            let children: [Choice]?
            let includes: [String]?
        }
        struct Stepper: Decodable, Hashable {
            let id, name, unit: String
            let unitPrice: Double
            let min, max: Int
            let `default`: Int
            let freeUnits: Int?
        }
        struct Section: Decodable, Hashable {
            let id, title, icon, mode: String
            let choices: [Choice]?
            let stepper: Stepper?
        }
        let sections: [Section]
        let vatRate: Double
        let chinesePair: [String]
        let chinesePairRate: Double
    }
}

extension String {
    /// 서버가 보낸 자리표 글귀("{0}개") 채우기
    func filled(_ values: Any...) -> String {
        values.enumerated().reduce(self) { $0.replacingOccurrences(of: "{\($1.offset)}", with: "\($1.element)") }
    }
}

/// 내용 보관소: 켜자마자 기기에 있는 것(지난번 받은 것 → 앱에 든 것)으로 그리고, 뒤에서 서버 것으로 바꾼다.
@MainActor
final class AppContentStore: ObservableObject {
    static let shared = AppContentStore()

    @Published private(set) var content: AppContent
    private var loadedAt: Date?
    private var loading = false

    private init() { content = Self.local(Site.locale) }

    /// 언어 바꾸기 — 화면은 바로 바뀌고, 새 내용은 뒤에서 받는다
    func setLocale(_ code: String) {
        guard code != Site.locale else { return }
        Site.locale = code
        content = Self.local(code)
        loadedAt = nil
        refresh()
    }

    /// 앱이 앞으로 올 때마다 부르되 10분에 한 번만 받는다
    func refresh() {
        if let loadedAt, Date().timeIntervalSince(loadedAt) < 600 { return }
        guard !loading else { return }
        loading = true
        let locale = Site.locale
        Task {
            defer { loading = false }
            guard let (data, response) = try? await URLSession.shared.data(from: Site.url("/api/app/content?locale=\(locale)", localized: false)),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let fresh = try? JSONDecoder().decode(AppContent.self, from: data), fresh.locale == locale else { return }
            if Site.locale == locale {
                loadedAt = Date()
                if data != (try? Data(contentsOf: Self.cacheURL(locale))) { content = fresh }
            }
            try? data.write(to: Self.cacheURL(locale), options: .atomic)
        }
    }

    private static func cacheURL(_ locale: String) -> URL {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("content-\(build)-\(locale).json")
    }

    private static func local(_ locale: String) -> AppContent {
        if let data = try? Data(contentsOf: cacheURL(locale)), let saved = try? JSONDecoder().decode(AppContent.self, from: data) { return saved }
        let bundled = Bundle.main.url(forResource: "content-\(locale)", withExtension: "json", subdirectory: "Content")
            ?? Bundle.main.url(forResource: "content-ko", withExtension: "json", subdirectory: "Content")!
        // 앱에 든 파일은 빌드할 때 같이 확인된다 — 못 읽으면 만들 때의 잘못
        do { return try JSONDecoder().decode(AppContent.self, from: Data(contentsOf: bundled)) }
        catch { fatalError("앱에 든 내용 파일을 읽지 못함: \(error)") }
    }
}

/// 앱에만 있는 짧은 말(웹 내용에 없는 것) — 4개 언어
enum T {
    static func s(_ ko: String, _ en: String, _ ja: String, _ zh: String) -> String {
        switch Site.locale {
        case "en": return en
        case "ja": return ja
        case "zh": return zh
        default: return ko
        }
    }

    static var home: String { s("홈", "Home", "ホーム", "首页") }
    static var estimate: String { s("자가견적", "Estimate", "見積もり", "报价") }
    static var gov: String { s("정부지원", "Grants", "政府支援", "政府扶持") }
    static var contact: String { s("문의", "Contact", "お問い合わせ", "联系") }
    static var my: String { s("마이", "My", "マイ", "我的") }
    static var language: String { s("언어", "Language", "言語", "语言") }
    static var close: String { s("닫기", "Close", "閉じる", "关闭") }
    static var package: String { s("서비스 유형", "Service type", "サービスの種類", "服务类型") }
    static var pickPackage: String { s("유형 고르기", "Choose a type", "種類を選ぶ", "选择类型") }
    static var custom: String { s("직접 고른 구성", "Custom selection", "カスタム構成", "自选组合") }
    static var tier: String { s("규모", "Scale", "規模", "规模") }
    static var conditions: String { s("조건", "Conditions", "条件", "条件") }
    static var features: String { s("기능", "Features", "機能", "功能") }
    static var summary: String { s("견적 요약", "Quote summary", "見積もり概要", "报价摘要") }
    static var total: String { s("합계 (VAT 포함)", "Total (incl. VAT)", "合計(VAT込み)", "合计(含增值税)") }
    static var team: String { s("투입 인원", "Team", "投入人員", "投入人员") }
    static var selectedFeatures: String { s("고른 기능", "Selected features", "選んだ機能", "已选功能") }
    static var details: String { s("내역 보기", "Details", "内訳を見る", "查看明细") }
    static var sendQuote: String { s("견적 요청", "Request a quote", "見積もり依頼", "请求报价") }
    static var noResult: String { s("검색 결과가 없어요", "No results", "検索結果がありません", "没有搜索结果") }
    static var call: String { s("전화", "Call", "電話", "电话") }
    static var mail: String { s("이메일", "Email", "メール", "邮箱") }
    static var address: String { s("주소", "Address", "住所", "地址") }
    static var copied: String { s("복사했어요", "Copied", "コピーしました", "已复制") }
    static var steps: String { s("단계별 가이드", "Step by step", "ステップ別ガイド", "分步指南") }
    static var pitfalls: String { s("자주 막히는 부분", "Common blockers", "詰まりやすいポイント", "常见卡点") }
    static var links: String { s("공식 링크", "Official links", "公式リンク", "官方链接") }
    static var checklist: String { s("시작 전 체크", "Before you start", "開始前チェック", "开始前检查") }
    static var askUs: String { s("대행 문의하기", "Ask us to handle it", "代行を依頼する", "委托代办") }
    static var included: String { s("포함", "Included", "込み", "包含") }
    static var noSelection: String { s("고른 항목이 없어요", "Nothing selected", "選択なし", "未选择") }
}
