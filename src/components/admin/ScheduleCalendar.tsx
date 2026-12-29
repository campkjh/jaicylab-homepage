'use client'

/* eslint-disable @next/next/no-img-element */

import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { EVENT_COLOR, MEAL_SLOT, type EventCategory, type MealEntry, type ScheduleEvent, type Timeline, type TimelineStatusDef } from '@/lib/types'
import type { DayCell, DayTask, MonthData } from '@/lib/calendar'
import { addDays, diffDays, endDateOf, spanDates, weekLanes, type BandRun } from '@/lib/event-span'
import { NOT_LEAVE, leaveTitle, leaveWho, toggleLeave } from '@/lib/leave-who'
import {
  autosaveEventBody,
  autosaveEventMeta,
  createEventDraft,
  deleteEvent,
  fetchEventBody,
  loadScheduleMonth,
  moveEvent,
  moveMeal,
} from '@/app/admin/actions'
import { usePresence } from './PresenceProvider'
import RichEditor from './RichEditor'
import LeavePanel from './LeavePanel'
import MealForm from './MealForm'
import TimelinePanel from './TimelinePanel'
import Avatar from './Avatar'
import Icon from './Icon'
import PageHead from './PageHead'
import { Button } from './ui'

const WEEKDAYS = ['일', '월', '화', '수', '목', '금', '토']
const MAX_CHIPS = 3
/** 한 번에 붙이는 달 수 */
const CHUNK = 2

function shiftYm(ym: string, offset: number): string {
  const [y, m] = ym.split('-').map(Number)
  const d = new Date(Date.UTC(y, m - 1 + offset, 1))
  return `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}`
}

/** 공휴일과 일요일은 빨강, 토요일은 파랑. */
function dayNumberClass(cell: DayCell): string {
  if (cell.isToday) return 'bg-brand font-semibold text-[var(--on-brand)]'
  const red = Boolean(cell.holiday) || cell.isSunday
  const tone = red ? 'text-red-400' : cell.isSaturday ? 'text-blue-400' : 'text-ink-soft'
  return cell.inMonth ? tone : `${tone} opacity-40`
}

/** 칩을 드래그할 때 dataTransfer 에 싣는 내용. date = 손으로 잡은 날, start·end = 띠의 시작·끝(하루짜리는 없음) */
type DragPayload = { kind: 'event' | 'meal'; id: number; date: string; start?: string; end?: string }

const shortDay = (iso: string) => `${Number(iso.slice(5, 7))}.${Number(iso.slice(8, 10))}`

/** 화면의 그 자리에 있는 날짜 칸. 띠가 옆 칸을 덮고 있어서 이벤트가 온 칸이 아니라 좌표로 찾는다. */
function dateAtPoint(x: number, y: number): string | null {
  for (const el of document.elementsFromPoint(x, y)) {
    const date = (el as HTMLElement).dataset?.date
    if (date) return date
  }
  return null
}

function setDragPayload(e: React.DragEvent, payload: DragPayload) {
  e.dataTransfer.setData('text/plain', JSON.stringify(payload))
  e.dataTransfer.effectAllowed = 'move'
}

type Dialog =
  | { mode: 'create'; date: string; leave?: string }
  | { mode: 'leave' }
  | { mode: 'edit'; event: ScheduleEvent }
  | { mode: 'day'; cell: DayCell }
  | { mode: 'meal'; meal: MealEntry | null; date: string }
  | { mode: 'timelines' }
  | null

function EventChip({ event, onClick }: { event: ScheduleEvent; onClick: () => void }) {
  return (
    <button
      onClick={onClick}
      draggable
      onDragStart={e => setDragPayload(e, { kind: 'event', id: event.id, date: event.event_date })}
      className={`flex h-5 w-full cursor-grab items-center gap-1 rounded-[7px] px-1.5 text-left text-[11.5px] font-medium transition hover:brightness-125 active:cursor-grabbing ${EVENT_COLOR[event.color]?.chip ?? EVENT_COLOR.blue.chip}`}
    >
      <span className="min-w-0 flex-1 truncate">{event.title}</span>
      {event.end_date && (
        <span className="shrink-0 tabular-nums opacity-70">
          {shortDay(event.event_date)} – {shortDay(event.end_date)}
        </span>
      )}
      {event.event_time && <span className="hidden shrink-0 tabular-nums opacity-70 sm:inline">{event.event_time}</span>}
    </button>
  )
}

/**
 * 여러 날 일정 한 주 조각. 시작 칸 안에 놓고 오른쪽 칸들 위로 넓힌다
 * (한 칸 = 100% + 좌우 여백 + 테두리 1px — 여백은 칸의 p-0.5 / sm:p-1 과 같은 값).
 */
function EventBand({ run, weekStart, onClick }: { run: BandRun; weekStart: string; onClick: () => void }) {
  const { event, from, to, head, tail } = run
  const days = to - from + 1
  return (
    <div
      className={`relative z-[1] h-5 bg-[var(--band)] [--pad:2px] sm:[--pad:4px] ${head ? 'rounded-l-[7px]' : ''} ${tail ? 'rounded-r-[7px]' : ''}`}
      style={{
        width: `calc(${days} * 100% + ${days - 1} * (2 * var(--pad) + 1px) + ${(head ? 0 : 1) + (tail ? 0 : 1)} * var(--pad))`,
        marginLeft: head ? undefined : 'calc(-1 * var(--pad))',
      }}
    >
      <button
        data-band={event.id}
        onClick={onClick}
        draggable
        onDragStart={e => {
          const box = e.currentTarget.getBoundingClientRect()
          const grabbed = Math.min(days - 1, Math.max(0, Math.floor(((e.clientX - box.left) / box.width) * days)))
          setDragPayload(e, {
            kind: 'event',
            id: event.id,
            date: addDays(weekStart, from + grabbed),
            start: event.event_date,
            end: event.end_date ?? undefined,
          })
        }}
        title={`${event.title} · ${shortDay(event.event_date)} – ${shortDay(event.end_date ?? event.event_date)}`}
        className={`flex size-full cursor-grab items-center gap-1 px-1.5 text-left text-[11.5px] font-medium transition hover:brightness-125 active:cursor-grabbing ${head ? 'rounded-l-[7px]' : ''} ${tail ? 'rounded-r-[7px]' : ''} ${EVENT_COLOR[event.color]?.chip ?? EVENT_COLOR.blue.chip}`}
      >
        <span className="min-w-0 truncate">{event.title}</span>
        {event.event_time && head && <span className="hidden shrink-0 tabular-nums opacity-70 sm:inline">{event.event_time}</span>}
      </button>
    </div>
  )
}

