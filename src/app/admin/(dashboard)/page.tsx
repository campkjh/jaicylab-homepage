import Link from 'next/link'
import Icon from '@/components/admin/Icon'
import Mark from '@/components/admin/Mark'
import { sql, ensureSchema, type ProjectStatus } from '@/lib/db'
import { PageContainer, ProgressBar, SectionTitle, StatusBadge } from '@/components/admin/ui'
import PageHead from '@/components/admin/PageHead'
import { Split } from '@/components/admin/desk'
import { buildMonth, parseYm, todayIso } from '@/lib/calendar'
import { toggleTask } from '../actions'

export const dynamic = 'force-dynamic'

type ActiveProject = { id: number; name: string; status: ProjectStatus; progress: number; icon: string | null; client_name: string | null }
type OpenTask = { id: number; title: string; due_date: string | null; project_id: number; project_name: string }

function dueLabel(due: string | null): { text: string; tone: string } | null {
  if (!due) return null
  const today = new Date()
  today.setHours(0, 0, 0, 0)
  const d = new Date(`${due}T00:00:00`) // 'YYYY-MM-DD'만 주면 UTC로 해석된다
  const diff = Math.round((d.getTime() - today.getTime()) / 86_400_000)
  if (diff < 0) return { text: `${Math.abs(diff)}일 지남`, tone: 'text-red-400' }
  if (diff === 0) return { text: '오늘', tone: 'text-brand' }
  if (diff === 1) return { text: '내일', tone: 'text-ink-soft' }
  return { text: `${diff}일 남음`, tone: 'text-ink-muted' }
}

export default async function DashboardPage() {
  await ensureSchema()

  const [stats] = (await sql`
    SELECT
      (SELECT count(*) FROM projects WHERE status <> 'done')                AS active_projects,
      (SELECT count(*) FROM clients)                                        AS total_clients,
      (SELECT count(*) FROM project_tasks WHERE done = false)               AS open_tasks,
      (SELECT count(*) FROM project_tasks WHERE done = false AND due_date <= current_date) AS due_tasks
  `) as { active_projects: number; total_clients: number; open_tasks: number; due_tasks: number }[]

  const projects = (await sql`
    SELECT p.id, p.name, p.status, p.progress, coalesce(p.icon, c.icon) AS icon, c.name AS client_name
    FROM projects p LEFT JOIN clients c ON c.id = p.client_id
    WHERE p.status <> 'done'
    ORDER BY p.updated_at DESC
    LIMIT 6
  `) as ActiveProject[]

  const tasks = (await sql`
    SELECT t.id, t.title, to_char(t.due_date, 'YYYY-MM-DD') AS due_date, t.project_id, p.name AS project_name
    FROM project_tasks t JOIN projects p ON p.id = t.project_id
    WHERE t.done = false
    ORDER BY t.due_date ASC NULLS LAST, t.created_at ASC
    LIMIT 8
  `) as OpenTask[]

  const today = todayIso()
  const { year, month } = parseYm(today.slice(0, 7))
  const { cells, leave } = await buildMonth(year, month)
  const at = cells.findIndex(c => c.date === today)
  const week = cells.slice(at - (at % 7), at - (at % 7) + 7)

  const numbers: { label: string; value: number; unit: string}[] = [
    { label: '진행 중 프로젝트', value: Number(stats.active_projects), unit: '개' },
    { label: '남은 할 일', value: Number(stats.open_tasks), unit: '개' },
    { label: '오늘까지 마감', value: Number(stats.due_tasks), unit: '개' },
    { label: '클라이언트', value: Number(stats.total_clients), unit: '곳' },
    ...leave.people.map(p => ({ label: `${p.name} 휴가`, value: p.left, unit: `/ ${p.total}` })),
  ]

  return (
    <PageContainer>
      <PageHead title="대시보드" />
      <Split>
        <div className="ad-week">
          {week.map((c, i) => (
            <Link key={c.date} href={`/admin/schedule?ym=${c.date.slice(0, 7)}`} className={c.date === today ? 'on' : ''}>
              {'일월화수목금토'[i]}
              <b>{Number(c.date.slice(8))}</b>
              <em>{c.events.length > 0 && `${c.events.length}건`}</em>
            </Link>
          ))}
        </div>

        <div className="ad-stats">
          {numbers.map(n => (
            <div key={n.label} className="ad-stat">
              <span>{n.label}</span>
              <b>{n.value}<small>{n.unit}</small></b>
            </div>
          ))}
        </div>

        <div className="ad-cols">
          <section>
            <SectionTitle count={tasks.length}>할 일</SectionTitle>
            {tasks.length === 0 && <p className="py-3 text-ink-muted">할 일이 없어요</p>}
            <ul>
              {tasks.map(t => {
                const due = dueLabel(t.due_date)
                return (
                  <li key={t.id} className="ad-line">
                    <form action={toggleTask} className="flex">
                      <input type="hidden" name="id" value={t.id} />
                      <input type="hidden" name="project_id" value={t.project_id} />
                      <button type="submit" aria-label="완료 처리" className="text-ink-muted transition hover:text-brand">
                        <Icon name="checkCircleLine" className="size-[19px]" />
                      </button>
                    </form>
                    <Link href={`/admin/projects?open=${t.project_id}`} className="min-w-0 flex-1">
                      <span className="ad-c1">{t.title}</span>
                      <span className="ad-c2">{t.project_name}</span>
                    </Link>
                    {due && <span className={`shrink-0 text-[12.5px] font-medium ${due.tone}`}>{due.text}</span>}
                  </li>
                )
              })}
            </ul>
          </section>

          <section>
            <SectionTitle count={projects.length}>진행 중 프로젝트</SectionTitle>
            {projects.length === 0 && <p className="py-3 text-ink-muted">진행 중인 프로젝트가 없어요</p>}
            <ul>
              {projects.map(p => (
                <li key={p.id} className="ad-line">
                  <Link href={`/admin/projects?open=${p.id}`} className="flex min-w-0 flex-1 items-center gap-3">
                    <Mark name={p.name} icon={p.icon} />
                    <span className="min-w-0 flex-1">
                      <span className="ad-c1">{p.name}</span>
                      {p.client_name !== p.name && <span className="ad-c2">{p.client_name ?? '미지정'}</span>}
                    </span>
                    <StatusBadge status={p.status} />
                    <span className="flex w-[116px] shrink-0 items-center gap-2">
                      <ProgressBar value={p.progress} />
                      <span className="w-9 shrink-0 text-right text-[12.5px] text-ink-muted tabular-nums">{p.progress}%</span>
                    </span>
                  </Link>
                </li>
              ))}
            </ul>
          </section>
        </div>
      </Split>
    </PageContainer>
  )
}
