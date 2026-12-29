'use client'

import { useEffect, useState } from 'react'
import { loadLeaveReport } from '@/app/admin/actions'
import type { LeaveReport, LeaveYear } from '@/lib/leave'
import { EVENT_COLOR, type EventColor } from '@/lib/types'
import Icon from './Icon'
import { Button } from './ui'

const MONTHS = Array.from({ length: 12 }, (_, i) => `${i + 1}`)
const DAYS = ['월', '화', '수', '목', '금']
const WEEK = ['일', '월', '화', '수', '목', '금', '토']

const day = (iso: string) => `${Number(iso.slice(5, 7))}월 ${Number(iso.slice(8, 10))}일`
const span = (a: string, b: string) => (a === b ? day(a) : `${day(a)} – ${day(b)}`)

/** 휴가 — 한 사람 1년 12개. 쓴 날과 남은 수, 쉰 날 분석 */
export default function LeavePanel({ leave, onClose, onUse, onOpen }: {
  leave: LeaveYear
  onClose: () => void
  onUse: (name: string, year: number) => void
  onOpen: (id: number, date: string) => void
}) {
  const [year, setYear] = useState(leave.year)
  const [report, setReport] = useState<LeaveReport | null>(null)

  // 일정이 바뀌면(leave 가 새로 오면) 다시 센다
  useEffect(() => {
    let live = true
    loadLeaveReport(year).then(r => live && setReport(r)).catch(() => {})
    return () => { live = false }
  }, [year, leave])

  const years = report?.years ?? [leave.year]
  const people = report?.people ?? []
  const used = people.some(p => p.months.some(n => n > 0)) // 아무도 안 쓴 해는 빈 그래프를 그리지 않는다
  const top = Math.max(1, ...people.flatMap(p => p.months))
  const topDay = Math.max(1, ...people.flatMap(p => p.weekdays))
  const kindTop = Math.max(1, ...(report?.kinds.map(k => k.count) ?? []))

  return (
    <div className="px-5 py-4 sm:px-6">
      <div className="mb-4 flex items-center gap-3">
        <h3 className="text-[17px] font-semibold text-ink">휴가</h3>
        {years.length > 1 && (
          <select aria-label="해" value={year} onChange={e => setYear(Number(e.target.value))} className="input !h-8 !w-auto !py-0 !text-[14px] tabular-nums">
            {years.map(y => <option key={y} value={y}>{y}년</option>)}
          </select>
        )}
        <button onClick={onClose} aria-label="닫기" className="ad-ib ml-auto">
          <Icon name="x" className="size-4" />
        </button>
      </div>

      {!report ? (
        <div className="h-[420px]" aria-busy />
      ) : (
        <>
          <div className="grid gap-x-8 gap-y-2 sm:grid-cols-2">
            {people.map(p => (
              <section key={p.name} className="flex min-w-0 flex-col pb-4">
                <div className="flex items-baseline gap-2">
                  <span className="text-[15px] font-semibold text-ink">{p.name}</span>
                  <span className="ml-auto text-[13px] text-ink-muted tabular-nums">
                    <b className={`text-[22px] font-semibold ${p.left < 0 ? 'text-red-400' : 'text-ink'}`}>{p.left}</b> / {p.total}개 남음
                  </span>
                </div>
                <div className="mt-2 flex gap-[3px]" aria-hidden>
                  {Array.from({ length: p.total }, (_, i) => (
                    <span key={i} className={`h-2 flex-1 rounded-full ${i < p.left ? EVENT_COLOR[p.color].dot : 'bg-[var(--fill)]'}`} />
                  ))}
                </div>

                <dl className="mt-4 flex flex-col gap-1.5 text-[13px]">
                  {p.rested.total + p.worked > 0 && (
                    <>
                      <Line label="쉰 날" note={`휴가 ${p.rested.leave} · 주말 ${p.rested.weekend} · 공휴일 ${p.rested.holiday}`}>{p.rested.total}일</Line>
                      <Line label="일한 날">{p.worked}일</Line>
                    </>
                  )}
                  <Line label="가장 길게 쉰 때" note={p.longest && span(p.longest.start, p.longest.end)}>{p.longest ? `${p.longest.days}일` : '없음'}</Line>
                  <Line label="마지막 휴가" note={p.last && day(p.last.date)}>{!p.last ? '없음' : p.last.days ? `${p.last.days}일 전` : '오늘'}</Line>
                  <Line label="다음 휴가" note={p.next && day(p.next.date)}>{p.next ? `${p.next.days}일 뒤` : '없음'}</Line>
                </dl>

                {used && (
                  <>
                    <Columns title="월별" values={p.months} labels={MONTHS} unit="월" top={top} color={p.color} />
                    <Columns title="요일별" values={p.weekdays} labels={DAYS} unit="요일" top={topDay} color={p.color} />
                  </>
                )}

                {p.uses.length > 0 && (
                  <ul className="mt-4 flex flex-col border-t border-line pt-2">
                    {p.uses.map(u => (
                      <li key={u.id}>
                        <button onClick={() => onOpen(u.id, u.start)} className="-mx-1.5 flex w-[calc(100%+12px)] items-center gap-2 rounded-lg px-1.5 py-1.5 text-left text-[13px] text-ink-soft transition hover:bg-hover">
                          <span className="min-w-0 flex-1 truncate font-medium text-ink">{u.title}</span>
                          <span className="shrink-0 text-ink-muted tabular-nums">{span(u.start, u.end)}</span>
                          <span className="w-7 shrink-0 text-right tabular-nums">{u.days}개</span>
                        </button>
                      </li>
                    ))}
                  </ul>
                )}
                <Button variant="ghost" onClick={() => onUse(p.name, year)} className="mt-3 self-start">휴가 쓰기</Button>
              </section>
            ))}
          </div>

          {report.together.length > 0 && (
            <section className="ad-sec">
              <h4 className="ad-sec-t">같이 쉰 날 <em className="tabular-nums">{report.together.length}일</em></h4>
              <p className="text-[13px] leading-6 text-ink-soft tabular-nums">
                {report.together.map(d => `${day(d)} (${WEEK[new Date(`${d}T00:00:00Z`).getUTCDay()]})`).join(', ')}
              </p>
            </section>
          )}

          {report.kinds.length > 0 && (
            <section className="ad-sec">
              <h4 className="ad-sec-t">일정 종류 <em className="tabular-nums">{report.kinds.reduce((n, k) => n + k.count, 0)}건</em></h4>
              <ul className="flex flex-col gap-2">
                {report.kinds.map(k => (
                  <li key={k.name} className="grid grid-cols-[84px_1fr] items-center gap-3 text-[13px]">
                    <span className="truncate text-ink-soft">{k.name}</span>
                    <span className="flex items-center gap-2">
                      <span className="h-3 rounded-r-[4px] bg-brand" style={{ width: `calc((100% - 36px) * ${k.count / kindTop})` }} />
                      <span className="text-ink tabular-nums">{k.count}</span>
                    </span>
                  </li>
                ))}
              </ul>
            </section>
          )}
        </>
      )}
    </div>
  )
}

