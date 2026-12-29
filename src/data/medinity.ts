// 메디니티(치과 홈페이지 의뢰) 전용 견적 카탈로그.
// 가격은 원(KRW) 단위의 임시값이며, 여기 숫자만 고치면 견적 페이지에 바로 반영된다.

export type MedinityChoice = {
  id: string
  name: string
  desc?: string
  price: number
  /** 페이지당 단가(커스텀 모션 등). 지정되면 price 대신 (perPage × 총 페이지 수)로 계산한다. */
  perPage?: number
  /** 이 기본 패키지가 포함하는 페이지 수 (총 페이지 수 계산에 쓰인다) */
  pages?: number
  /** 다국어(언어 추가) 옵션 표식. price 대신 총 페이지 수 구간별 languageUnitPrice() 로 언어당 과금한다. */
  perLang?: boolean
  /** 부모 옵션이 켜졌을 때만 고를 수 있는 하위 옵션 (예: 예약 알림 개발 → 알림 채널) */
  children?: MedinityChoice[]
  /** 이 옵션을 고르면 무료로 기본 포함되는 다른 옵션 id */
  includes?: string[]
}

export type MedinityStepper = {
  id: string
  name: string
  desc?: string
  unitPrice: number
  unit: string
  min: number
  max: number
  default: number
  /** 이 수량까지는 무료. 초과분만 unitPrice 로 과금한다. (예: 수정 3회까지 무료) */
  freeUnits?: number
}

export type MedinitySection = {
  id: string
  title: string
  desc?: string
  /** 인라인 아이콘 키 (MedinityQuoteBuilder 의 ICONS 와 매칭) */
  icon: string
  mode: 'single' | 'multi' | 'stepper'
  /** single 에서만: 반드시 하나 선택. 기본값은 choices[0]. */
  required?: boolean
  choices?: MedinityChoice[]
  stepper?: MedinityStepper
}

/** 상급(커스텀 모션) 인터랙션의 페이지당 단가. TODO: 실제 단가 확정 필요. */
export const INTER_HIGH_PER_PAGE = 100_000

/** 추가 페이지 한 장의 섹션이 4개를 넘을 때 그 장에 붙는 추가금. */
export const DENSE_PAGE_SURCHARGE = 40_000
/** 추가금 없이 담을 수 있는 페이지당 섹션 수. */
export const DENSE_PAGE_FREE_SECTIONS = 4