function MealChip({ meal, onClick }: { meal: MealEntry; onClick: () => void }) {
  return (
    <button
      onClick={onClick}
      draggable
      data-meal={meal.meal_date}
      data-meal-title={meal.title}
      onDragStart={e => setDragPayload(e, { kind: 'meal', id: meal.id, date: meal.meal_date })}
      className={`flex h-5 w-full cursor-grab items-center gap-1 rounded-[7px] px-1.5 text-left text-[11.5px] font-medium transition hover:brightness-125 active:cursor-grabbing ${MEAL_SLOT[meal.slot].chip}`}
    >
      {meal.image_url && <img src={meal.image_url} alt="" className="size-3.5 shrink-0 rounded-sm object-cover" />}
      <span className="min-w-0 flex-1 truncate">{meal.title}</span>
      <span className="hidden shrink-0 opacity-70 sm:inline">{MEAL_SLOT[meal.slot].label}</span>
    </button>
  )
}

function TaskChip({ task }: { task: DayTask }) {
  return (
    <Link
      href={`/admin/projects?open=${task.project_id}`}
      className="flex h-5 w-full items-center gap-1 rounded border border-line px-1.5 text-[11px] text-ink-soft transition hover:bg-hover"
    >
      <Icon name={task.done ? 'checkCircle' : 'checkCircleLine'} className={`size-3 shrink-0 ${task.done ? 'text-brand' : 'text-ink-muted'}`} />
      <span className={`min-w-0 flex-1 truncate ${task.done ? 'line-through opacity-60' : ''}`}>{task.title}</span>
    </Link>
  )
}

function MonthGrid({
  month,
  off,
  onCreate,
  onEdit,
  onDay,
  onMeal,
  onDropChip,
  boxH,
}: {
  month: MonthData
  off: Set<number | 'meal'>
  /** 달력 칸 높이(px) — 한 달이 이 높이를 꽉 채운다. 0 = 아직 모름 */
  boxH: number
  onCreate: (date: string) => void
  onEdit: (e: ScheduleEvent) => void
  onDay: (cell: DayCell) => void
  onMeal: (meal: MealEntry, date: string) => void
  onDropChip: (payload: DragPayload, date: string) => void
}) {
  /** 지금 드롭 대상으로 겨누고 있는 날짜 (하이라이트용) */
  const [over, setOver] = useState<string | null>(null)
  const cells = off.size
    ? month.cells.map(c => ({ ...c, events: c.events.filter(e => !e.category_id || !off.has(e.category_id)), meals: off.has('meal') ? [] : c.meals }))
    : month.cells
  const weeks = Array.from({ length: cells.length / 7 }, (_, i) => cells.slice(i * 7, i * 7 + 7))
  // 칸 높이에 들어가는 만큼만: 위아래 여백·선 9 · 날짜 줄 20 · 칩 한 줄 22 · 'n개 더' 18
  const room = boxH ? Math.max(1, Math.floor((boxH / weeks.length - 47) / 22)) : MAX_CHIPS

  return (
    // 한 달 = 한 화면. 스크롤은 달마다 멈춘다(snap)
    <section data-ym={month.ym} aria-label={month.title} className="flex min-h-full snap-start snap-always flex-col">
      <div className="grid flex-1 auto-rows-[minmax(68px,1fr)] grid-cols-7">
        {weeks.flatMap(week => {
          const singles = week.map(cell => [
            ...cell.events.filter(e => !e.end_date).map(e => ({ k: `e${e.id}`, node: <EventChip event={e} onClick={() => onEdit(e)} /> })),
            ...cell.meals.map(m => ({ k: `m${m.id}`, node: <MealChip meal={m} onClick={() => onMeal(m, cell.date)} /> })),
            ...cell.tasks.map(t => ({ k: `t${t.id}`, node: <TaskChip task={t} /> })),
          ])
          const { bands, lanes } = weekLanes(week, singles.map(s => s.length))
          return week.map((cell, i) => {
            // 줄마다 한 칸: 띠가 시작하면 넓은 띠, 띠가 지나가는 줄·빈 줄은 같은 높이의 빈자리
            const mine = bands.filter(b => b.from <= i && i <= b.to)
            const used = Math.max(-1, ...mine.map(b => b.lane), ...lanes[i])
            const shown = Array.from({ length: Math.min(room, used + 1) }, (_, lane) => {
              const band = mine.find(b => b.lane === lane)
              if (band) return band.from === i ? { k: `b${band.event.id}`, node: <EventBand run={band} weekStart={week[0].date} onClick={() => onEdit(band.event)} /> } : { k: `s${lane}`, node: null }
              const at = lanes[i].indexOf(lane)
              return at < 0 ? { k: `s${lane}`, node: null } : singles[i][at]
          })
          const hidden = mine.filter(b => b.lane >= room).length + lanes[i].filter(l => l >= room).length

          return (
            <div
              key={cell.date}
              data-date={cell.date}
              data-today={cell.isToday && cell.inMonth ? '1' : undefined}
              // 터치 기기엔 hover 가 없다. 칩이나 버튼이 아닌 빈 곳을 탭하면 그 날짜를 연다.
              onClick={e => {
                if (!(e.target as HTMLElement).closest('button, a')) onDay(cell)
              }}
              onDragOver={e => {
                e.preventDefault()
                e.dataTransfer.dropEffect = 'move'
                setOver(dateAtPoint(e.clientX, e.clientY) ?? cell.date)
              }}
              onDragLeave={() => setOver(v => (v === cell.date ? null : v))}
              onDrop={e => {
                e.preventDefault()
                setOver(null)
                const date = dateAtPoint(e.clientX, e.clientY) ?? cell.date
                try {
                  const payload = JSON.parse(e.dataTransfer.getData('text/plain')) as DragPayload
                  if ((payload.kind === 'event' || payload.kind === 'meal') && typeof payload.id === 'number')
                    onDropChip(payload, date)
                } catch {
                  /* 칩이 아닌 것을 떨어뜨리면 무시 */
                }
              }}
              className={`group relative cursor-pointer border-r border-b border-line p-0.5 sm:p-1 lg:cursor-default [&:nth-child(7n)]:border-r-0 ${cell.inMonth ? '' : 'bg-hover/50'} ${
                over === cell.date ? 'ring-2 ring-brand ring-inset' : ''
              }`}
            >
              <div className="mb-0.5 flex items-center gap-1 px-0.5">
                <span className={`flex size-[18px] shrink-0 items-center justify-center rounded-full text-[11px] tabular-nums ${dayNumberClass(cell)}`}>
                  {cell.day}
                </span>
                {cell.holiday && cell.inMonth && (
                  <span className="hidden min-w-0 truncate text-[10px] text-red-400 sm:inline">{cell.holiday}</span>
                )}
                <span className="flex-1" />
                <button
                  onClick={() => onCreate(cell.date)}
                  aria-label={`${cell.date} 일정 추가`}
                  className="hidden text-ink-muted opacity-0 transition group-hover:opacity-100 hover:text-ink lg:block"
                >
                  <Icon name="plus" className="size-3" />
                </button>
              </div>

              <div className="flex flex-col gap-0.5">
                {shown.map(c => (
                  <div key={c.k} className="h-5">
                    {c.node}
                  </div>
                ))}
                {hidden > 0 && (
                  <button
                    onClick={() => onDay(cell)}
                    className="px-1.5 text-left text-[11px] text-ink-muted transition hover:text-ink"
                  >
                    {hidden}개 더
                  </button>
                )}
              </div>
            </div>
          )
          })
        })}
      </div>
    </section>
  )
}

