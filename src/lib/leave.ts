// 휴가 — 한 사람이 1년에 12개. 휴가로 적은 일정(누구 것인지는 leave-who.ts)의 날수만큼 줄어든다. 주말·공휴일은 세지 않는다.
import { sql } from './db'
import { staffNames } from './auth'
import { holidayName } from './holidays'
import { addDays, diffDays } from './event-span'
import { NOT_LEAVE, leaveWho } from './leave-who'
import type { EventColor, ScheduleEvent } from './types'

export const LEAVE_PER_YEAR = 12

export type LeaveUse = { id: number; title: string; start: string; end: string; days: number }
export type LeavePerson = { name: string; color: EventColor; total: number; used: number; left: number; uses: LeaveUse[] }
export type LeaveYear = { year: number; people: LeavePerson[] }

const COLORS: EventColor[] = ['purple', 'blue', 'green', 'amber', 'red']
/** 담당자 색과 같은 순서 */
export const personColor = (name: string): EventColor => COLORS[Math.max(0, staffNames().indexOf(name)) % COLORS.length]
/** 저장할 값으로 다듬는다(이름들 · 'none' · null = 저절로) */
export const leaveOf = (v: string | null | undefined): string | null =>
  v === NOT_LEAVE ? v : staffNames().filter(n => v?.split(',').includes(n)).join(',') || null

type Row = { id: number; title: string; category: string | null; color: EventColor; leave_of: string | null; start: string; end: string; who: string[] }
const allRows = async (): Promise<Row[]> => {
  const staff = staffNames()
  const rows = (await sql`
    SELECT e.id, e.title, e.leave_of, c.name AS category, coalesce(c.color, 'gray') AS color,
           to_char(e.event_date, 'YYYY-MM-DD') AS start, to_char(coalesce(e.end_date, e.event_date), 'YYYY-MM-DD') AS "end"
    FROM schedule_events e LEFT JOIN event_categories c ON c.id = e.category_id ORDER BY e.event_date, e.id
  `) as Omit<Row, 'who'>[]
  return rows.map(r => ({ ...r, who: leaveWho({ title: r.title, category: r.category, leaveOf: r.leave_of }, staff) }))
}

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
  return staffNames().map(name => {
    const mine = rows.filter(r => r.who.includes(name)).map(r => ({ r, days: counted(r) }))
    const uses = mine
      .filter(({ r }) => yearOf(r.start) <= year && yearOf(r.end) >= year)
      .map(({ r, days }) => ({ id: r.id, title: r.title, start: r.start, end: r.end, days: days.filter(d => yearOf(d) === year).length, picked: !!r.leave_of }))
      .filter(u => u.days || u.picked)   // 글만 보고 고른 것 중 빨간날(추석 …)은 쓴 휴가가 아니다
      .map(({ picked: _, ...u }) => u)
    const all = [...new Set(mine.flatMap(x => x.days))].sort()   // 겹쳐 적은 날은 한 번만
    const used = all.filter(d => yearOf(d) === year).length
    return { name, color: personColor(name), total: LEAVE_PER_YEAR, used, left: LEAVE_PER_YEAR - used, uses, all }
  })
}

export async function leaveYear(year: number): Promise<LeaveYear> {
  const rows = await allRows()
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
  const every = await allRows()
  const rows = every.filter(r => r.who.length)
  const kinds = new Map<string, LeaveReport['kinds'][number]>()
  for (const r of every) {
    if (r.who.length || yearOf(r.start) > year || yearOf(r.end) < year) continue
    const name = r.category ?? '종류 없음'
    kinds.set(name, { name, color: r.color, count: (kinds.get(name)?.count ?? 0) + 1 })
  }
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
    kinds: [...kinds.values()].sort((a, b) => b.count - a.count || a.name.localeCompare(b.name)),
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

/** 누구 휴가인지 붙이고, 한 사람 휴가면 카테고리 색 대신 그 사람 색 */
export function paintLeave<T extends Pick<ScheduleEvent, 'title' | 'category_name' | 'leave_of' | 'color'>>(e: T): T & { leave_who: string[] } {
  const who = leaveWho({ title: e.title, category: e.category_name, leaveOf: e.leave_of }, staffNames())
  return { ...e, leave_who: who, color: who.length === 1 ? personColor(who[0]) : e.color }
}