export const MEDINITY_SECTIONS: MedinitySection[] = [
  {
    id: 'base',
    title: '기본 패키지',
    desc: '홈페이지의 큰 골격을 고릅니다. (필수)',
    icon: 'layout',
    mode: 'single',
    required: true,
    choices: [
      { id: 'base-onepage', name: '원페이지형', desc: '핵심 정보를 한 페이지에 스크롤로 담는 구성', price: 400_000, pages: 1 },
      { id: 'base-multi', name: '다중 페이지형', desc: '메인·병원소개·진료안내·오시는길 등 기본 5페이지 · 도메인 무료', price: 1_000_000, pages: 5, includes: ['op-domain'] },
      {
        id: 'base-premium',
        name: '프리미엄형',
        desc: '기본 10p + 전 페이지 모션·인터랙션 추가·어드민(콘텐츠 관리)·SEO·서치어드바이저 무료 포함',
        price: 2_600_000,
        pages: 10,
        includes: [
          'inter-mid',
          'ia-reveal', 'ia-hero', 'ia-gallery', 'ia-count', 'ia-floating',
          'admin-low', 'admin-mid',
          'op-searchadvisor', 'op-seo',
        ],
      },
    ],
  },
  {
    id: 'pages',
    title: '추가 페이지',
    desc: '기본 구성 외에 더 필요한 페이지 수를 정합니다.',
    icon: 'file',
    mode: 'stepper',
    stepper: { id: 'extra-page', name: '추가 페이지', desc: '페이지당', unitPrice: 120_000, unit: '페이지', min: 0, max: 20, default: 0 },
  },
  {
    id: 'interaction',
    title: '인터랙션 / 모션',
    desc: '페이지가 움직이고 반응하는 정도를 고릅니다. (필수)',
    icon: 'sparkles',
    mode: 'single',
    required: true,
    choices: [
      { id: 'inter-low', name: '하 · 기본', desc: '페이드·호버 등 은은한 기본 효과 (기본 포함)', price: 0 },
      { id: 'inter-mid', name: '중 · 전 페이지 모션', desc: '전 페이지에 스크롤·등장 모션 적용', price: 200_000 },
      { id: 'inter-high', name: '상 · 커스텀 모션', desc: '페이지 수에 따라 조정 (페이지당 10만원)', price: 0, perPage: INTER_HIGH_PER_PAGE },
    ],
  },
  {
    id: 'interaction-addon',
    title: '인터랙션 추가 옵션',
    desc: '원하는 인터랙션 효과를 골라 담으세요. (선택)',
    icon: 'sparkles',
    mode: 'multi',
    choices: [
      { id: 'ia-reveal', name: '스크롤 등장 애니메이션', desc: '스크롤 시 요소가 부드럽게 나타남', price: 20_000 },
      { id: 'ia-hero', name: '히어로 배너 모션', desc: '메인 배너에 동적 모션 적용', price: 20_000 },
      { id: 'ia-gallery', name: '이미지 갤러리 라이트박스', desc: '클릭 시 확대·슬라이드', price: 20_000 },
      { id: 'ia-count', name: '숫자 카운트업', desc: '진료 실적·통계 카운트 효과', price: 20_000 },
      { id: 'ia-floating', name: '플로팅 상담·전화 버튼', desc: '떠있는 버튼 + 애니메이션', price: 20_000 },
    ],
  },
  {
    id: 'admin',
    title: '관리자 페이지 (어드민)',
    desc: '병원이 직접 콘텐츠를 수정·관리하는 관리자 화면입니다.',
    icon: 'admin',
    mode: 'single',
    choices: [
      { id: 'admin-none', name: '미포함', desc: '관리자 페이지 없이 제작만', price: 0 },
      { id: 'admin-low', name: '하 · 기본 관리', desc: '고객관리·로그인, SNS 딥링크 추가, 오픈 배너 변경', price: 200_000 },
      { id: 'admin-mid', name: '중 · 콘텐츠 관리', desc: '의료진 추가, 배너 딥링크, 이벤트 페이지 추가', price: 800_000 },
      { id: 'admin-high', name: '상 · 풀 관리자', desc: '모든 페이지 동적 관리·페이지 추가, 동적 세팅·빌드 개발', price: 2_000_000 },
    ],
  },
  {
    id: 'integration',
    title: '연동',
    desc: '외부 서비스와 연결합니다. 필요한 항목만 담으세요.',
    icon: 'link',
    mode: 'multi',
    choices: [
      { id: 'int-navermap', name: '네이버 지도 연동', desc: '오시는 길 지도 임베드 · 미선택 시 구글 지도 무료 연동', price: 100_000 },
      {
        id: 'int-booking',
        name: '예약 알림 개발',
        desc: '기본 0원 · 아래 알림 채널을 고른 만큼 견적이 올라갑니다.',
        price: 0,
        children: [
          { id: 'ba-sheet', name: '구글 스프레드시트 기록', desc: '예약 내역 자동 적재', price: 100_000 },
          { id: 'ba-gmailzapier', name: '지메일 + 자피어 연동 알림', desc: '이메일·자동화 알림', price: 100_000 },
          { id: 'ba-channeltalk', name: '채널톡 연동 상담 버튼 제작', desc: '상담 버튼 + 채널톡 연동', price: 100_000 },
        ],
      },
    ],
  },
  {
    id: 'ops',
    title: '부가 / 운영',
    desc: '출시 이후 운영에 필요한 항목입니다.',
    icon: 'shield',
    mode: 'multi',
    choices: [
      { id: 'op-seo', name: 'SEO 기본 세팅', desc: '메타 태그·검색엔진 등록', price: 250_000 },
      { id: 'op-searchadvisor', name: '네이버 서치어드바이저 작업', desc: '네이버 웹마스터도구 등록·최적화 · 색인 작업 포함', price: 100_000 },
      { id: 'op-domain', name: '도메인 · 호스팅 1년 (카페24·가비아·후이즈)', desc: '해당 업체 기준 · 도메인 연결 + SSL', price: 100_000 },
      { id: 'op-domain-etc', name: '도메인 · 호스팅 1년 (기타 업체)', desc: '그 외 업체 기준 · 도메인 연결 + SSL', price: 200_000 },
      { id: 'op-review', name: '의료광고 사전심의 대응', desc: '심의 필요 문구 정리·대응', price: 300_000 },
      { id: 'op-maintain', name: '6개월 유지보수', desc: '출시 후 수정·장애 대응', price: 600_000 },
    ],
  },
  {
    id: 'revision',
    title: '수정 횟수',
    desc: '납품 후 보완 수정 횟수입니다. 3회까지 무료, 4회차부터 회당 10만원.',
    icon: 'revise',
    mode: 'stepper',
    stepper: { id: 'revision-count', name: '수정 횟수', desc: '3회까지 무료', unitPrice: 100_000, unit: '회', min: 0, max: 12, default: 0, freeUnits: 3 },
  },
]

