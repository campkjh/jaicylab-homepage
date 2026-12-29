// 가이드 목록 — 웹 /guides 와 iOS 앱(/api/app/content)이 같이 쓴다.
import type { Locale } from './types'

export type GuideCard = {
  href: string
  icon: string
  iconBg?: string
  preview?: string
  category: string
  title: string
  desc: string
  meta: string
  accent: string
}

export type GuideGroup = { label: string; items: GuideCard[] }

const CARDS_KO: GuideGroup[] = [
  { label: '앱 스토어 · 개발자 계정', items: [
    { href: '/guides/apple-developer', icon: 'apple', iconBg: '#000000', preview: '/videoframe_65606-1-832x468.jpg', category: 'APPLE', title: 'Apple Developer 계정', desc: 'iOS 앱 출시에 필수. 개인/법인 선택부터 DUNS, 연회비 $99 결제, App Store Connect 셋업까지.', meta: '$99/년 · 1–7일 심사', accent: '' },
    { href: '/guides/google-play', icon: 'play', iconBg: '#ffffff', preview: '/148e7bca11442f664e89e844d628c247.jpg', category: 'GOOGLE PLAY', title: 'Google Play Console', desc: 'Android 앱 등록. $25 일회성 등록비, 신원 확인, Closed Testing 14일 규정까지.', meta: '$25 (1회) · 1–3일 심사', accent: '' },
  ]},
  { label: '소셜 로그인 · 국내 오픈 API', items: [
    { href: '/guides/kakao-developers', icon: 'kakao', iconBg: '#FFCA2C', preview: '/f4ee65f8331b2f59809a66f17f4f6f83.gif', category: 'KAKAO', title: 'Kakao Developers', desc: '카카오 로그인·지도·공유하기·알림톡. 앱 등록, 키 해시, 동의 항목 심사까지.', meta: '무료 · 일부 항목 심사 필요', accent: '' },
    { href: '/guides/naver-developers', icon: 'naverdev', iconBg: '#00E261', preview: '/8f53dc8db08bf3d52825846e9825cf9d.jpg', category: 'NAVER', title: 'Naver Developers', desc: '네이버 로그인·검색·Papago 번역. Client ID/Secret 발급, Callback URL 설정.', meta: '무료 · 즉시 발급', accent: '' },
  ]},
  { label: '결제 · PG', items: [
    { href: '/guides/toss-payments', icon: 'toss', preview: '/tds-kv-text-hero.png', category: 'TOSS PAYMENTS', title: '토스페이먼츠 가맹점', desc: 'PG 연동. 테스트 키 → 가맹점 계약 → 실서비스 키 → 웹훅·정산 자동화.', meta: '2–5일 심사 · 수수료 2.5~3.5%', accent: '' },
    { href: '/guides/portone', icon: 'portone', preview: '/cb.png', category: 'PORTONE', title: '포트원 (구 아임포트)', desc: '여러 PG를 하나의 API로. V2 채널 등록, 결제 검증, 웹훅 서명까지.', meta: '포트원 무료 · PG 수수료만', accent: '' },
  ]},
]