export default function ScheduleCalendar({
  initialMonths,
  focusYm,
  categories,
  todayIso,
  initialTimelines,
  admins,
  timelineStatuses,
}: {
  initialMonths: MonthData[]
  focusYm: string
  categories: EventCategory[]
  todayIso: string
  initialTimelines: Timeline[]
  admins: string[]
  timelineStatuses: TimelineStatusDef[]
}) {
  const router = useRouter()
  const [months, setMonths] = useState<MonthData[]>(initialMonths)
  const [timelines, setTimelines] = useState<Timeline[]>(initialTimelines)
  const [dialog, setDialog] = useState<Dialog>(null)
  const [visibleYm, setVisibleYm] = useState(focusYm)
  const visibleRef = useRef(visibleYm)
  visibleRef.current = visibleYm

  const scrollRef = useRef<HTMLDivElement>(null)
  const [boxH, setBoxH] = useState(0)
  const loading = useRef(false)
  /** 위쪽에 달을 붙인 직후 다시 맞출, 보고 있던 달 */
  const pendingPrepend = useRef<string | null>(null)
  /** 일정 다이얼로그가 닫히기 전에 남은 자동 저장을 마저 보내도록 폼이 등록해 두는 닫기 함수 */
  const dialogCloseRef = useRef<(() => void) | null>(null)

  /** 달력에서 잠깐 가린 카테고리 · 식단 */
  const [off, setOff] = useState<Set<number | 'meal'>>(new Set())
  const toggleKind = (id: number | 'meal') =>
    setOff(v => {
      const next = new Set(v)
      if (!next.delete(id)) next.add(id)
      return next
    })

  const close = () => {
    dialogCloseRef.current = null
    setDialog(null)
  }

  // ?ym= 으로 다른 달을 열면 서버가 새 initialMonths 를 내려준다. state 도 갈아끼운다.
  useEffect(() => {
    setMonths(initialMonths)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [focusYm])

  // 처음 열었을 때 가운데 달(현재 달)이 보이도록 맞춘다.
  // months 를 넣으면 달이 붙을 때마다 스크롤이 되돌아가므로 focusYm 만 본다.
  useEffect(() => {
    const el = scrollRef.current?.querySelector<HTMLElement>(`[data-ym="${focusYm}"]`)
    if (el && scrollRef.current) scrollRef.current.scrollTop = el.offsetTop
  }, [focusYm])

  // 위쪽에 달을 붙이면 스크롤이 튄다. 보던 달에 바로 다시 맞춘다.
  useLayoutEffect(() => {
    const box = scrollRef.current
    if (!box || pendingPrepend.current == null) return
    const el = box.querySelector<HTMLElement>(`[data-ym="${pendingPrepend.current}"]`)
    if (el) box.scrollTop = el.offsetTop
    pendingPrepend.current = null
  }, [months])

  const monthsRef = useRef(months)
  monthsRef.current = months

  /**
   * 일정을 만들거나 고친 뒤 화면에 바로 반영한다.
   * 달을 state 로 들고 있어서 router.refresh() 만으로는 갱신되지 않는다.
   * 한 날짜는 앞뒤 달 그리드에도 걸쳐 보이므로, 그 날짜를 품은 달을 모두 새로 받는다.
   */
  const reloadDates = useCallback(async (dates: string[]) => {
    const wanted = new Set<string>()
    for (const date of dates.filter(Boolean)) {
      const owners = monthsRef.current.filter(m => m.cells.some(c => c.date === date))
      if (owners.length) owners.forEach(m => wanted.add(m.ym))
      else wanted.add(date.slice(0, 7))
    }
    if (!wanted.size) return

    const loaded = await Promise.all([...wanted].map(ym => loadScheduleMonth(ym)))
    // 휴가 남은 수는 그 해 모든 달이 같이 쓴다
    setMonths(prev => prev.map(m => loaded.find(l => l.ym === m.ym) ?? { ...m, leave: loaded.find(l => l.leave.year === m.leave.year)?.leave ?? m.leave }))
  }, [])

  /**
   * 앱(iOS 어드민)이나 다른 팀원이 바꾼 일정·식단을 새로고침 없이 따라간다.
   * 보이는 달과 앞뒤 달만 20초마다(탭이 보일 때만) + 탭으로 돌아오면 바로 다시 받는다.
   * 편집 중인 칸은 자기 값을 따로 들고 있어 그대로 두고, 바뀐 달만 갈아끼워 스크롤·선택이 흔들리지 않게 한다.
   */
  const visibleYmRef = useRef(visibleYm)
  visibleYmRef.current = visibleYm
  useEffect(() => {
    let busy = false
    const shift = (ym: string, d: number) => {
      const [y, m] = ym.split('-').map(Number)
      const t = new Date(y, m - 1 + d, 1)
      return `${t.getFullYear()}-${String(t.getMonth() + 1).padStart(2, '0')}`
    }
    const sync = async () => {
      if (busy || document.visibilityState !== 'visible') return
      const center = visibleYmRef.current
      const near = new Set([shift(center, -1), center, shift(center, 1)])
      const wanted = monthsRef.current.map(m => m.ym).filter(ym => near.has(ym))
      if (!wanted.length) return
      busy = true
      try {
        const loaded = await Promise.all(wanted.map(ym => loadScheduleMonth(ym)))
        setMonths(prev => {
          let changed = false
          const next = prev.map(m => {
            const l = loaded.find(x => x.ym === m.ym)
            if (!l || JSON.stringify(l) === JSON.stringify(m)) return m
            changed = true
            return l
          })
          return changed ? next : prev
        })
      } catch {
        // 세션 만료·네트워크 끊김은 다음 차례에 다시
      } finally {
        busy = false
      }
    }
    const onVisible = () => { if (document.visibilityState === 'visible') void sync() }
    const timer = window.setInterval(sync, 20000)
    document.addEventListener('visibilitychange', onVisible)
    window.addEventListener('focus', onVisible)
    return () => {
      window.clearInterval(timer)
      document.removeEventListener('visibilitychange', onVisible)
      window.removeEventListener('focus', onVisible)
    }
  }, [])

  const onTimelinesChanged = useCallback((list: Timeline[]) => setTimelines(list), [])

  /** 칩을 다른 날짜에 떨어뜨리면 옮긴다. 띠는 잡은 날이 떨어뜨린 날에 오도록 통째로 움직이고, 식단은 같은 때가 이미 있으면 서로 맞바꾼다. */
  const handleDropChip = useCallback(
    async (payload: DragPayload, date: string) => {
      if (payload.date === date) return
      if (payload.kind === 'event') {
        const from = payload.start ?? payload.date
        const shift = diffDays(payload.date, date)
        const to = addDays(from, shift)
        await moveEvent(payload.id, to)
        void reloadDates([...spanDates(from, payload.end ?? null), ...spanDates(to, payload.end ? addDays(payload.end, shift) : null)])
        return
      }
      await moveMeal(payload.id, date)
      void reloadDates([payload.date, date])
    },
    [reloadDates],
  )

  // ── 타임라인 패널 폭. 경계 바를 끌어 조절하고 localStorage 에 저장한다.
  const PANEL_MIN = 180
  const PANEL_MAX = 560
  const [panelW, setPanelW] = useState(232)
  const panelWRef = useRef(panelW)
  panelWRef.current = panelW
  const barDrag = useRef<{ startX: number; startW: number } | null>(null)

  useEffect(() => {
    const saved = Number(localStorage.getItem('jl.timeline.width'))
    if (saved >= PANEL_MIN && saved <= PANEL_MAX) setPanelW(saved)
  }, [])

  const onBarPointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
    barDrag.current = { startX: e.clientX, startW: panelWRef.current }
    try {
      e.currentTarget.setPointerCapture(e.pointerId)
    } catch {
      /* 포인터 캡처가 안 되는 환경에서도 드래그는 동작한다 */
    }
  }
  const onBarPointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!barDrag.current) return
    const w = Math.min(PANEL_MAX, Math.max(PANEL_MIN, barDrag.current.startW + (barDrag.current.startX - e.clientX)))
    setPanelW(w)
  }
  const onBarPointerUp = () => {
    if (!barDrag.current) return
    barDrag.current = null
    localStorage.setItem('jl.timeline.width', String(panelWRef.current))
  }

  const extend = useCallback(async (direction: 'up' | 'down') => {
    if (loading.current) return
    loading.current = true
    try {
      const current = monthsRef.current
      const edge = direction === 'up' ? current[0].ym : current[current.length - 1].ym
      const wanted = Array.from({ length: CHUNK }, (_, i) => shiftYm(edge, direction === 'up' ? -(i + 1) : i + 1))
      const loaded = await Promise.all(wanted.map(ym => loadScheduleMonth(ym)))

      if (direction === 'up') pendingPrepend.current = visibleRef.current

      setMonths(prev => {
        const known = new Set(prev.map(m => m.ym))
        const fresh = loaded.filter(m => !known.has(m.ym))
        if (!fresh.length) return prev
        return direction === 'up' ? [...fresh.reverse(), ...prev] : [...prev, ...fresh]
      })
    } finally {
      loading.current = false
    }
  }, [])

  /**
   * 양 끝에 가까워지면 더 불러온다.
   *
   * IntersectionObserver 로 하면, 달이 적어 위/아래 센티널이 동시에 보일 때
   * 위쪽이 loading 잠금을 먼저 잡고 아래쪽 호출이 버려진다. 그 뒤로는 교차 상태가
   * 바뀌지 않아 콜백이 다시 오지 않으므로 아래로 영영 붙지 않는다.
   * 스크롤 위치로 매번 판정하면 그 교착이 생기지 않는다.
   */
  const checkEdges = useCallback(() => {
    const box = scrollRef.current
    if (!box || loading.current) return
    const EDGE = box.clientHeight * 1.5 // 다음 달이 늘 먼저 와 있게
    if (box.scrollTop < EDGE) void extend('up')
    else if (box.scrollHeight - box.scrollTop - box.clientHeight < EDGE) void extend('down')
  }, [extend])

  /**
   * 헤더에 지금 보고 있는 달을 띄운다.
   * IntersectionObserver 의 entries 에는 "교차 상태가 바뀐" 항목만 들어와서,
   * 스크롤 도중 아무 것도 바뀌지 않으면 갱신이 누락된다. 스크롤 위치로 직접 계산한다.
   */
  const syncVisibleYm = useCallback(() => {
    const box = scrollRef.current
    if (!box) return
    const line = box.scrollTop + box.clientHeight / 2 // 반 넘게 보이는 달
    let current: string | null = null
    box.querySelectorAll<HTMLElement>('[data-ym]').forEach(el => {
      if (el.offsetTop <= line) current = el.dataset.ym ?? null
    })
    if (current) setVisibleYm(current)
  }, [])

  useEffect(() => {
    const box = scrollRef.current
    if (!box) return

    // requestAnimationFrame 으로 미루면, 달이 붙어 이 이펙트가 다시 도는 순간
    // cleanup 이 예약된 프레임을 취소해 그 스크롤의 헤더 갱신이 통째로 날아간다.
    // 섹션이 몇 개뿐이라 바로 계산해도 싸다.
    // 달 붙이기는 멈춘 뒤에 — 넘어가는 중에 위쪽에 붙이면 움직임이 끊긴다.
    let still = 0
    const onScroll = () => {
      syncVisibleYm()
      window.clearTimeout(still)
      still = window.setTimeout(checkEdges, 140)
    }
    box.addEventListener('scroll', onScroll, { passive: true })
    // 달이 붙은 직후에도 한 번 더 본다. 화면보다 내용이 짧으면 스크롤이 안 나기 때문.
    onScroll()
    return () => {
      window.clearTimeout(still)
      box.removeEventListener('scroll', onScroll)
    }
  }, [syncVisibleYm, checkEdges, months])

  // 창 크기가 바뀌면 칸 높이를 다시 재고, 보던 달에 그대로 붙어 있게 한다
  useEffect(() => {
    const box = scrollRef.current
    if (!box) return
    const ro = new ResizeObserver(() => {
      setBoxH(box.clientHeight)
      const el = box.querySelector<HTMLElement>(`[data-ym="${visibleRef.current}"]`)
      if (el) box.scrollTop = el.offsetTop
    })
    ro.observe(box)
    return () => ro.disconnect()
  }, [])

  const goTo = (ym: string) => {
    const el = scrollRef.current?.querySelector<HTMLElement>(`[data-ym="${ym}"]`)
    if (el && scrollRef.current) scrollRef.current.scrollTo({ top: el.offsetTop, behavior: 'smooth' })
    else router.push(`/admin/schedule?ym=${ym}`)
  }

  const [year, mon] = visibleYm.split('-')
  const wide = dialog?.mode === 'create' || dialog?.mode === 'edit' || dialog?.mode === 'leave'
  const leave = months.find(m => m.ym === visibleYm)?.leave ?? months[0].leave

  const onDialogDone = (dates?: string[]) => {
    close()
    if (dates?.length) void reloadDates(dates)
  }

  return (
    <div className="ad-page">
      <PageHead
        title={
          <span className="flex items-center gap-1">
            {/* 폭 고정 — 달이 바뀌어도 화살표가 안 움직인다 */}
            <span className="tabular-nums sm:min-w-[5.9em]">
              {year}년 {Number(mon)}월
            </span>
            {([['지난달', -1, 'rotate-90'], ['다음 달', 1, '-rotate-90']] as const).map(([label, n, turn]) => (
              <button key={label} onClick={() => goTo(shiftYm(visibleYm, n))} aria-label={label} className="ad-ib">
                <svg viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" className={`size-4 ${turn}`} aria-hidden>
                  <path d="m4 6 4 4 4-4" />
                </svg>
              </button>
            ))}
          </span>
        }
      >
        <Button variant="ghost" onClick={() => goTo(todayIso.slice(0, 7))} className="max-sm:!hidden">오늘</Button>
        <Button variant="ghost" onClick={() => setDialog({ mode: 'timelines' })} className="min-[1000px]:!hidden">타임라인</Button>
        <Button variant="ghost" onClick={() => setDialog({ mode: 'meal', meal: null, date: todayIso })} className="max-sm:!hidden">식단</Button>
        <Button onClick={() => setDialog({ mode: 'create', date: todayIso })}>새 일정</Button>
      </PageHead>

      <div className="admin-schedule-frame" data-detail={dialog ? (wide ? 'wide' : '') : undefined}>
        <div className="ad-cal">
          <div className="ad-chips">
            {categories.map(c => (
              <button key={c.id} type="button" onClick={() => toggleKind(c.id)} aria-pressed={!off.has(c.id)} className={`ad-chip ${EVENT_COLOR[c.color].chip} ${off.has(c.id) ? 'off' : ''}`}>{c.name}</button>
            ))}
            <button type="button" onClick={() => toggleKind('meal')} aria-pressed={!off.has('meal')} className={`ad-chip bg-emerald-500/15 text-emerald-200 ${off.has('meal') ? 'off' : ''}`}>식단</button>
            <button type="button" onClick={() => setDialog({ mode: 'leave' })} className="glass-btn ml-auto !gap-2.5">
              휴가
              {leave.people.map(p => (
                <span key={p.name} className="font-medium">
                  {p.name} <b className="font-semibold text-ink tabular-nums">{p.left}</b>
                </span>
              ))}
            </button>
          </div>

          <div className="grid shrink-0 grid-cols-7 border-b border-line">
            {WEEKDAYS.map((w, i) => (
              <div key={w} className={`px-2 py-2 text-[12px] font-medium ${i === 0 ? 'text-red-400' : i === 6 ? 'text-blue-400' : 'text-ink-muted'}`}>
                {w}
              </div>
            ))}
          </div>

          {/* offsetTop 이 이 박스 기준이 되도록 relative 를 준다 (스크롤 위치 계산에 쓰인다) */}
          <div ref={scrollRef} className="relative min-h-0 flex-1 snap-y snap-mandatory [scrollbar-width:none] overflow-y-auto overscroll-contain [&::-webkit-scrollbar]:hidden">
            {months.map(m => (
              <MonthGrid
                key={m.ym}
                month={m}
                off={off}
                boxH={boxH}
                onCreate={date => setDialog({ mode: 'create', date })}
                onEdit={e => setDialog({ mode: 'edit', event: e })}
                onDay={cell => setDialog({ mode: 'day', cell })}
                onMeal={(meal, date) => setDialog({ mode: 'meal', meal, date })}
                onDropChip={handleDropChip}
              />
            ))}
          </div>
        </div>

        {/* 경계 바: 끌면 달력·타임라인 폭이 같이 조절된다 */}
        <div
          role="separator"
          aria-label="타임라인 폭 조절"
          onPointerDown={onBarPointerDown}
          onPointerMove={onBarPointerMove}
          onPointerUp={onBarPointerUp}
          className="ad-cal-bar max-[999px]:hidden"
        />
        <aside data-timeline-panel style={{ width: panelW }} className="ad-cal-side flex flex-col max-[999px]:hidden">
          <TimelinePanel timelines={timelines} admins={admins} statuses={timelineStatuses} onChanged={onTimelinesChanged} />
        </aside>
      </div>

      {dialog && (
        <Modal
          onClose={() => {
            // 일정 편집 중이면 남은 자동 저장을 흘려보낸 뒤 닫는다.
            if (dialogCloseRef.current) dialogCloseRef.current()
            else close()
          }}
          wide={wide}
        >
          {dialog.mode === 'day' && (
            <DayDetail
              cell={dialog.cell}
              onClose={close}
              onEdit={e => setDialog({ mode: 'edit', event: e })}
              onCreate={() => setDialog({ mode: 'create', date: dialog.cell.date })}
              onMeal={meal => setDialog({ mode: 'meal', meal, date: dialog.cell.date })}
            />
          )}
          {dialog.mode === 'meal' && (
            <MealForm key={dialog.meal?.id ?? dialog.date} meal={dialog.meal} date={dialog.date} onDone={onDialogDone} />
          )}
          {dialog.mode === 'timelines' && (
            <div className="p-1">
              <TimelinePanel timelines={timelines} admins={admins} statuses={timelineStatuses} onChanged={onTimelinesChanged} />
            </div>
          )}
          {dialog.mode === 'leave' && (
            <LeavePanel
              leave={leave}
              onClose={close}
              onUse={(name, year) => setDialog({ mode: 'create', date: todayIso.startsWith(`${year}`) ? todayIso : firstWorkday(year), leave: name })}
              onOpen={async (id, date) => {
                const find = (ms: MonthData[]) => ms.flatMap(m => m.cells).flatMap(c => c.events).find(e => e.id === id)
                const event = find(months) ?? find([await loadScheduleMonth(date.slice(0, 7))])   // 아직 안 받은 달이면 받아서 연다
                if (event) setDialog({ mode: 'edit', event })
              }}
            />
          )}
          {(dialog.mode === 'create' || dialog.mode === 'edit') && (
            <EventDialog
              key={dialog.mode === 'edit' ? dialog.event.id : dialog.date + (dialog.leave ?? '')}
              leave={dialog.mode === 'create' ? dialog.leave : undefined}
              people={leave.people.map(p => p.name)}
              event={dialog.mode === 'edit' ? dialog.event : null}
              date={dialog.mode === 'create' ? dialog.date : dialog.event.event_date}
              categories={categories}
              closeRef={dialogCloseRef}
              onDone={onDialogDone}
              onLeft={reloadDates}
            />
          )}
        </Modal>
      )}
    </div>
  )
}