/**
 * 다국어(언어 추가) 섹션 — 자가견적 '홈페이지 견적' 탭에서만 노출한다.
 * (/medinity 치과 견적 빌더에는 넣지 않는다: 그 화면은 MEDINITY_SECTIONS 만 렌더한다.)
 * 언어당 요금은 총 페이지 수 구간에 따라 priceOfChoice → languageUnitPrice() 로 계산된다.
 */
export const WEB_LANGUAGE_SECTION: MedinitySection = {
  id: 'i18n',
  title: '다국어 (언어 추가)',
  desc: '홈페이지를 여러 언어로 함께 제공합니다. 언어당 요금은 총 페이지 수에 따라 달라집니다. (선택)',
  icon: 'globe',
  mode: 'multi',
  choices: [
    { id: 'lang-en', name: '영어', desc: 'English', price: 0, perLang: true },
    { id: 'lang-zh-cn', name: '중국어 (북경어)', desc: '简体中文 · 보통화', price: 0, perLang: true },
    { id: 'lang-zh-hk', name: '중국어 (광둥어)', desc: '繁體中文 · 粵語', price: 0, perLang: true },
    { id: 'lang-ja', name: '일본어', desc: '日本語', price: 0, perLang: true },
    { id: 'lang-ru', name: '러시아어', desc: 'Русский', price: 0, perLang: true },
    { id: 'lang-es', name: '스페인어', desc: 'Español', price: 0, perLang: true },
    { id: 'lang-vi', name: '베트남어', desc: 'Tiếng Việt', price: 0, perLang: true },
  ],
}

/**
 * 추가 페이지 섹션 추가금 (2026-09-21) — 자가견적 홈페이지 견적에서만 노출한다.
 * 추가 페이지 한 장의 내용(섹션)이 4개를 넘으면 그 장당 4만원이 더 붙는다.
 * 장수는 '추가 페이지' 수를 넘을 수 없다(패널에서 상한을 건다).
 */
export const EXTRA_PAGE_DENSE_SECTION: MedinitySection = {
  id: 'pages-dense',
  title: '추가 페이지 · 섹션 추가금',
  desc: '추가 페이지 중 내용(섹션)이 4개를 넘는 페이지가 몇 장인지 정합니다. 장당 4만원이 더해집니다. (선택)',
  icon: 'file',
  mode: 'stepper',
  stepper: {
    id: 'dense-page',
    name: '4섹션 초과',
    desc: '장당',
    unitPrice: DENSE_PAGE_SURCHARGE,
    unit: '페이지',
    min: 0,
    max: 20,
    default: 0,
  },
}

/**
 * 자가견적 '홈페이지 견적' 섹션 순서 — 웹 패널과 iOS 앱이 같이 쓴다.
 * 섹션 추가금은 '추가 페이지' 바로 뒤, 다국어는 '수정 횟수' 앞에 끼워 넣는다.
 */
export function webQuoteSections(): MedinitySection[] {
  const arr = [...MEDINITY_SECTIONS]
  const revIdx = arr.findIndex(s => s.id === 'revision')
  arr.splice(revIdx < 0 ? arr.length : revIdx, 0, WEB_LANGUAGE_SECTION)
  const pagesIdx = arr.findIndex(s => s.id === 'pages')
  arr.splice(pagesIdx < 0 ? arr.length : pagesIdx + 1, 0, EXTRA_PAGE_DENSE_SECTION)
  return arr
}

