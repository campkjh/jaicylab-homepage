import { ABOUT_CONTENT, PORTFOLIO, PORTFOLIO_CATS, type Locale } from '@/content/about'
import { PRIVACY_DOCS } from '@/content/privacy'
import { GUIDE_CARDS, GUIDE_SEARCH_ALIAS } from '@/content/guides/cards'
import type { GuideDoc } from '@/content/guides/types'
import { APPLE_DEVELOPER } from '@/content/guides/apple-developer'
import { GOOGLE_PLAY } from '@/content/guides/google-play'
import { KAKAO_DEVELOPERS } from '@/content/guides/kakao-developers'
import { NAVER_DEVELOPERS } from '@/content/guides/naver-developers'
import { TOSS_PAYMENTS } from '@/content/guides/toss-payments'
import { PORTONE } from '@/content/guides/portone'
import { CATEGORIES, DESIGNS, TIMELINES, MM_RATE, ROLE_BY_CAT, ROLE_LABEL } from '@/data/estimate-items'
import { PACKAGES, PACKAGE_CATEGORIES, PACKAGE_EXAMPLES, TIER_META, TIER_ORDER } from '@/data/packages'
import { CHINESE_LANG_IDS, CHINESE_PAIR_RATE, VAT_RATE, webQuoteSections } from '@/data/medinity'
import { ESTIMATE_CONTENT } from '@/app/[locale]/estimate/content'

// iOS 앱 고객 화면(홈·자가견적·문의·가이드·개인정보)이 그릴 내용. 글·가격은 웹과 같은 파일에서 나온다.
// 앱 안에도 한 벌 들어 있다(ios/JaicyLab/Content) — 빌드 전에 ios/update-content.sh 로 다시 받는다.

export const APP_LOCALES: Locale[] = ['ko', 'en', 'ja', 'zh']

/** 값이 들어가는 글귀(함수)는 {0} · {1} 자리표로 바꿔 보낸다. */
function plain<T extends object>(content: T): Record<string, unknown> {
  return Object.fromEntries(Object.entries(content).map(([key, value]) => [
    key,
    typeof value === 'function' ? (value as (...a: unknown[]) => string)('{0}', '{1}') : value,
  ]))
}

type AppGuide = Omit<GuideDoc, 'splineUrl' | 'overviewItems' | 'steps' | 'badge'> & {
  slug: string
  badge: string
  overviewItems: { title: string; desc: string }[]
  steps: { no: string; title: string; tag?: string; desc: string; details: string[] }[]
}

function guide(slug: string, d: Omit<GuideDoc, 'badge' | 'overviewItems' | 'steps'> & Pick<AppGuide, 'overviewItems' | 'steps'>, badge: string): AppGuide {
  return {
    slug,
    badge,
    titleTop: d.titleTop,
    titleBottom: d.titleBottom,
    description: d.description,
    primaryCta: d.primaryCta && { label: d.primaryCta.label, href: d.primaryCta.href },
    stats: d.stats,
    overviewTitle: d.overviewTitle,
    overviewDesc: d.overviewDesc,
    overviewItems: d.overviewItems.map(({ title, desc }) => ({ title, desc })),
    steps: d.steps.map(({ no, title, tag, desc, details }) => ({ no, title, tag, desc, details })),
    pitfalls: d.pitfalls,
    resources: d.resources,
  }
}

export function buildAppContent(locale: Locale) {
  const about = ABOUT_CONTENT[locale]
  const toss = TOSS_PAYMENTS[locale]
  const portone = PORTONE[locale]
  const guides: AppGuide[] = [
    guide('apple-developer', APPLE_DEVELOPER[locale], APPLE_DEVELOPER[locale].badge.text),
    guide('google-play', GOOGLE_PLAY[locale], GOOGLE_PLAY[locale].badge.text),
    guide('kakao-developers', KAKAO_DEVELOPERS[locale], KAKAO_DEVELOPERS[locale].badge.text),
    guide('naver-developers', NAVER_DEVELOPERS[locale], NAVER_DEVELOPERS[locale].badge.text),
    guide('toss-payments', { ...toss, primaryCta: { label: toss.primaryCtaLabel, href: 'https://www.tosspayments.com' } }, 'TOSS PAYMENTS'),
    guide('portone', { ...portone, primaryCta: { label: portone.primaryCtaLabel, href: 'https://admin.portone.io' } }, portone.badgeText),
  ]
  const text = ESTIMATE_CONTENT[locale]
  return {
    version: 1,
    locale,
    about: {
      ...plain(about),
      portfolio: PORTFOLIO.map(p => ({ name: p.name, image: p.img, category: PORTFOLIO_CATS[locale][p.cat] })),
    },
    privacy: PRIVACY_DOCS[locale],
    guideGroups: GUIDE_CARDS[locale].map(g => ({
      label: g.label,
      items: g.items.map(i => ({
        slug: i.href.replace('/guides/', ''),
        category: i.category,
        title: i.title,
        desc: i.desc,
        meta: i.meta,
        image: i.preview ?? null,
        keywords: GUIDE_SEARCH_ALIAS[i.href] ?? '',
      })),
    })),
    guides,
    estimate: {
      text: plain(text),
      categories: CATEGORIES.map(c => ({
        id: c.id,
        title: text.categoryTitles[c.id]?.title ?? c.title,
        items: c.items.map(i => ({ id: i.id, label: i.label, price: i.price })),
      })),
      designs: DESIGNS.map(d => ({ id: d.id, label: text.designs[d.id as keyof typeof text.designs] ?? d.label, base: d.label, mult: d.mult })),
      timelines: TIMELINES.map(d => ({ id: d.id, label: text.timelines[d.id as keyof typeof text.timelines] ?? d.label, base: d.label, mult: d.mult })),
      manMonthRate: MM_RATE,
      rolesByCategory: ROLE_BY_CAT,
      roles: { ...ROLE_LABEL, ...text.roleLabels },
      tiers: TIER_ORDER.map(id => ({ id, label: TIER_META[id].label, desc: TIER_META[id].desc })),
      packageCategories: PACKAGE_CATEGORIES,
      packages: PACKAGES.map(p => ({
        id: p.id, label: p.label, sub: p.sub, category: p.category, icon: p.iconKey, tiers: p.tiers,
        similar: (PACKAGE_EXAMPLES[p.id] ?? []).map(e => e.name),
      })),
    },
    webQuote: {
      sections: webQuoteSections(),
      vatRate: VAT_RATE,
      chinesePair: [...CHINESE_LANG_IDS],
      chinesePairRate: CHINESE_PAIR_RATE,
    },
  }
}

export type AppContent = ReturnType<typeof buildAppContent>