/** 그 해 첫 평일(1월 1일은 공휴일이라 휴가로 세지 않는다) */
function firstWorkday(year: number) {
  let day = `${year}-01-02`
  while ([0, 6].includes(new Date(`${day}T00:00:00Z`).getUTCDay())) day = addDays(day, 1)
  return day
}

/**
 * 딤 레이어가 캘린더 영역에만 갇히지 않도록 body 로 포털한다.
 * 조상 중 하나라도 transform 을 갖고 있으면 position:fixed 의 기준이 뷰포트가 아니게 된다.
 */
function Modal({ children, onClose, wide }: { children: React.ReactNode; onClose: () => void; wide?: boolean }) {
  const [mounted, setMounted] = useState(false)
  useEffect(() => setMounted(true), [])
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => e.key === 'Escape' && onClose()
    document.addEventListener('keydown', onKey)
    return () => document.removeEventListener('keydown', onKey)
  }, [onClose])
  if (!mounted) return null

  return createPortal(
    <div
      role="dialog"
      aria-modal="true"
      className="admin-overlay fixed inset-0 z-[60] flex items-center justify-center p-3 sm:p-6"
      onClick={e => e.target === e.currentTarget && onClose()}
    >
      <div
        className={`admin-dialog ${wide ? 'wide' : ''} animate-fade-up max-h-[90dvh] w-full overflow-y-auto ${
          wide ? 'max-w-[720px]' : 'max-w-[440px] px-5 py-4'
        }`}
      >
        {children}
      </div>
    </div>,
    document.body,
  )
}