/** 모든 옵션(하위 포함)을 id 로 찾기 위한 인덱스. 다국어 섹션도 조회가 되도록 함께 등록한다. */
export const MEDINITY_CHOICE_INDEX: Record<string, MedinityChoice & { sectionId: string; parentId?: string }> = {}
for (const section of [...MEDINITY_SECTIONS, WEB_LANGUAGE_SECTION]) {
  for (const choice of section.choices ?? []) {
    MEDINITY_CHOICE_INDEX[choice.id] = { ...choice, sectionId: section.id }
    for (const child of choice.children ?? []) {
      MEDINITY_CHOICE_INDEX[child.id] = { ...child, sectionId: section.id, parentId: choice.id }
    }
  }
}

/** 선택된 기본 패키지 + 추가 페이지로 총 페이지 수를 구한다. */
export function totalPageCount(selectedIds: Iterable<string>, extraPages: number): number {
  let base = 0
  for (const id of selectedIds) {
    const c = MEDINITY_CHOICE_INDEX[id]
    if (c?.pages) base += c.pages
  }
  return base + Math.max(0, Math.floor(extraPages || 0))
}

/**
 * 다국어(언어 추가) 언어당 단가 — 총 페이지 수 구간별.
 * 5페이지 이하 10만원 · 10페이지 초과 20만원 · 20페이지 초과 30만원.
 * (6~10페이지는 기본 구간과 동일하게 10만원으로 본다.)
 */
export function languageUnitPrice(totalPages: number): number {
  if (totalPages > 20) return 300_000
  if (totalPages > 10) return 200_000
  return 100_000
}

/**
 * 중국어 2종(북경어·광둥어) — 둘 다 고르면 언어당 20% 할인.
 * 한쪽만 고르면 언어 단가 그대로(5p↓ 10만), 둘 다면 합계가 단가의 1.6배(5p↓ 16만)가 된다.
 * 페이지 구간이 올라가도 같은 비율로 적용된다(10p↑ 20만/32만, 20p↑ 30만/48만).
 */
export const CHINESE_LANG_IDS = ['lang-zh-cn', 'lang-zh-hk'] as const
export const CHINESE_PAIR_RATE = 0.8

/** 중국어 2종을 함께 고른 상태인지 */
export function hasChinesePair(picked: Iterable<string>): boolean {
  const set = picked instanceof Set ? picked : new Set(picked)
  return CHINESE_LANG_IDS.every(id => set.has(id))
}

/**
 * 옵션의 실제 단가. perLang 이면 총 페이지 수 구간별, perPage 가 있으면 페이지 수 비례로 계산한다.
 * picked 를 넘기면 중국어 2종 동시 선택 할인까지 반영한다(안 넘기면 할인 없음 = 기존 동작).
 */
export function priceOfChoice(
  choice: { id?: string; price: number; perPage?: number; perLang?: boolean },
  totalPages: number,
  picked?: Iterable<string>,
): number {
  if (choice.perLang) {
    const unit = languageUnitPrice(totalPages)
    const isChinese = !!choice.id && (CHINESE_LANG_IDS as readonly string[]).includes(choice.id)
    if (isChinese && picked && hasChinesePair(picked)) return Math.round(unit * CHINESE_PAIR_RATE)
    return unit
  }
  return choice.perPage != null ? choice.perPage * totalPages : choice.price
}

/** 스텝퍼 금액. freeUnits 까지는 무료, 초과분만 과금한다. */
export function stepperPrice(st: { unitPrice: number; freeUnits?: number }, qty: number): number {
  return st.unitPrice * Math.max(0, Math.floor(qty || 0) - (st.freeUnits ?? 0))
}

/** 선택된 옵션들이 무료로 기본 포함하는 다른 옵션 id 집합. */
export function includedChoiceIds(selectedIds: Iterable<string>): Set<string> {
  const inc = new Set<string>()
  for (const id of selectedIds) {
    MEDINITY_CHOICE_INDEX[id]?.includes?.forEach(x => inc.add(x))
  }
  return inc
}

export const VAT_RATE = 0.1

export function formatWon(won: number): string {
  return `${Math.round(won).toLocaleString('ko-KR')}원`
}
