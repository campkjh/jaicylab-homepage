/** 전화번호를 보기 좋게: 01012345678 → 010-1234-5678. 못 알아보면 적은 그대로 */
export function phoneText(raw: string): string {
  const v = raw.trim()
  if (!/^[+\d][\d\s().-]*$/.test(v)) return v
  let d = v.replace(/\D/g, '')
  if (v.startsWith('+')) {
    if (!d.startsWith('82')) return v
    d = `0${d.slice(2).replace(/^0/, '')}`
  }
  if (/^1\d{7}$/.test(d)) return `${d.slice(0, 4)}-${d.slice(4)}`
  const area = d.startsWith('02') ? 2 : /^050\d/.test(d) && d.length === 12 ? 4 : 3
  const rest = d.length - area
  if (!d.startsWith('0') || rest < 7 || rest > 8) return v
  return `${d.slice(0, area)}-${d.slice(area, -4)}-${d.slice(-4)}`
}
