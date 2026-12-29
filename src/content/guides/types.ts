export type Locale = 'ko' | 'en' | 'ja' | 'zh'

/** 가이드 한 편. icon 은 화면마다 가진 아이콘 이름(웹: ICONS 표). */
export type GuideDoc = {
  badge: { text: string }
  titleTop: string
  titleBottom: string
  description: string
  primaryCta?: { label: string; href: string; external?: boolean }
  stats?: { label: string; value: string }[]
  splineUrl?: string
  overviewTitle?: string
  overviewDesc?: string
  overviewItems: { icon: string; title: string; desc: string }[]
  stepsLabel?: string
  stepsTitle?: string
  steps: { no: string; title: string; tag?: string; icon: string; desc: string; details: string[] }[]
  pitfalls?: { title: string; desc: string }[]
  resources?: { title: string; desc: string; href: string }[]
  ctaTitle?: string
  ctaDesc?: string
}
