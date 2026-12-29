'use client'

import { useCallback, useEffect, useMemo, useState } from 'react'
import { toast } from 'sonner'
import Icon from './Icon'
import Mark from './Mark'
import Markdown from './Markdown'
import PageHead from './PageHead'
import { Copy, Detail, F, Grp, Rows, Split, copyText } from './desk'
import { Button, Input, PageContainer, ProgressBar, Select, Textarea } from './ui'
import { addDays } from '@/lib/event-span'

type Can = Record<'accounts' | 'secrets' | 'calendar' | 'reports' | 'handover', boolean>
type Folder = { id: number; name: string; icon: string | null }
type Partner = { id: number; loginId: string; name: string; active: boolean; clientIds: number[]; can: Can; lastLoginAt: string | null }
type Home = { me: { name: string; owner: boolean; can: Can }; clients: Folder[]; partners?: Partner[] }
type Ev = { id: number; title: string; date: string; endDate: string | null; time: string | null; memo: string | null; by: string; editable: boolean }
type Report = {
  id: number; kind: 'weekly' | 'etc'; title: string; message: string | null; weekStart: string | null; dueDate: string | null; status: 'requested' | 'submitted'
  progress: number | null; done: string | null; next: string | null; issue: string | null; partnerName: string; requestedBy: string | null; requestedAt: string | null; submittedAt: string | null; editable: boolean
}
type Account = { id: number; categoryLabel: string; label: string; url: string | null; username: string | null; password: string | null; memo: string | null }
type Call = <T>(method: string, path: string, body?: unknown) => Promise<T>
type Tab = 'people' | 'accounts' | 'calendar' | 'reports' | 'handover'

const CAN: [keyof Can, string][] = [['accounts', '계정 목록'], ['secrets', '비밀번호 · 메모'], ['calendar', '캘린더'], ['reports', '진행 보고'], ['handover', '인수인계']]
const TAB: Record<Tab, string> = { people: '전달한 계정', accounts: '계정', calendar: '캘린더', reports: '진행 보고', handover: '인수인계' }
const seoul = () => new Date(Date.now() + 9 * 3_600_000).toISOString().slice(0, 10)
const md = (d: string) => `${Number(d.slice(5, 7))}월 ${Number(d.slice(8, 10))}일`
// 서버와 브라우저가 똑같이 적도록 직접 만든다
const when = (t: string | null) => {
  if (!t) return ''
  const k = new Date(new Date(t).getTime() + 9 * 3_600_000).toISOString()
  return `${md(k)} ${k.slice(11, 16)}`
}
const fail = (e: unknown) => void toast.error((e as Error).message || '잠시 후 다시 시도해 주세요.')

/** 협업 — base 가 /api/admin/collab 이면 사내, /api/partner 면 전달받은 사람 */
export default function Collab({ base, home: first }: { base: string; home: Home }) {
  const inside = Boolean(first.partners)
  const [home, setHome] = useState(first)
  const [client, setClient] = useState(() => (first.partners?.find(p => p.clientIds.length)?.clientIds[0] ?? first.clients[0]?.id) || 0)
  const tabs = (inside ? (['people', 'calendar', 'reports', 'handover'] as Tab[]) : (['accounts', 'calendar', 'reports', 'handover'] as const).filter(t => home.me.can[t])).map(id => ({ id, label: TAB[id] }))
  const [tab, setTab] = useState<Tab>(tabs[0]?.id ?? 'calendar')

  const call = useCallback<Call>(async (method, path, body) => {
    const res = await fetch(`${base}/${path}`, { method, headers: { 'content-type': 'application/json' }, body: body === undefined ? undefined : JSON.stringify(body) })
    if (res.status === 401) location.reload()
    const data = await res.json().catch(() => ({}))
    if (!res.ok) throw new Error(data.error ?? '잠시 후 다시 시도해 주세요.')
    return data
  }, [base])
  const reload = async () => setHome(await call<Home>('GET', 'home'))

  const folder = home.clients.find(c => c.id === client)
  const pick = home.clients.length > 1 && (
    <Grp title="폴더"><Rows items={home.clients.map(c => ({ id: String(c.id), label: c.name, icon: c.icon }))} now={String(client)} onPick={id => setClient(Number(id))} /></Grp>
  )
  const p = { call, client, pick, me: home.me, inside }
  const leave = async () => {
    await call('POST', 'logout').catch(() => null)
    location.href = '/partner/login'
  }

  return (
    <PageContainer>
      <PageHead title={inside ? '협업' : <span className="flex items-center gap-2.5"><Mark name={folder?.name ?? '?'} icon={folder?.icon} className="sm !mx-0" />{folder?.name ?? '협업'}</span>} tabs={tabs} now={tab} onTab={t => setTab(t as Tab)}>
        {!inside && (
          <>
            <span className="text-[13px] text-ink-muted max-[480px]:hidden">{home.me.name}</span>
            <button type="button" onClick={leave} aria-label="로그아웃" title="로그아웃" className="ad-ib"><Icon name="exit" className="size-4" /></button>
          </>
        )}
      </PageHead>
      {tab === 'people' ? <People home={home} call={call} reload={reload} />
        : !client || !tabs.length ? <div className="ad-empty">볼 수 있는 폴더가 없어요</div>
        : tab === 'accounts' ? <Accounts key={client} {...p} />
        : tab === 'calendar' ? <Calendar key={client} {...p} />
        : tab === 'reports' ? <Reports key={client} {...p} partners={home.partners ?? []} />
        : <Handover key={client} {...p} name={folder?.name ?? ''} />}
    </PageContainer>
  )
}