function DayDetail({
  cell,
  onClose,
  onEdit,
  onCreate,
  onMeal,
}: {
  cell: DayCell
  onClose: () => void
  onEdit: (e: ScheduleEvent) => void
  onCreate: () => void
  onMeal: (meal: MealEntry | null) => void
}) {
  return (
    <>
      <div className="mb-4 flex items-center justify-between">
        <h3 className="text-[17px] font-semibold text-ink">{Number(cell.date.slice(5, 7))}월 {Number(cell.date.slice(8))}일</h3>
        <button onClick={onClose} aria-label="닫기" className="ad-ib">
          <Icon name="x" className="size-4" />
        </button>
      </div>

      <div className="flex max-h-[320px] flex-col gap-1 overflow-y-auto">
        {cell.events.length === 0 && cell.tasks.length === 0 && cell.meals.length === 0 && (
          <p className="py-6 text-center text-sm text-ink-muted">비어 있어요</p>
        )}
        {cell.events.map(e => (
          <EventChip key={e.id} event={e} onClick={() => onEdit(e)} />
        ))}
        {cell.meals.map(m => (
          <MealChip key={m.id} meal={m} onClick={() => onMeal(m)} />
        ))}
        {cell.tasks.map(t => (
          <TaskChip key={t.id} task={t} />
        ))}
      </div>

      <div className="mt-4 flex gap-2">
        <Button variant="ghost" onClick={onCreate} className="flex-1">
          <Icon name="plus" className="size-4" />
          일정
        </Button>
        <Button variant="ghost" onClick={() => onMeal(null)} className="flex-1">
          <Icon name="food" className="size-4" />
          식단
        </Button>
      </div>
    </>
  )
}