const CARDS_EN: GuideGroup[] = [
  { label: 'App Stores & Developer Accounts', items: [
    { href: '/guides/apple-developer', icon: 'apple', iconBg: '#000000', preview: '/videoframe_65606-1-832x468.jpg', category: 'APPLE', title: 'Apple Developer Account', desc: 'Required for iOS release. Individual vs. organization, DUNS, $99 annual fee, App Store Connect setup.', meta: '$99/year · 1–7 day review', accent: '' },
    { href: '/guides/google-play', icon: 'play', iconBg: '#ffffff', preview: '/148e7bca11442f664e89e844d628c247.jpg', category: 'GOOGLE PLAY', title: 'Google Play Console', desc: 'Android app registration. $25 one-time fee, identity verification, 14-day Closed Testing rule.', meta: '$25 (once) · 1–3 day review', accent: '' },
  ]},
  { label: 'Social Login & Korean Open APIs', items: [
    { href: '/guides/kakao-developers', icon: 'kakao', iconBg: '#FFCA2C', preview: '/f4ee65f8331b2f59809a66f17f4f6f83.gif', category: 'KAKAO', title: 'Kakao Developers', desc: 'Kakao Login, Maps, Share, AlimTalk. App registration, key hash, consent-item review.', meta: 'Free · some items reviewed', accent: '' },
    { href: '/guides/naver-developers', icon: 'naverdev', iconBg: '#00E261', preview: '/8f53dc8db08bf3d52825846e9825cf9d.jpg', category: 'NAVER', title: 'Naver Developers', desc: 'Naver Login, Search, Papago Translate. Client ID/Secret issuance, callback URL setup.', meta: 'Free · instant issuance', accent: '' },
  ]},
  { label: 'Payments & PG', items: [
    { href: '/guides/toss-payments', icon: 'toss', preview: '/tds-kv-text-hero.png', category: 'TOSS PAYMENTS', title: 'Toss Payments Merchant', desc: 'PG integration: test keys → merchant contract → live keys → webhook & settlement automation.', meta: '2–5 day review · 2.5–3.5% fee', accent: '' },
    { href: '/guides/portone', icon: 'portone', preview: '/cb.png', category: 'PORTONE', title: 'PortOne (formerly Iamport)', desc: 'Multiple PGs behind one API. V2 channel registration, payment verification, webhook signatures.', meta: 'PortOne free · PG fees only', accent: '' },
  ]},
]

const CARDS_JA: GuideGroup[] = [
  { label: 'アプリストア・開発者アカウント', items: [
    { href: '/guides/apple-developer', icon: 'apple', iconBg: '#000000', preview: '/videoframe_65606-1-832x468.jpg', category: 'APPLE', title: 'Apple Developerアカウント', desc: 'iOSアプリ公開に必須。個人/法人の選択、DUNS、年会費$99、App Store Connectのセットアップまで。', meta: '$99/年 · 1〜7日審査', accent: '' },
    { href: '/guides/google-play', icon: 'play', iconBg: '#ffffff', preview: '/148e7bca11442f664e89e844d628c247.jpg', category: 'GOOGLE PLAY', title: 'Google Play Console', desc: 'Androidアプリ登録。$25一回払い、本人確認、Closed Testing 14日ルールまで。', meta: '$25(1回) · 1〜3日審査', accent: '' },
  ]},
  { label: 'ソーシャルログイン・韓国オープンAPI', items: [
    { href: '/guides/kakao-developers', icon: 'kakao', iconBg: '#FFCA2C', preview: '/f4ee65f8331b2f59809a66f17f4f6f83.gif', category: 'KAKAO', title: 'Kakao Developers', desc: 'Kakaoログイン・地図・シェア・アラームトーク。アプリ登録、キーハッシュ、同意項目の審査まで。', meta: '無料 · 一部審査あり', accent: '' },
    { href: '/guides/naver-developers', icon: 'naverdev', iconBg: '#00E261', preview: '/8f53dc8db08bf3d52825846e9825cf9d.jpg', category: 'NAVER', title: 'Naver Developers', desc: 'Naverログイン・検索・Papago翻訳。Client ID/Secret発行、Callback URL設定。', meta: '無料 · 即時発行', accent: '' },
  ]},
  { label: '決済・PG', items: [
    { href: '/guides/toss-payments', icon: 'toss', preview: '/tds-kv-text-hero.png', category: 'TOSS PAYMENTS', title: 'トスペイメンツ加盟店', desc: 'PG連携。テストキー → 加盟店契約 → 本番キー → Webhook・精算の自動化。', meta: '2〜5日審査 · 手数料2.5〜3.5%', accent: '' },
    { href: '/guides/portone', icon: 'portone', preview: '/cb.png', category: 'PORTONE', title: 'PortOne(旧Iamport)', desc: '複数のPGを1つのAPIで。V2チャンネル登録、決済検証、Webhook署名まで。', meta: 'PortOne無料 · PG手数料のみ', accent: '' },
  ]},
]

