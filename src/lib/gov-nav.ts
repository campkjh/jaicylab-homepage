// 머리줄 메뉴의 "정부지원"(/gov) 이름. 클라이언트 컴포넌트에서도 쓰므로 서버 코드(gov.ts)와 따로 둔다.
const GOV_NAV_LABEL: Record<string, string> = { ko: '정부지원', en: 'Gov Grants', ja: '政府支援', zh: '政府扶持' }

export function govNavLabel(locale: string): string {
  return GOV_NAV_LABEL[locale] ?? GOV_NAV_LABEL.ko
}