/** 편집 중인 일정의 본문을 자동 저장하고, 상대가 저장한 내용을 폴링으로 받아온다. */
function useCollaborativeBody(event: ScheduleEvent) {
  const { setTypingOn } = usePresence()
  const [html, setHtml] = useState(event.body_html ?? '')
  const [remoteHtml, setRemoteHtml] = useState<string | null>(null)
  const [savedAt, setSavedAt] = useState<string | null>(null)

  const htmlRef = useRef(html)
  htmlRef.current = html
  const lastSyncedRef = useRef(event.updated_at ?? '')
  const saveTimer = useRef<ReturnType<typeof setTimeout> | null>(null)

  const onChange = useCallback(
    (next: string) => {
      setHtml(next)
      setTypingOn(event.id)
      if (saveTimer.current) clearTimeout(saveTimer.current)
      saveTimer.current = setTimeout(async () => {
        const at = await autosaveEventBody(event.id, htmlRef.current)
        lastSyncedRef.current = at
        setSavedAt(at)
      }, 1200)
    },
    [event.id, setTypingOn],
  )

  useEffect(() => {
    const id = setInterval(async () => {
      const remote = await fetchEventBody(event.id)
      if (!remote || remote.updatedAt <= lastSyncedRef.current) return
      lastSyncedRef.current = remote.updatedAt
      setRemoteHtml(remote.html)
      setHtml(remote.html)
    }, 3000)
    return () => clearInterval(id)
  }, [event.id])

  useEffect(() => () => setTypingOn(null), [setTypingOn])

  return { html, remoteHtml, savedAt, onChange }
}

