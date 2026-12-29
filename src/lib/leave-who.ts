// 이 일정이 누구의 휴가인가 — 화면(글을 치는 동안)과 서버가 같이 쓴다.
// leave_of 칸: null = 적힌 글을 보고 저절로 · '이름,이름' = 직접 고름 · 'none' = 휴가 아님

export const NOT_LEAVE = 'none'

const LEAVE = /휴가|연차|월차|(쉬는|쉰|노는|노눈)\s*날/
/** 제목에 이름을 줄여 적는 버릇 — 한 글자(정·채)는 '정채휴가'처럼 휴가 말 바로 앞에 붙은 것만 본다 */
const NICK: Record<string, { word: RegExp; short: string }> = {
  정훈: { word: /정훈/, short: '정' },
  채은공듀: { word: /채은|채니|챈|공듀/, short: '채' },
}
const SHORT = new RegExp(`([${Object.values(NICK).map(n => n.short).join('')}]+)\\s*(?:${LEAVE.source})`)

/** 휴가 쓰는 사람들. 이름이 안 적힌 휴가·쉬는 날은 모두가 쉰 날이다. */
export function leaveWho(e: { title: string; category: string | null; leaveOf: string | null }, staff: string[]): string[] {
  if (e.leaveOf === NOT_LEAVE) return []
  if (e.leaveOf) return staff.filter(n => e.leaveOf!.split(',').includes(n))
  if (!LEAVE.test(e.title) && !LEAVE.test(e.category ?? '')) return []
  const short = SHORT.exec(e.title)?.[1] ?? ''
  const named = staff.filter(n => NICK[n]?.word.test(e.title) || e.title.includes(n) || (NICK[n] && short.includes(NICK[n].short)))
  return named.length ? named : staff
}

/** 이름을 누를 때 — 켜져 있으면 빼고 아니면 넣는다. 다 빼면 '휴가 아님' */
export const toggleLeave = (who: string[], name: string, staff: string[]): string =>
  staff.filter(n => (n === name ? !who.includes(n) : who.includes(n))).join(',') || NOT_LEAVE

export const leaveTitle = (who: string[]) => `${who.join(' · ')} 휴가`
