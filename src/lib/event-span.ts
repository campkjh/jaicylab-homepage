// 여러 날 일정(띠) 계산 — 서버·웹 달력이 같이 쓴다. 날짜는 전부 'YYYY-MM-DD' 글자(UTC 기준 계산이라 시간대에 안 흔들림).
import type { DayCell } from './calendar'
import type { ScheduleEvent } from './types'

const DAY = 86_400_000
const at = (iso: string) => Date.parse(`${iso}T00:00:00Z`)

export const isDay = (v: string | null | undefined): v is string => !!v && /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(at(v))
export const addDays = (iso: string, n: number) => new Date(at(iso) + n * DAY).toISOString().slice(0, 10)
export const diffDays = (from: string, to: string) => Math.round((at(to) - at(from)) / DAY)

/** 저장할 종료일 — 시작일보다 뒤일 때만 남기고, 같거나 앞이면 하루짜리(null) */
export const endDateOf = (start: string, end: string | null | undefined): string | null => (isDay(end) && end > start ? end : null)

/** 바뀐 띠가 걸친 달을 모두 다시 그리게 할 날짜들: 시작·끝 + 사이 달의 1일 */
export function spanDates(start: string, end: string | null): string[] {
  if (!end || end <= start) return [start]
  const out = [start, end]
  let [y, m] = start.split('-').map(Number)
  for (;;) {
    m += 1
    if (m > 12) { m = 1; y += 1 }
    const first = `${y}-${String(m).padStart(2, '0')}-01`
    if (first >= end) return out
    out.push(first)
  }
}

/** 한 주 안에서 띠 한 조각: 칸 from~to, 줄 lane. head/tail = 진짜 시작·끝이 이 주에 있나(모서리 둥글게) */
export type BandRun = { event: ScheduleEvent; lane: number; from: number; to: number; head: boolean; tail: boolean }

/**
 * 한 주(7칸)의 줄 자리. 띠를 먼저(먼저 시작한 것 · 긴 것부터) 앉히고, 하루짜리 칩은 날마다 남은 줄을 위에서부터 채운다.
 * singles[칸] = 그 칸에 놓을 하루짜리 칩 수 → 칩이 앉을 줄 번호를 차례대로 돌려준다.
 */
export function weekLanes(week: DayCell[], singles: number[]): { bands: BandRun[]; lanes: number[][] } {
  const seen = new Map<number, ScheduleEvent>()
  for (const cell of week) for (const e of cell.events) if (e.end_date) seen.set(e.id, e)
  const list = [...seen.values()].sort(
    (a, b) => a.event_date.localeCompare(b.event_date) || (b.end_date ?? '').localeCompare(a.end_date ?? '') || a.id - b.id,
  )
  const taken: boolean[][] = []
  const free = (lane: number, from: number, to: number) => {
    for (let i = from; i <= to; i++) if (taken[lane]?.[i]) return false
    return true
  }
  const take = (lane: number, from: number, to: number) => {
    taken[lane] ??= Array(7).fill(false)
    for (let i = from; i <= to; i++) taken[lane][i] = true
  }

  const bands = list.map((event): BandRun => {
    const from = Math.max(0, diffDays(week[0].date, event.event_date))
    const to = Math.min(week.length - 1, diffDays(week[0].date, event.end_date ?? event.event_date))
    let lane = 0
    while (!free(lane, from, to)) lane++
    take(lane, from, to)
    return { event, lane, from, to, head: event.event_date >= week[0].date, tail: (event.end_date ?? '') <= week[week.length - 1].date }
  })
  const lanes = singles.map((count, i) =>
    Array.from({ length: count }, () => {
      let lane = 0
      while (!free(lane, i, i)) lane++
      take(lane, i, i)
      return lane
    }),
  )
  return { bands, lanes }
}