function PropertyRow({ icon, label, children }: { icon: React.ReactNode; label: string; children: React.ReactNode }) {
  return (
    <div className="flex items-start gap-3 py-1">
      <div className="flex w-[74px] shrink-0 items-center gap-1.5 pt-2.5 text-[13px] text-ink-muted">
        {icon}
        {label}
      </div>
      <div className="min-w-0 flex-1">{children}</div>
    </div>
  )
}

const bareInput = 'glass-input'

/**
 * 팝업을 여는 순간 초안이 저장되고(제목은 알아서 지어진다),
 * 이후의 모든 입력은 자동 저장된다. 저장 버튼이 없다.
 */
function EventDialog({
  event,
  date,
  leave,
  people,
  categories,
  closeRef,
  onDone,
  onLeft,
}: {
  event: ScheduleEvent | null
  date: string
  /** 휴가로 새로 만들 때 쓰는 사람 */
  leave?: string
  people: string[]
  categories: EventCategory[]
  closeRef: React.MutableRefObject<(() => void) | null>
  /** 닫힌 뒤 다시 그려야 할 날짜들 */
  onDone: (dates?: string[]) => void
  /** 닫지 않고 다른 일정으로 넘어갔을 때 다시 그릴 날짜들 */
  onLeft: (dates: string[]) => void
}) {
  const [ev, setEv] = useState<ScheduleEvent | null>(event)
  const started = useRef(false)

  // 새 일정: 여는 순간 초안을 만든다. (StrictMode 의 이중 마운트에도 한 번만)
  useEffect(() => {
    if (ev || started.current) return
    started.current = true
    void createEventDraft(date, leave).then(setEv)
  }, [ev, date, leave])

  if (!ev) {
    return (
      <div className="flex h-[300px] flex-col items-center justify-center gap-3 text-sm text-ink-muted">
        <Icon name="refresh" className="size-5 animate-spin" />
        일정을 만드는 중…
      </div>
    )
  }

  return <EventForm key={ev.id} event={ev} isNew={!event} people={people} categories={categories} closeRef={closeRef} onDone={onDone} onLeft={onLeft} />
}

