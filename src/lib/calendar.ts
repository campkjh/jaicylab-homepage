import { leaveYear, paintLeave, type LeaveYear } from './leave'
import 'server-only'
import { sql } from './db'
import { holidayName } from './holidays'
import type { MealEntry, ScheduleEvent } from './types'

export const MS_DAY = 86_400_000

/** 로컬 타임존에 흔들리지 않도록 항상 UTC 기준으로만 다룬다. */
export const iso = (t: number) => new Date(t).toISOString().slice(0, 10)
export const utc = (y: number, m: number, d: number) => Date.UTC(y, m, d)

export function todayIso(): string {
  return iso(Date.now() + new Date().getTimezoneOffset() * -60_000)
}

export function parseYm(ym: string | undefined): { year: number; month: number } {
  const m = /^(\d{4})-(\d{2})$/.exec(ym ?? '')
  if (m) {
    const year = Number(m[1])
    const month = Number(m[2]) - 1
    if (month >= 0 && month <= 11 && year >= 1970 && year <= 2200) return { year, month }
  }
  const now = new Date()
  return { year: now.getFullYear(), month: now.getMonth() }
}

export const ymOf = (year: number, month: number) => {
  const d = new Date(utc(year, month, 1))
  return `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}`
}

export type DayTask = { id: number; title: string; done: boolean; project_id: number; project_name: string }

export type DayCell = {
  date: string
  day: number
  inMonth: boolean
  isToday: boolean
  holiday: string | null
  isSunday: boolean
  isSaturday: boolean
  events: ScheduleEvent[]
  tasks: DayTask[]
  meals: MealEntry[]
}

export type MonthData = {
  ym: string
  year: number
  month: number
  title: string
  cells: DayCell[]
  /** 그 해 휴가 남은 수 */
  leave: LeaveYear
}

function gridRange(year: number, month: number) {
  const firstOfMonth = utc(year, month, 1)
  const lead = new Date(firstOfMonth).getUTCDay() // 일요일 시작 (0=일)
  const gridStart = firstOfMonth - lead * MS_DAY
  const daysInMonth = new Date(utc(year, month + 1, 0)).getUTCDate()
  const cellCount = Math.ceil((lead + daysInMonth) / 7) * 7
  return { gridStart, cellCount, gridEnd: gridStart + (cellCount - 1) * MS_DAY }
}

/** 한 달치 달력 데이터를 통째로 만든다. 무한 스크롤에서 월 단위로 붙인다. */
export async function buildMonth(year: number, month: number): Promise<MonthData> {
  const { gridStart, gridEnd, cellCount } = gridRange(year, month)

  const [eventRows, taskRows, mealRows, leave] = await Promise.all([
    sql`
      SELECT e.id, e.category_id, e.title, e.memo, e.body_html, e.updated_by,
             to_char(e.event_date, 'YYYY-MM-DD') AS event_date,
             to_char(e.end_date, 'YYYY-MM-DD')   AS end_date,
             to_char(e.event_time, 'HH24:MI')    AS event_time,
             to_char(e.updated_at AT TIME ZONE 'Asia/Seoul', 'YYYY-MM-DD"T"HH24:MI:SS.MS') AS updated_at,
             e.leave_of,
             c.name                    AS category_name,
             coalesce(c.color, 'gray') AS color
      FROM schedule_events e LEFT JOIN event_categories c ON c.id = e.category_id
      WHERE e.event_date <= ${iso(gridEnd)} AND coalesce(e.end_date, e.event_date) >= ${iso(gridStart)}
      ORDER BY e.event_time ASC NULLS LAST, e.id ASC
    `,
    sql`
      SELECT t.id, t.title, t.done, t.project_id, p.name AS project_name,
             to_char(t.due_date, 'YYYY-MM-DD') AS due_date
      FROM project_tasks t JOIN projects p ON p.id = t.project_id
      WHERE t.due_date BETWEEN ${iso(gridStart)} AND ${iso(gridEnd)}
      ORDER BY t.done ASC, t.id ASC
    `,
    sql`
      SELECT id, slot, title, memo, image_url, kcal, created_by,
             to_char(meal_date, 'YYYY-MM-DD') AS meal_date
      FROM meal_entries
      WHERE meal_date BETWEEN ${iso(gridStart)} AND ${iso(gridEnd)}
      ORDER BY CASE slot WHEN 'breakfast' THEN 0 WHEN 'lunch' THEN 1 WHEN 'dinner' THEN 2 ELSE 3 END, id
    `,
    leaveYear(year),
  ])

  const events = (eventRows as Omit<ScheduleEvent, 'leave_who'>[]).map(paintLeave)
  const tasks = taskRows as (DayTask & { due_date: string })[]
  const meals = mealRows as MealEntry[]

  const today = todayIso()
  const byDate = new Map<string, DayCell>()

  const cells: DayCell[] = Array.from({ length: cellCount }, (_, i) => {
    const t = gridStart + i * MS_DAY
    const date = iso(t)
    const weekday = new Date(t).getUTCDay()
    const cell: DayCell = {
      date,
      day: new Date(t).getUTCDate(),
      inMonth: new Date(t).getUTCMonth() === month,
      isToday: date === today,
      holiday: holidayName(date),
      isSunday: weekday === 0,
      isSaturday: weekday === 6,
      events: [],
      tasks: [],
      meals: [],
    }
    byDate.set(date, cell)
    return cell
  })

  // 여러 날 일정은 걸친 날짜 칸마다 같은 줄을 넣는다(화면이 이어 붙여 띠로 그린다 · 옛 앱은 날마다 한 칸씩 보인다)
  for (const e of events) {
    const last = e.end_date ?? e.event_date
    for (const cell of cells) if (cell.date >= e.event_date && cell.date <= last) cell.events.push(e)
  }
  for (const t of tasks) byDate.get(t.due_date)?.tasks.push(t)
  for (const m of meals) byDate.get(m.meal_date)?.meals.push(m)

  return { ym: ymOf(year, month), year, month, title: `${year}년 ${month + 1}월`, cells, leave }
}

/** 기준 달에서 offset 만큼 떨어진 달 */
export function shiftMonth(year: number, month: number, offset: number) {
  const d = new Date(utc(year, month + offset, 1))
  return { year: d.getUTCFullYear(), month: d.getUTCMonth() }
}
