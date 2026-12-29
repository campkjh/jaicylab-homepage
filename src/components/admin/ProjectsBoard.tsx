'use client'

import { useState } from 'react'
import { useRouter } from 'next/navigation'
import { toast } from 'sonner'
import Icon from './Icon'
import Mark, { MarkPicker } from './Mark'
import PageHead from './PageHead'
import { api, Detail, F, Grp, Rows, Search, Split, useAutosave } from './desk'
import { Button, EmptyState, Input, ProgressBar, Select, StatusBadge, Textarea } from './ui'
import { STATUS_LABEL, type Project, type ProjectNote, type ProjectTask, type ProjectStatus } from '@/lib/types'

export type ProjectWithRelations = Project & {
  client_name: string | null
  tasks: ProjectTask[]
  notes: ProjectNote[]
}
type Client = { id: number; name: string; icon: string | null }

const day = (iso: string | null) => (iso ? `${Number(iso.slice(5, 7))}월 ${Number(iso.slice(8, 10))}일` : '')
const moment = (iso: string) => new Date(iso).toLocaleString('ko-KR', { month: 'long', day: 'numeric', hour: '2-digit', minute: '2-digit' })

/** 프로젝트 상세 — 고치는 대로 저장된다. project 가 없으면 새 프로젝트. */
function ProjectDetail({ project, clients, onClose, onMade }: { project: ProjectWithRelations | null; clients: Client[]; onClose: () => void; onMade: (id: number) => void }) {
  const router = useRouter()
  const [v, setV] = useState({
    name: project?.name ?? '',
    client_id: String(project?.client_id ?? ''),
    status: project?.status ?? 'planning',
    progress: project?.progress ?? 0,
    description: project?.description ?? '',
    start_date: project?.start_date ?? '',
    due_date: project?.due_date ?? '',
  })
  const [icon, setIcon] = useState(project?.icon ?? null)
  const [task, setTask] = useState({ title: '', due_date: '' })
  const [memo, setMemo] = useState('')
  const { touch, note } = useAutosave(async () => {
    await api('PATCH', `projects/${project!.id}`, v)
    router.refresh()
  })
  const set = (patch: Partial<typeof v>) => {
    setV(x => ({ ...x, ...patch }))
    if (project) touch()
  }
  const run = async (work: () => Promise<unknown>) => {
    try {
      await work()
      router.refresh()
    } catch (e) {
      toast.error((e as Error).message)
    }
  }
  const make = () => run(async () => onMade((await api<{ id: number }>('POST', 'projects', { ...v, icon })).id))
  const paint = (next: string | null) => {
    const before = icon
    setIcon(next)
    if (project) void api('PATCH', `projects/${project.id}`, { icon: next ?? '' }).then(() => router.refresh(), e => { setIcon(before); toast.error((e as Error).message) })
  }
  const remove = () => {
    if (!window.confirm(`${project!.name} 프로젝트를 할 일·메모까지 지울까요? 되돌릴 수 없어요.`)) return
    void run(async () => {
      await api('DELETE', `projects/${project!.id}`)
      onClose()
    })
  }
  const addTask = () => {
    if (!task.title.trim()) return
    void run(async () => {
      await api('POST', `projects/${project!.id}/tasks`, task)
      setTask({ title: '', due_date: '' })
    })
  }
  const addNote = () => {
    if (!memo.trim()) return
    void run(async () => {
      await api('POST', `projects/${project!.id}/notes`, { body: memo })
      setMemo('')
    })
  }
  const left = project?.tasks.filter(t => !t.done).length ?? 0

  return (
    <Detail
      title={project ? project.name : '새 프로젝트'}
      note={note}
      onClose={onClose}
      onDelete={project ? remove : undefined}
      foot={!project && <button type="button" onClick={() => void make()} disabled={!v.name.trim()} >추가</button>}
    >
      <section className="ad-sec">
        <div className="ad-form">
          <MarkPicker name={v.name} icon={icon} onPick={paint}>
            <F label="이름"><Input value={v.name} autoFocus={!project} onChange={e => set({ name: e.target.value })} /></F>
          </MarkPicker>
          <div className="ad-form two">
            <F label="클라이언트">
              <Select value={v.client_id} onChange={e => set({ client_id: e.target.value })}>
                <option value="">{project ? '미지정' : '같은 이름으로 만들기'}</option>
                {clients.map(c => <option key={c.id} value={c.id}>{c.name}</option>)}
              </Select>
            </F>
            <F label="상태">
              <Select value={v.status} onChange={e => set({ status: e.target.value as ProjectStatus })}>
                {Object.entries(STATUS_LABEL).map(([k, l]) => <option key={k} value={k}>{l}</option>)}
              </Select>
            </F>
            <F label="시작일"><Input type="date" value={v.start_date} onChange={e => set({ start_date: e.target.value })} /></F>
            <F label="마감일"><Input type="date" value={v.due_date} onChange={e => set({ due_date: e.target.value })} /></F>
          </div>
          {project && (
            <F label="진척도">
              <div className="flex items-center gap-3">
                <input
                  type="range" min={0} max={100} step={5} value={v.progress}
                  onChange={e => set({ progress: Number(e.target.value) })}
                  className="h-1.5 w-full cursor-pointer appearance-none rounded-full accent-[var(--color-brand)]"
                  style={{ background: `linear-gradient(to right, var(--color-brand) ${v.progress}%, var(--fill) ${v.progress}%)` }}
                />
                <span className="w-10 shrink-0 text-right font-medium text-ink tabular-nums">{v.progress}%</span>
              </div>
            </F>
          )}
          <F label="설명"><Textarea rows={3} value={v.description} onChange={e => set({ description: e.target.value })} /></F>
        </div>
      </section>

      {project && (
        <>
          <section className="ad-sec">
            <h3 className="ad-sec-t">할 일 <em>{left}</em></h3>
            <form className="flex gap-2" onSubmit={e => { e.preventDefault(); addTask() }}>
              <Input value={task.title} onChange={e => setTask({ ...task, title: e.target.value })} placeholder="할 일" aria-label="할 일" className="!w-auto min-w-0 flex-1" />
              <Input type="date" value={task.due_date} onChange={e => setTask({ ...task, due_date: e.target.value })} aria-label="할 일 마감일" className="!w-[132px] shrink-0" />
              <Button type="submit" variant="ghost" className="!h-[38px]">추가</Button>
            </form>
            <ul className="mt-2">
              {project.tasks.map(t => (
                <li key={t.id} className="ad-line group">
                  <button type="button" onClick={() => void run(() => api('POST', `tasks/${t.id}/toggle`))} aria-label={t.done ? '완료 취소' : '완료 처리'}>
                    <Icon name={t.done ? 'checkCircle' : 'checkCircleLine'} className={`size-[19px] ${t.done ? 'text-brand' : 'text-ink-muted hover:text-brand'}`} />
                  </button>
                  <span className={`min-w-0 flex-1 truncate ${t.done ? 'text-ink-muted line-through' : 'font-medium text-ink'}`}>{t.title}</span>
                  <span className="shrink-0 text-[12.5px] text-ink-muted">{day(t.due_date)}</span>
                  <button type="button" onClick={() => void run(() => api('DELETE', `tasks/${t.id}`))} aria-label={`${t.title} 지우기`} className="ad-ib !size-7 text-ink-muted">
                    <Icon name="bin" className="size-4" />
                  </button>
                </li>
              ))}
            </ul>
          </section>

          <section className="ad-sec">
            <h3 className="ad-sec-t">메모 <em>{project.notes.length}</em></h3>
            <form className="flex items-end gap-2" onSubmit={e => { e.preventDefault(); addNote() }}>
              <Textarea rows={2} value={memo} onChange={e => setMemo(e.target.value)} aria-label="메모" className="min-w-0 flex-1" />
              <Button type="submit" variant="ghost" className="!h-[38px]">추가</Button>
            </form>
            <ul className="mt-3 flex flex-col gap-2">
              {project.notes.map(n => (
                <li key={n.id} className="ad-note">
                  <div className="mb-0.5 flex items-center text-[12px] text-ink-muted">
                    {moment(n.created_at)}
                    <button type="button" onClick={() => void run(() => api('DELETE', `notes/${n.id}`))} aria-label="메모 지우기" className="ad-ib -my-1 ml-auto !size-7">
                      <Icon name="bin" className="size-3.5" />
                    </button>
                  </div>
                  {n.body}
                </li>
              ))}
            </ul>
          </section>
        </>
      )}
    </Detail>
  )
}