function EventForm({
  event,
  isNew,
  people,
  categories,
  closeRef,
  onDone,
  onLeft,
}: {
  event: ScheduleEvent
  isNew: boolean
  people: string[]
  categories: EventCategory[]
  closeRef: React.MutableRefObject<(() => void) | null>
  onDone: (dates?: string[]) => void
  onLeft: (dates: string[]) => void
}) {
  const [title, setTitle] = useState(event.title)
  const [eventDate, setEventDate] = useState(event.event_date)
  const [endDate, setEndDate] = useState(event.end_date ?? '')
  const [eventTime, setEventTime] = useState(event.event_time ?? '')
  const [categoryId, setCategoryId] = useState<string>(event.category_id ? String(event.category_id) : '')
  const [leaveOf, setLeaveOf] = useState(event.leave_of) // null = 제목·카테고리를 보고 저절로
  const [metaSaved, setMetaSaved] = useState(false)
  const active = categories.find(c => String(c.id) === categoryId)
  const who = leaveWho({ title, category: active?.name ?? null, leaveOf }, people)

  // 디바운스 타이머가 항상 최신 값을 저장하도록 ref 로도 들고 있는다.
  const metaRef = useRef({ title, eventDate, endDate, eventTime, categoryId, leaveOf })
  metaRef.current = { title, eventDate, endDate, eventTime, categoryId, leaveOf }
  const touched = useRef(new Set(spanDates(event.event_date, event.end_date)))
  const dirty = useRef(false)
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null)
  const leftRef = useRef(onLeft)
  leftRef.current = onLeft

  const flush = useCallback(async () => {
    if (timer.current) {
      clearTimeout(timer.current)
      timer.current = null
    }
    if (!dirty.current) return
    dirty.current = false
    const m = metaRef.current
    if (!m.eventDate) return
    const end = endDateOf(m.eventDate, m.endDate)
    for (const d of spanDates(m.eventDate, end)) touched.current.add(d)
    await autosaveEventMeta(event.id, {
      title: m.title,
      event_date: m.eventDate,
      end_date: end,
      event_time: m.eventTime || null,
      category_id: m.categoryId ? Number(m.categoryId) : null,
      leave_of: m.leaveOf,
    })
    setMetaSaved(true)
    leftRef.current([...touched.current]) // 판이 옆에 떠 있는 채로 달력·남은 휴가가 바로 따라온다
  }, [event.id])

  const scheduleSave = useCallback(() => {
    dirty.current = true
    if (timer.current) clearTimeout(timer.current)
    timer.current = setTimeout(() => void flush(), 600)
  }, [flush])

  const handleClose = useCallback(async () => {
    await flush()
    onDone()
  }, [flush, onDone])

  // 딤 클릭 / ESC 로 닫아도 남은 자동 저장을 마저 보낸다.
  useEffect(() => {
    closeRef.current = () => void handleClose()
    return () => {
      closeRef.current = null
    }
  }, [closeRef, handleClose])

  // PC 는 옆 판이라 연 채로 다른 날·다른 일정을 누를 수 있다. 그때도 남은 저장을 보낸다.
  useEffect(() => () => void flush(), [flush])

  const { html, remoteHtml, savedAt, onChange } = useCollaborativeBody(event)
  const { whoIsTyping } = usePresence()
  const typist = whoIsTyping(event.id)

  return (
    <>
      <div className="ad-detail-head sticky top-0 z-10 bg-[var(--sheet)]">
        <h2>{isNew ? '새 일정' : '일정'}</h2>
        {typist ? (
          <span className="mr-1 flex items-center gap-1.5 text-[12px] text-brand">
            <Avatar name={typist.name} url={typist.avatar_url} size="sm" />
            {typist.name}님이 입력 중…
          </span>
        ) : (
          (savedAt || metaSaved) && <span className="mr-1 text-[12px] text-ink-muted">저장됨</span>
        )}
        <button
          onClick={async () => {
            if (!window.confirm(`${title || '이 일정'}을 지울까요? 되돌릴 수 없어요.`)) return
            const fd = new FormData()
            fd.set('id', String(event.id))
            await deleteEvent(fd)
            onDone([...touched.current])
          }}
          aria-label="일정 지우기"
          className="ad-ib"
        >
          <Icon name="bin" className="size-4" />
        </button>
        <button onClick={() => void handleClose()} aria-label="닫기" className="ad-ib">
          <Icon name="x" className="size-4" />
        </button>
      </div>

      <div className="px-5 pt-2 pb-6">
        <input
          value={title}
          autoFocus
          onFocus={e => isNew && e.target.select()}
          onChange={e => {
            setTitle(e.target.value)
            scheduleSave()
          }}
          placeholder="제목 없음"
          aria-label="제목"
          className="mb-4 w-full bg-transparent text-[22px] leading-tight font-bold tracking-tight text-ink outline-none placeholder:text-ink-muted/50"
        />

        {/* 속성 */}
        <div className="mb-5 flex flex-col">
          <PropertyRow icon={<Icon name="calendar" className="size-3.5" />} label="시작일">
            <input
              type="date"
              aria-label="시작일"
              value={eventDate}
              onChange={e => {
                setEventDate(e.target.value)
                scheduleSave()
              }}
              // 다 고르고 나갈 때, 시작일보다 앞서게 된 종료일은 비운다(저장도 하루짜리로 된다)
              onBlur={() => endDate && eventDate && endDate <= eventDate && setEndDate('')}
              className={bareInput}
            />
          </PropertyRow>

          <PropertyRow icon={<Icon name="calendar" className="size-3.5" />} label="종료일">
            <div className="flex items-center gap-1">
              <input
                type="date"
                aria-label="종료일"
                value={endDate}
                min={eventDate || undefined}
                onChange={e => {
                  setEndDate(e.target.value)
                  scheduleSave()
                }}
                className={bareInput}
              />
              {endDate && (
                <button
                  onClick={() => {
                    setEndDate('')
                    scheduleSave()
                  }}
                  aria-label="종료일 지우기"
                  className="shrink-0 rounded-md p-1.5 text-ink-muted transition hover:bg-hover hover:text-ink"
                >
                  <Icon name="x" className="size-3.5" />
                </button>
              )}
            </div>
          </PropertyRow>

          <PropertyRow icon={<Icon name="clock" className="size-3.5" />} label="시간">
            <input
              type="time"
              value={eventTime}
              onChange={e => {
                setEventTime(e.target.value)
                scheduleSave()
              }}
              className={bareInput}
            />
          </PropertyRow>

          <PropertyRow icon={<Icon name="user" className="size-3.5" />} label="휴가">
            <div className="flex flex-wrap gap-1.5 py-0.5">
              {people.map(name => (
                <button
                  key={name}
                  type="button"
                  aria-pressed={who.includes(name)}
                  onClick={() => {
                    const next = toggleLeave(who, name, people)
                    // 제목을 아직 안 고쳤으면 '정훈 휴가'로 맞춘다
                    if (next !== NOT_LEAVE && ((isNew && title === event.title) || title === leaveTitle(who))) setTitle(leaveTitle(next.split(',')))
                    setLeaveOf(next)
                    scheduleSave()
                  }}
                  className="glass-btn"
                >
                  {name}
                </button>
              ))}
            </div>
          </PropertyRow>

          <PropertyRow icon={<Icon name="tag" className="size-3.5" />} label="카테고리">
            <div className="flex items-center gap-2">
              <select
                value={categoryId}
                onChange={e => {
                  setCategoryId(e.target.value)
                  scheduleSave()
                }}
                className={bareInput}
              >
                <option value="">미지정</option>
                {categories.map(c => (
                  <option key={c.id} value={c.id}>
                    {c.name}
                  </option>
                ))}
              </select>
            </div>
          </PropertyRow>
        </div>

        <div className="mb-5 border-t border-line" />

        {/* 본문 */}
        <RichEditor initialHtml={event.body_html ?? ''} remoteHtml={remoteHtml} onChange={onChange} seamless />
      </div>
    </>
  )
}
