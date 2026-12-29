import { notFound } from 'next/navigation'
import { ensureSchema, sql } from '@/lib/db'
import { requireAdmin } from '@/lib/session'
import EventBodyEditor from '@/components/admin/EventBodyEditor'

export const dynamic = 'force-dynamic'

// 일정 본문 편집(앱 네이티브 일정 화면의 '본문 편집' 대상). 제목·날짜·카테고리는 앱/스케줄 팝업에서 고친다.
export default async function EventBodyPage({ params }: { params: Promise<{ id: string }> }) {
  await requireAdmin()
  await ensureSchema()
  const id = Number.parseInt((await params).id, 10)
  if (!Number.isFinite(id)) notFound()
  const rows = (await sql`
    SELECT id, title, coalesce(body_html, '') AS body_html,
           to_char(updated_at AT TIME ZONE 'Asia/Seoul', 'YYYY-MM-DD"T"HH24:MI:SS.MS') AS updated_at
    FROM schedule_events WHERE id = ${id}
  `) as { id: number; title: string; body_html: string; updated_at: string }[]
  const ev = rows[0]
  if (!ev) notFound()
  return (
    <div className="mx-auto w-full max-w-[760px]">
      <h1 className="mb-4 text-[22px] leading-tight font-bold tracking-tight text-ink">{ev.title}</h1>
      <EventBodyEditor id={ev.id} initialHtml={ev.body_html} initialUpdatedAt={ev.updated_at} />
    </div>
  )
}