const STATUSES = Object.keys(STATUS_LABEL) as ProjectStatus[]
const TABS = [{ id: 'all', label: '전체' }, ...STATUSES.map(id => ({ id: id as string, label: STATUS_LABEL[id] }))]

export default function ProjectsBoard({ projects, clients, defaultOpenId }: { projects: ProjectWithRelations[]; clients: Client[]; defaultOpenId: number | null }) {
  const [open, setOpen] = useState<number | 'new' | null>(defaultOpenId)
  const [tab, setTab] = useState('all')
  const [client, setClient] = useState('all')
  const [q, setQ] = useState('')
  const word = q.trim().toLowerCase()

  const inTab = projects.filter(p => tab === 'all' || p.status === tab)
  const used = clients.filter(c => projects.some(p => p.client_id === c.id))
  const shown = inTab.filter(p => (client === 'all' || String(p.client_id ?? 'none') === client) && (!word || [p.name, p.client_name, p.description].some(t => t?.toLowerCase().includes(word))))
  const picked = projects.find(p => p.id === open)
  const loose = inTab.filter(p => !p.client_id).length

  return (
    <>
      <PageHead title="프로젝트" tabs={TABS} now={tab} onTab={setTab}>
        <Button onClick={() => setOpen('new')}>새 프로젝트</Button>
      </PageHead>
      <Split
        detail={picked || open === 'new' ? <ProjectDetail key={picked?.id ?? 'new'} project={picked ?? null} clients={clients} onClose={() => setOpen(null)} onMade={setOpen} /> : null}
        ctl={
          <>
            <Grp title="찾기"><Search value={q} onChange={setQ} placeholder="이름 · 클라이언트" /></Grp>
            <Grp title="클라이언트">
              <Rows
                now={client}
                onPick={setClient}
                items={[
                  { id: 'all', label: '전체', count: inTab.length },
                  ...used.map(c => ({ id: String(c.id), label: c.name, count: inTab.filter(p => p.client_id === c.id).length, icon: c.icon })),
                  ...(loose ? [{ id: 'none', label: '미지정', count: loose }] : []),
                ]}
              />
            </Grp>
          </>
        }
      >
        <div className="ad-count"><b>{shown.length}</b>개</div>
        {shown.length === 0 ? (
          <EmptyState>프로젝트가 없어요</EmptyState>
        ) : (
          <table className="ad-table">
            <thead>
              <tr><th>프로젝트</th><th style={{ width: 84 }}>상태</th><th data-p="2" style={{ width: '24%' }}>진척도</th><th data-p="3" style={{ width: 72 }} className="r">할 일</th><th data-p="4" style={{ width: 104 }} className="r">마감</th></tr>
            </thead>
            <tbody>
              {shown.map((p, i) => (
                <tr key={p.id} onClick={() => setOpen(p.id)} data-on={p.id === open ? '' : undefined} style={{ '--r': Math.min(i, 14) } as React.CSSProperties}>
                  <td>
                    <div className="ad-who">
                      <Mark name={p.name} icon={p.icon} />
                      <div><span className="ad-c1 b">{p.name}</span>{p.client_name !== p.name && <span className="ad-c2">{p.client_name ?? '미지정'}</span>}</div>
                    </div>
                  </td>
                  <td><StatusBadge status={p.status} /></td>
                  <td data-p="2"><div className="flex items-center gap-2.5"><ProgressBar value={p.progress} /><span className="w-9 shrink-0 text-right text-[12.5px] text-ink-muted tabular-nums">{p.progress}%</span></div></td>
                  <td data-p="3" className="r text-ink tabular-nums">{p.tasks.filter(t => !t.done).length || '—'}</td>
                  <td data-p="4" className="r whitespace-nowrap">{day(p.due_date) || '—'}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </Split>
    </>
  )
}
