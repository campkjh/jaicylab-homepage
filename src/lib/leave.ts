// 휴가 — 한 사람이 1년에 12개. 일정에 leave_of(이름)를 붙이면 그 날수만큼 줄어든다. 주말·공휴일은 세지 않는다.
import { sql } from './db'
import { adminNames } from './auth'
import { holidayName } from './holidays'
import { addDays, diffDays } from './event-span'
import type { EventColor, ScheduleEvent } from './types'

export const LEAVE_PER_YEAR = 12

export type LeaveUse = { id: number; title: string; start: string; end: string; days: number }
export type LeavePerson = { name: string; color: EventColor; total: number; used: number; left: number; uses: LeaveUse[] }
export type LeaveYear = { year: number; people: LeavePerson[] }

const COLORS: EventColor[] = ['purple', 'blue', 'green', 'amber', 'red']
/** 담당자 색과 같은 순서 */
export const personColor = (name: string): EventColor => COLORS[Math.max(0, adminNames().indexOf(name)) % COLORS.length]
export const leaveOf = (v: string | null | undefined): string | null => (v && adminNames().includes(v) ? v : null)

type Row = { id: number; title: string; leave_of: string; start: string; end: string }
const leaveRows = async () => (await sql`
  SELECT id, title, leave_of, to_char(event_date, 'YYYY-MM-DD') AS start, to_char(coalesce(end_date, event_date), 'YYYY-MM-DD') AS "end"
  FROM schedule_events WHERE leave_of IS NOT NULL ORDER BY event_date, id
`) as Row[]

const weekday = (iso: string) => new Date(`${iso}T00:00:00Z`).getUTCDay()
const isWeekend = (iso: string) => weekday(iso) % 6 === 0
const yearOf = (iso: string) => Number(iso.slice(0, 4))

function between(start: string, end: string): string[] {
  const out: string[] = []
  for (let d = start; d <= end; d = addDays(d, 1)) out.push(d)
  return out
}

/** 휴가로 세는 날들 — 쉬는 날(주말·공휴일)은 뺀다 */
const counted = (r: Row) => between(r.start, r.end > r.start ? r.end : r.start).filter(d => !isWeekend(d) && !holidayName(d))

function people(rows: Row[], year: number): (LeavePerson & { all: string[] })[] {
  return adminNames().map(name => {
    const mine = rows.filter(r => r.leave_of === name).map(r => ({ r, days: counted(r) }))
    const uses = mine
      .filter(({ r }) => yearOf(r.start) <= year && yearOf(r.end) >= year)
      .map(({ r, days }) => ({ id: r.id, title: r.title, start: r.start, end: r.end, days: days.filter(d => yearOf(d) === year).length }))
    const all = [...new Set(mine.flatMap(x => x.days))].sort()   // 겹쳐 적은 날은 한 번만
    const used = all.filter(d => yearOf(d) === year).length
    return { name, color: personColor(name), total: LEAVE_PER_YEAR, used, left: LEAVE_PER_YEAR - used, uses, all }
  })
}

export async function leaveYear(year: number): Promise<LeaveYear> {
  const rows = await leaveRows()
  return { year, people: people(rows, year).map(({ all: _, ...p }) => p) }
}

export type LeaveReport = {
  year: number
  /** 고를 수 있는 해 */
  years: number[]
  people: (LeavePerson & {
    /** 1~12월에 쓴 휴가 */
    months: number[]
    /** 월~금에 쓴 휴가 */
    weekdays: number[]
    /** 오늘까지(지난해는 연말까지) 쉰 날과 일한 날 */
    rested: { leave: number; weekend: number; holiday: number; total: number }
    worked: number
    /** 휴가를 끼워 가장 길게 이어서 쉰 때(주말·공휴일 포함) */
    longest: { start: string; end: string; days: number } | null
    last: { date: string; days: number } | null
    next: { date: string; days: number } | null
  })[]
  /** 모두 같이 휴가 쓴 날 */
  together: string[]
  /** 그 해 일정 종류별 개수(휴가 빼고) */
  kinds: { name: string; color: EventColor; count: number }[]
}

/** 쉰 날 분석 */
export async function leaveReport(year: number, today: string): Promise<LeaveReport> {
  const [rows, kinds] = await Promise.all([
    leaveRows(),
    sql`
      SELECT coalesce(c.name, '종류 없음') AS name, coalesce(c.color, 'gray') AS color, count(*)::int AS count
      FROM schedule_events e LEFT JOIN event_categories c ON c.id = e.category_id
      WHERE e.leave_of IS NULL AND e.event_date <= ${`${year}-12-31`} AND coalesce(e.end_date, e.event_date) >= ${`${year}-01-01`}
      GROUP BY 1, 2 ORDER BY 3 DESC, 1
    `,
  ])
  const now = yearOf(today)
  const spans = [now, ...rows.flatMap(r => [yearOf(r.start), yearOf(r.end)])]
  const years = Array.from({ length: Math.max(...spans) - Math.min(...spans) + 1 }, (_, i) => Math.max(...spans) - i)
  const past = year > now ? [] : between(`${year}-01-01`, year < now ? `${year}-12-31` : today)
  const weekend = past.filter(isWeekend).length
  const holiday = past.filter(d => !isWeekend(d) && holidayName(d)).length

  const list = people(rows, year)
  return {
    year,
    years,
    kinds: kinds as LeaveReport['kinds'],
    together: list.length > 1 ? list[0].all.filter(d => yearOf(d) === year && list.every(p => p.all.includes(d))) : [],
    people: list.map(({ all, ...p }) => {
      const mine = all.filter(d => yearOf(d) === year)
      const off = new Set(all)
      let longest: { start: string; end: string; days: number } | null = null
      for (const day of mine) {
        const rest = (d: string) => off.has(d) || isWeekend(d) || !!holidayName(d)
        let start = day, end = day
        while (rest(addDays(start, -1))) start = addDays(start, -1)
        while (rest(addDays(end, 1))) end = addDays(end, 1)
        const days = between(start, end).length
        if (!longest || days > longest.days) longest = { start, end, days }
      }
      const leave = mine.filter(d => past.length && d <= past[past.length - 1]).length
      const last = all.filter(d => d <= today).pop()
      const next = all.find(d => d > today)
      const rested = { leave, weekend, holiday, total: leave + weekend + holiday }
      return {
        ...p,
        months: Array.from({ length: 12 }, (_, m) => mine.filter(d => Number(d.slice(5, 7)) === m + 1).length),
        weekdays: [1, 2, 3, 4, 5].map(w => mine.filter(d => weekday(d) === w).length),
        rested,
        worked: past.length - rested.total,
        longest,
        last: last ? { date: last, days: diffDays(last, today) } : null,
        next: next ? { date: next, days: diffDays(today, next) } : null,
      }
    }),
  }
}

/** 휴가 일정은 카테고리 색 대신 그 사람 색 */
export const paintLeave = <T extends Pick<ScheduleEvent, 'leave_of' | 'color'>>(e: T): T => (e.leave_of ? { ...e, color: personColor(e.leave_of) } : e)