const CARDS_ZH: GuideGroup[] = [
  { label: '应用商店 · 开发者账号', items: [
    { href: '/guides/apple-developer', icon: 'apple', iconBg: '#000000', preview: '/videoframe_65606-1-832x468.jpg', category: 'APPLE', title: 'Apple Developer 账号', desc: 'iOS 上架必备。个人/公司选择、DUNS、$99 年费、App Store Connect 配置。', meta: '$99/年 · 1–7 天审核', accent: '' },
    { href: '/guides/google-play', icon: 'play', iconBg: '#ffffff', preview: '/148e7bca11442f664e89e844d628c247.jpg', category: 'GOOGLE PLAY', title: 'Google Play Console', desc: 'Android 应用注册。$25 一次性费用、身份验证、Closed Testing 14 天规则。', meta: '$25(一次性) · 1–3 天审核', accent: '' },
  ]},
  { label: '社交登录 · 韩国开放 API', items: [
    { href: '/guides/kakao-developers', icon: 'kakao', iconBg: '#FFCA2C', preview: '/f4ee65f8331b2f59809a66f17f4f6f83.gif', category: 'KAKAO', title: 'Kakao Developers', desc: 'Kakao 登录、地图、分享、AlimTalk。应用注册、Key Hash、同意项审核。', meta: '免费 · 部分审核', accent: '' },
    { href: '/guides/naver-developers', icon: 'naverdev', iconBg: '#00E261', preview: '/8f53dc8db08bf3d52825846e9825cf9d.jpg', category: 'NAVER', title: 'Naver Developers', desc: 'Naver 登录、搜索、Papago 翻译。Client ID/Secret 申请、回调 URL 设置。', meta: '免费 · 即时发放', accent: '' },
  ]},
  { label: '支付 · PG', items: [
    { href: '/guides/toss-payments', icon: 'toss', preview: '/tds-kv-text-hero.png', category: 'TOSS PAYMENTS', title: 'Toss Payments 商户', desc: 'PG 对接:测试密钥 → 商户签约 → 生产密钥 → Webhook 与清算自动化。', meta: '2–5 天审核 · 费率 2.5~3.5%', accent: '' },
    { href: '/guides/portone', icon: 'portone', preview: '/cb.png', category: 'PORTONE', title: 'PortOne(原 Iamport)', desc: '多家 PG 统一到一个 API。V2 Channel 注册、支付校验、Webhook 签名。', meta: 'PortOne 免费 · 仅 PG 费率', accent: '' },
  ]},
]

export const GUIDE_CARDS: Record<Locale, GuideGroup[]> = { ko: CARDS_KO, en: CARDS_EN, ja: CARDS_JA, zh: CARDS_ZH }

/** 가이드 검색 별칭 — 한글/영문 어느 쪽으로 검색해도 걸리도록 href 기준으로 키워드를 더한다. */
export const GUIDE_SEARCH_ALIAS: Record<string, string> = {
  '/guides/apple-developer': '애플 애플개발자 아이폰 아이오에스 앱스토어 앱 스토어 apple ios iphone appstore app store developer 개발자계정',
  '/guides/google-play': '구글 구글플레이 안드로이드 플레이스토어 플레이 콘솔 google play android playstore console 개발자계정',
  '/guides/kakao-developers': '카카오 카톡 카카오톡 카카오로그인 카카오지도 알림톡 kakao kakaotalk 소셜로그인 로그인',
  '/guides/naver-developers': '네이버 네이버로그인 네이버검색 파파고 naver papago 소셜로그인 로그인 오픈api',
  '/guides/toss-payments': '토스 토스페이먼츠 토스결제 결제 피지 가맹점 toss tosspayments payment pg',
  '/guides/portone': '포트원 아임포트 결제 피지 pg portone iamport payment 결제연동',
}