type P = { call: Call; client: number; pick: React.ReactNode; me: Home['me']; inside: boolean }

/** 불러오기 + 다시 보기(화면으로 돌아올 때) */
function useLoad<T>(call: Call, path: string) {
  const [data, setData] = useState<T | null>(null)
  const load = useCallback(() => call<T>('GET', path).then(setData).catch(fail), [call, path])
  useEffect(() => {
    void load()
    const seen = () => document.visibilityState === 'visible' && void load()
    document.addEventListener('visibilitychange', seen)
    return () => document.removeEventListener('visibilitychange', seen)
  }, [load])
  return [data, load] as const
}

// ─────────── 전달한 계정

function People({ home, call, reload }: { home: Home; call: Call; reload: () => Promise<void> }) {
  const [open, setOpen] = useState<Partner | 'new' | null>(null)
  const [given, setGiven] = useState<{ loginId: string; password: string } | null>(null)
  const list = home.partners ?? []
  const names = (p: Partner) => home.clients.filter(c => p.clientIds.includes(c.id)).map(c => c.name).join(' · ')
  const close = () => { setOpen(null); setGiven(null) }
  return (
    <Split detail={open && <PartnerForm key={open === 'new' ? 0 : open.id} it={open === 'new' ? null : open} home={home} call={call} given={given} setGiven={setGiven} onDone={async p => { await reload(); setOpen(p) }} onClose={close} />}>
      <div className="ad-count"><b>{list.length}</b>명{home.me.owner && <Button type="button" onClick={() => { setGiven(null); setOpen('new') }}>계정 만들기</Button>}</div>
      {!list.length ? <div className="ad-empty">전달한 계정이 없어요</div> : (
        <table className="ad-table">
          <thead><tr><th>이름</th><th>볼 수 있는 폴더</th><th data-p="3">화면</th><th data-p="2" style={{ width: 130 }}>마지막 접속</th></tr></thead>
          <tbody>
            {list.map(p => (
              <tr key={p.id} data-on={open !== 'new' && open?.id === p.id ? '' : undefined} onClick={() => { if (home.me.owner) { setGiven(null); setOpen(p) } }}>
                <td><span className="ad-c1 b">{p.name}</span><span className="ad-c2">{p.loginId}</span></td>
                <td><span className="ad-c1">{names(p) || '—'}</span></td>
                <td data-p="3"><span className="ad-c2 two">{CAN.filter(([k]) => p.can[k]).map(([, l]) => l).join(', ')}</span></td>
                <td data-p="2"><span className="ad-c2">{p.active ? when(p.lastLoginAt) || '아직 없음' : '꺼 둠'}</span></td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </Split>
  )
}

function PartnerForm({ it, home, call, given, setGiven, onDone, onClose }: { it: Partner | null; home: Home; call: Call; given: { loginId: string; password: string } | null; setGiven: (v: { loginId: string; password: string } | null) => void; onDone: (p: Partner | null) => Promise<void>; onClose: () => void }) {
  const [name, setName] = useState(it?.name ?? '')
  const [loginId, setLoginId] = useState(it?.loginId ?? '')
  const [ids, setIds] = useState<number[]>(it?.clientIds ?? [])
  const [can, setCan] = useState<Can>(it?.can ?? { accounts: true, secrets: false, calendar: true, reports: true, handover: true })
  const [active, setActive] = useState(it?.active ?? true)
  const [busy, setBusy] = useState(false)
  const run = (f: () => Promise<void>) => async () => {
    setBusy(true)
    await f().catch(fail)
    setBusy(false)
  }
  const save = run(async () => {
    const body = { loginId, name, clientIds: ids, can, active }
    if (it) {
      const { partner } = await call<{ partner: Partner }>('PATCH', `partners/${it.id}`, body)
      await onDone(partner)
      toast.success('저장했어요')
    } else {
      const r = await call<{ partner: Partner; password: string }>('POST', 'partners', body)
      setGiven({ loginId: r.partner.loginId, password: r.password })
      await onDone(r.partner)
    }
  })
  const fresh = run(async () => {
    if (!it || !confirm('새 비밀번호를 만들까요? 지금 비밀번호와 로그인은 바로 끊겨요.')) return
    const { password } = await call<{ password: string }>('POST', `partners/${it.id}/password`)
    setGiven({ loginId: it.loginId, password })
  })
  const remove = run(async () => {
    if (!it || !confirm(`${it.name} 계정을 지울까요?`)) return
    await call('DELETE', `partners/${it.id}`)
    onClose()
    await onDone(null)
  })
  const flip = (id: number) => setIds(ids.includes(id) ? ids.filter(x => x !== id) : [...ids, id])
  return (
    <Detail title={it ? it.name : '계정 만들기'} onClose={onClose} onDelete={it ? remove : undefined} foot={<Button type="button" disabled={busy} onClick={save}>{it ? '저장' : '만들기'}</Button>}>
      {given && (
        <div className="ad-sec">
          <div className="ad-note">{`${location.origin}/partner\n아이디 ${given.loginId}\n비밀번호 ${given.password}`}</div>
          <div className="mt-2 flex items-center gap-2">
            <Button type="button" onClick={() => copyText(`${location.origin}/partner\n아이디: ${given.loginId}\n비밀번호: ${given.password}`)}>전달할 내용 복사</Button>
            <span className="text-[12.5px] text-ink-muted">비밀번호는 지금만 보여요</span>
          </div>
        </div>
      )}
      <div className="ad-sec ad-form">
        <F label="이름"><Input value={name} maxLength={20} onChange={e => setName(e.target.value)} /></F>
        <F label="아이디"><Input value={loginId} maxLength={20} disabled={Boolean(it)} autoCapitalize="none" autoComplete="off" onChange={e => setLoginId(e.target.value)} /></F>
      </div>
      <Pick title="볼 수 있는 폴더" items={home.clients.map(c => ({ id: c.id, label: c.name, icon: c.icon, on: ids.includes(c.id) }))} onFlip={id => flip(id as number)} />
      <Pick title="볼 수 있는 화면" items={CAN.filter(([k]) => k !== 'secrets' || can.accounts).map(([id, label]) => ({ id, label, on: can[id] }))} onFlip={k => setCan({ ...can, [k]: !can[k as keyof Can], ...(k === 'accounts' && { secrets: false }) })} />
      {it && (
        <div className="ad-sec flex gap-2">
          <Button type="button" disabled={busy} onClick={fresh}>새 비밀번호</Button>
          <Button type="button" aria-pressed={!active} onClick={() => setActive(!active)}>{active ? '계정 끄기' : '꺼 둠'}</Button>
        </div>
      )}
    </Detail>
  )
}

function Pick({ title, items, onFlip }: { title: string; items: { id: string | number; label: string; icon?: string | null; on: boolean }[]; onFlip: (id: string | number) => void }) {
  return (
    <div className="ad-sec">
      <h3 className="ad-sec-t">{title}</h3>
      <div className="ad-rows">
        {items.map(i => (
          <button key={i.id} type="button" role="checkbox" aria-checked={i.on} onClick={() => onFlip(i.id)} className={`ad-row ${i.on ? 'on' : ''}`}>
            <svg viewBox="0 0 16 16" width="14" height="14" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden><path d="m3.2 8.4 3 3 6.6-6.8" /></svg>
            {i.icon !== undefined && <Mark name={i.label} icon={i.icon} className="sm" />}
            <span>{i.label}</span>
          </button>
        ))}
      </div>
    </div>
  )
}

// ─────────── 계정(보기만)

function Accounts({ call, client, pick, me }: P) {
  const [data] = useLoad<{ accounts: Account[] }>(call, `accounts?client=${client}`)
  return (
    <Split ctl={pick}>
      {!data ? null : !data.accounts.length ? <div className="ad-empty">계정이 없어요</div> : (
        <table className="ad-table">
          <thead><tr><th>계정</th><th>아이디</th>{me.can.secrets && <><th>비밀번호</th><th data-p="3">메모</th></>}</tr></thead>
          <tbody>
            {data.accounts.map(a => (
              <tr key={a.id} style={{ cursor: 'default' }}>
                <td>
                  <span className="ad-c1 b">{a.label}</span>
                  <span className="ad-c2">{a.categoryLabel !== a.label && a.categoryLabel}{a.url && <>{a.categoryLabel !== a.label && ' · '}{/^https?:\/\//.test(a.url) ? <a href={a.url} target="_blank" rel="noreferrer" className="hover:underline">{a.url.replace(/^https?:\/\//, '')}</a> : a.url}</>}</span>
                </td>
                <td><Copy>{a.username}</Copy></td>
                {me.can.secrets && <><td><Copy className="ad-pw">{a.password}</Copy></td><td data-p="3"><span className="ad-c2 two">{a.memo}</span></td></>}
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </Split>
  )
}

// ─────────── 캘린더

type Draft = { id?: number; title: string; date: string; endDate: string; time: string; memo: string; by?: string; editable: boolean }

function Calendar({ call, client, pick }: P) {
  const today = seoul()
  const [ym, setYm] = useState(today.slice(0, 7))
  const [data, load] = useLoad<{ events: Ev[] }>(call, `calendar?client=${client}&ym=${ym}`)
  const [open, setOpen] = useState<Draft | null>(null)
  const move = (n: number) => {
    const [y, m] = ym.split('-').map(Number)
    setYm(new Date(Date.UTC(y, m - 1 + n, 1)).toISOString().slice(0, 7))
  }
  const weeks = useMemo(() => {
    const first = `${ym}-01`
    const start = addDays(first, -new Date(`${first}T00:00:00Z`).getUTCDay())
    const out: { days: string[]; bars: { e: Ev; from: number; to: number; lane: number }[] }[] = []
    for (let w = start; out.length < 4 || w.slice(0, 7) === ym; w = addDays(w, 7)) {
      const days = Array.from({ length: 7 }, (_, i) => addDays(w, i))
      const full: number[] = [] // 줄마다 어디까지 찼나
      const bars = (data?.events ?? [])
        .filter(e => e.date <= days[6] && (e.endDate ?? e.date) >= days[0])
        .sort((a, b) => a.date.localeCompare(b.date) || (b.endDate ?? b.date).localeCompare(a.endDate ?? a.date))
        .map(e => {
          const from = Math.max(0, days.indexOf(e.date)), last = days.indexOf(e.endDate ?? e.date), to = last < 0 ? 6 : last
          let lane = full.findIndex(x => x < from)
          if (lane < 0) lane = full.length
          full[lane] = to
          return { e, from, to, lane }
        })
      out.push({ days, bars })
    }
    return out
  }, [ym, data])
  const add = (date: string) => setOpen({ title: '', date, endDate: '', time: '', memo: '', editable: true })
  const done = async () => { setOpen(null); await load() }

  return (
    <Split ctl={pick} detail={open && <EventForm key={open.id ?? open.date} it={open} call={call} client={client} onDone={done} onClose={() => setOpen(null)} />}>
      <div className="cb-bar">
        <button type="button" onClick={() => move(-1)} aria-label="지난달" className="ad-ib"><Icon name="arrowLeft" className="size-4" /></button>
        <b>{Number(ym.slice(0, 4))}년 {Number(ym.slice(5))}월</b>
        <button type="button" onClick={() => move(1)} aria-label="다음 달" className="ad-ib"><Icon name="arrowRight" className="size-4" /></button>
        <Button type="button" className="ml-auto" onClick={() => setYm(today.slice(0, 7))}>오늘</Button>
        <Button type="button" onClick={() => add(ym === today.slice(0, 7) ? today : `${ym}-01`)}>일정 추가</Button>
      </div>
      <div className="cb-head">{['일', '월', '화', '수', '목', '금', '토'].map(d => <span key={d}>{d}</span>)}</div>
      {weeks.map(({ days, bars }) => (
        <div key={days[0]} className="cb-week">
          {days.map((d, i) => (
            <button key={d} type="button" onClick={() => add(d)} aria-label={`${md(d)} 일정 추가`} className="cb-day" style={{ gridColumn: i + 1 }} data-out={d.slice(0, 7) !== ym ? '' : undefined} data-today={d === today ? '' : undefined}>
              <em>{Number(d.slice(8))}</em>
            </button>
          ))}
          {bars.map(({ e, from, to, lane }) => (
            <button key={e.id} type="button" className="cb-ev" title={e.title} style={{ gridColumn: `${from + 1} / ${to + 2}`, gridRow: lane + 2 }} onClick={() => setOpen({ ...e, endDate: e.endDate ?? '', time: e.time ?? '', memo: e.memo ?? '' })}>
              {e.time && <small>{e.time}</small>}{e.title}
            </button>
          ))}
        </div>
      ))}
    </Split>
  )
}

function EventForm({ it, call, client, onDone, onClose }: { it: Draft; call: Call; client: number; onDone: () => Promise<void>; onClose: () => void }) {
  const [v, setV] = useState(it)
  const [busy, setBusy] = useState(false)
  const set = (k: keyof Draft) => (e: { target: { value: string } }) => setV({ ...v, [k]: e.target.value })
  const go = async (f: () => Promise<unknown>) => {
    setBusy(true)
    await f().then(onDone).catch(fail)
    setBusy(false)
  }
  const save = () => go(() => call(it.id ? 'PATCH' : 'POST', it.id ? `calendar/${it.id}` : 'calendar', { client, title: v.title, date: v.date, endDate: v.endDate, time: v.time, memo: v.memo }))
  return (
    <Detail title={it.id ? '일정' : '새 일정'} note={it.by} onClose={onClose} onDelete={it.id && it.editable ? () => { if (confirm('이 일정을 지울까요?')) void go(() => call('DELETE', `calendar/${it.id}`)) } : undefined} foot={it.editable && <Button type="button" disabled={busy} onClick={save}>저장</Button>}>
      <fieldset disabled={!it.editable} className="ad-form pt-1">
        <F label="제목"><Input value={v.title} onChange={set('title')} autoFocus={!it.id} /></F>
        <div className="ad-form two">
          <F label="시작"><Input type="date" value={v.date} onChange={set('date')} /></F>
          <F label="끝"><Input type="date" value={v.endDate} min={v.date} onChange={set('endDate')} /></F>
        </div>
        <F label="시간"><Input type="time" value={v.time} onChange={set('time')} /></F>
        <F label="메모"><Textarea rows={6} value={v.memo} onChange={set('memo')} /></F>
      </fieldset>
    </Detail>
  )
}

// ─────────── 진행 보고

function Reports({ call, client, pick, inside, partners }: P & { partners: Partner[] }) {
  const [data, load] = useLoad<{ reports: Report[] }>(call, `reports?client=${client}`)
  const [open, setOpen] = useState<Report | 'new' | null>(null)
  const list = data?.reports ?? []
  const last = list.find(r => r.status === 'submitted' && r.progress !== null)?.progress ?? 0
  const people = partners.filter(p => p.active && p.can.reports && p.clientIds.includes(client))
  const done = async () => { setOpen(null); await load() }
  const close = () => setOpen(null)
  const remove = async (r: Report) => { if (confirm('이 보고를 지울까요?')) await call('DELETE', `reports/${r.id}`).then(done).catch(fail) }
  const detail = open === 'new' ? (inside ? <AskForm call={call} client={client} people={people} onDone={done} onClose={close} /> : <ReportForm key="new" it={null} last={last} call={call} client={client} onDone={done} onClose={close} />)
    : open && (inside ? <ReportView it={open} onClose={close} onDelete={() => void remove(open)} /> : <ReportForm key={open.id} it={open} last={last} call={call} client={client} onDone={done} onClose={close} />)
  return (
    <Split ctl={pick} detail={detail}>
      <div className="ad-count"><b>{list.length}</b>건
        {inside ? <Button type="button" onClick={() => (people.length ? setOpen('new') : void toast.error('이 폴더의 진행 보고를 볼 수 있는 계정이 없어요.'))}>보고 요청</Button>
          : <Button type="button" onClick={() => setOpen('new')}>보고 쓰기</Button>}
      </div>
      {data && !list.length ? <div className="ad-empty">진행 보고가 없어요</div> : (
        <table className="ad-table">
          <thead><tr><th>보고</th><th style={{ width: 170 }}>진행</th><th data-p="2">한 일</th></tr></thead>
          <tbody>
            {list.map(r => (
              <tr key={r.id} onClick={() => setOpen(r)} data-on={open !== 'new' && open?.id === r.id ? '' : undefined} data-new={r.status === 'requested' && !inside ? '' : undefined}>
                <td><span className="ad-c1 b">{r.title}</span><span className="ad-c2">{r.partnerName} · {r.status === 'requested' ? (r.dueDate ? `${md(r.dueDate)}까지` : `${when(r.requestedAt)} 요청`) : when(r.submittedAt)}</span></td>
                <td>{r.status === 'requested' ? <span className="ad-tag">기다리는 중</span> : r.progress === null ? <span className="ad-tag">답 옴</span> : <span className="flex items-center gap-2.5"><ProgressBar value={r.progress} /><b className="w-9 shrink-0 text-right text-[13px] font-semibold tabular-nums">{r.progress}%</b></span>}</td>
                <td data-p="2"><span className="ad-c2 two">{r.done ?? r.message}</span></td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </Split>
  )
}

function ReportView({ it, onClose, onDelete }: { it: Report; onClose: () => void; onDelete: () => void }) {
  const parts: [string, string | null][] = [['요청', it.message], [it.kind === 'etc' ? '답' : '한 일', it.done], ['다음 할 일', it.next], ['막힌 점', it.issue]]
  return (
    <Detail title={it.partnerName} note={when(it.submittedAt)} onClose={onClose} onDelete={onDelete}>
      <div className="ad-hero"><p className="ad-hero-t">{it.title}</p>{it.progress !== null && <div className="mt-3 flex items-center gap-3"><ProgressBar value={it.progress} /><b className="text-[15px] font-semibold tabular-nums">{it.progress}%</b></div>}</div>
      {parts.filter(([, v]) => v).map(([k, v]) => <div key={k} className="ad-sec"><h3 className="ad-sec-t">{k}</h3><p className="text-[14px] leading-[1.65] break-words whitespace-pre-wrap text-ink">{v}</p></div>)}
    </Detail>
  )
}

function ReportForm({ it, last, call, client, onDone, onClose }: { it: Report | null; last: number; call: Call; client: number; onDone: () => Promise<void>; onClose: () => void }) {
  const etc = it?.kind === 'etc'
  const [v, setV] = useState({ weekStart: it?.weekStart ?? seoul(), progress: it?.progress ?? last, done: it?.done ?? '', next: it?.next ?? '', issue: it?.issue ?? '' })
  const [busy, setBusy] = useState(false)
  const save = async () => {
    setBusy(true)
    await call('POST', it ? `reports/${it.id}` : 'reports', { client, ...v, progress: etc ? null : v.progress }).then(async () => { toast.success('보냈어요'); await onDone() }).catch(fail)
    setBusy(false)
  }
  return (
    <Detail title={it?.title ?? '진행 보고'} note={it?.dueDate ? `${md(it.dueDate)}까지` : undefined} onClose={onClose} foot={<Button type="button" disabled={busy} onClick={save}>{it?.status === 'submitted' ? '고쳐서 보내기' : '보내기'}</Button>}>
      {it?.message && <div className="ad-note mb-4">{it.message}</div>}
      <div className="ad-form">
        {!it && <F label="보고할 주"><Input type="date" value={v.weekStart} onChange={e => setV({ ...v, weekStart: e.target.value })} /></F>}
        {!etc && <F label={`전체 진행도 ${v.progress}%`}><input type="range" min={0} max={100} value={v.progress} onChange={e => setV({ ...v, progress: Number(e.target.value) })} className="h-11 w-full accent-[var(--dark)]" /></F>}
        <F label={etc ? '답' : '이번 주에 한 일'}><Textarea rows={7} value={v.done} onChange={e => setV({ ...v, done: e.target.value })} /></F>
        {!etc && <F label="다음 주에 할 일"><Textarea rows={5} value={v.next} onChange={e => setV({ ...v, next: e.target.value })} /></F>}
        {!etc && <F label="막힌 점 · 필요한 것"><Textarea rows={3} value={v.issue} onChange={e => setV({ ...v, issue: e.target.value })} /></F>}
      </div>
    </Detail>
  )
}

function AskForm({ call, client, people, onDone, onClose }: { call: Call; client: number; people: Partner[]; onDone: () => Promise<void>; onClose: () => void }) {
  const [v, setV] = useState({ partnerId: people[0]?.id ?? 0, kind: 'weekly', title: '', message: '', weekStart: seoul(), dueDate: '' })
  const [busy, setBusy] = useState(false)
  const set = (k: keyof typeof v) => (e: { target: { value: string } }) => setV({ ...v, [k]: k === 'partnerId' ? Number(e.target.value) : e.target.value })
  const save = async () => {
    setBusy(true)
    await call('POST', 'reports', { client, ...v }).then(async () => { toast.success('요청했어요'); await onDone() }).catch(fail)
    setBusy(false)
  }
  return (
    <Detail title="보고 요청" onClose={onClose} foot={<Button type="button" disabled={busy} onClick={save}>요청하기</Button>}>
      <div className="ad-form pt-1">
        <F label="받는 사람"><Select value={v.partnerId} onChange={set('partnerId')}>{people.map(p => <option key={p.id} value={p.id}>{p.name}</option>)}</Select></F>
        <F label="종류"><Select value={v.kind} onChange={set('kind')}><option value="weekly">주간 진행 보고</option><option value="etc">다른 요청</option></Select></F>
        {v.kind === 'weekly' ? <F label="보고할 주"><Input type="date" value={v.weekStart} onChange={set('weekStart')} /></F> : <F label="제목"><Input value={v.title} onChange={set('title')} /></F>}
        <F label="언제까지"><Input type="date" value={v.dueDate} onChange={set('dueDate')} /></F>
        <F label="전할 말"><Textarea rows={5} value={v.message} onChange={set('message')} /></F>
      </div>
    </Detail>
  )
}

// ─────────── 인수인계

function Handover({ call, client, pick, inside, name }: P & { name: string }) {
  const [data, load] = useLoad<{ body: string; updatedAt: string | null; updatedBy: string | null }>(call, `handover?client=${client}`)
  const [text, setText] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const save = async () => {
    setBusy(true)
    await call('PUT', 'handover', { client, body: text }).then(async () => { await load(); setText(null) }).catch(fail)
    setBusy(false)
  }
  const file = () => {
    const url = URL.createObjectURL(new Blob([data?.body ?? ''], { type: 'text/markdown;charset=utf-8' }))
    Object.assign(document.createElement('a'), { href: url, download: `${name} 인수인계.md` }).click()
    setTimeout(() => URL.revokeObjectURL(url), 10_000)
  }
  return (
    <Split ctl={pick}>
      {data && (
        <>
          <div className="ad-count">{data.updatedAt && `${when(data.updatedAt)} 고침`}
            <span className="flex gap-2">
              {text !== null ? <><Button type="button" onClick={() => setText(null)}>취소</Button><Button type="button" disabled={busy} onClick={save}>저장</Button></> : (
                <>{data.body && <Button type="button" onClick={file}>파일 받기</Button>}{inside && <Button type="button" onClick={() => setText(data.body)}>고치기</Button>}</>
              )}
            </span>
          </div>
          {text !== null ? <Textarea value={text} onChange={e => setText(e.target.value)} aria-label="인수인계 글" className="min-h-[60vh] flex-1" /> : data.body ? <Markdown>{data.body}</Markdown> : <div className="ad-empty">인수인계 글이 없어요</div>}
        </>
      )}
    </Split>
  )
}