/** 이름 · 값, 자세한 것은 이름 옆 흐린 글(좁으면 아랫줄) */
function Line({ label, note, children }: { label: string; note?: string | null; children: React.ReactNode }) {
  return (
    <div className="flex items-start justify-between gap-3 leading-5">
      <div className={`flex min-w-0 flex-col ${note === undefined ? '' : 'min-h-10'}`}>
        <dt className="text-ink-soft">{label}</dt>
        {note && <dd className="text-[12px] text-ink-muted tabular-nums">{note}</dd>}
      </div>
      <dd className="shrink-0 font-semibold text-ink tabular-nums">{children}</dd>
    </div>
  )
}

/** 세로 막대 — 한 사람 색 하나, 0 이 아닌 칸 위에만 숫자. 두 사람의 높이 기준(top)은 같다 */
function Columns({ title, values, labels, unit, top, color }: { title: string; values: number[]; labels: string[]; unit: string; top: number; color: EventColor }) {
  return (
    <figure className="mt-4">
      <figcaption className="mb-1 text-[13px] text-ink-muted">{title}</figcaption>
      <ol className="flex">
        {values.map((v, i) => (
          <li key={i} aria-label={`${labels[i]}${unit} ${v}개`} title={`${labels[i]}${unit} ${v}개`} className="flex min-w-0 flex-1 flex-col items-center rounded-md transition hover:bg-hover">
            <span className="flex h-[76px] w-full flex-col items-center justify-end border-b border-line">
              {v > 0 && <span className="text-[12px] leading-4 text-ink tabular-nums">{v}</span>}
              {v > 0 && <span className={`w-[56%] max-w-[18px] rounded-t-[4px] ${EVENT_COLOR[color].dot}`} style={{ height: Math.max(4, Math.round((v / top) * 56)) }} />}
            </span>
            <span className="py-1 text-[11px] text-ink-muted tabular-nums">{labels[i]}</span>
          </li>
        ))}
      </ol>
    </figure>
  )
}
