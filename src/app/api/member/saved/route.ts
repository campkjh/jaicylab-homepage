import { NextResponse } from 'next/server'
import { sql } from '@/lib/db'
import { memberFromRequest } from '@/lib/member'

export const dynamic = 'force-dynamic'

// 관심 지원사업 — 회원별 저장 목록. 공고가 마감돼 목록에서 빠져도 저장은 남는다.
export async function GET(req: Request) {
  const m = await memberFromRequest(req)
  if (!m) return NextResponse.json({ error: '로그인이 필요해요.' }, { status: 401 })
  const rows = (await sql`
    SELECT g.id, g.title, g.org, g.category, g.url,
           to_char(g.start_at, 'YYYY-MM-DD') AS start_at, to_char(g.end_at, 'YYYY-MM-DD') AS end_at,
           (g.end_at - (now() AT TIME ZONE 'Asia/Seoul')::date) AS dday
    FROM member_saved_programs s JOIN gov_programs g ON g.id = s.program_id
    WHERE s.member_id = ${m.id}
    ORDER BY (g.end_at < (now() AT TIME ZONE 'Asia/Seoul')::date), g.end_at ASC NULLS LAST
  `) as { id: number; title: string; org: string | null; category: string | null; url: string; start_at: string | null; end_at: string | null; dday: number | null }[]
  return NextResponse.json({
    items: rows.map(r => ({ id: r.id, title: r.title, org: r.org, category: r.category, url: r.url, startAt: r.start_at, endAt: r.end_at, dday: r.dday })),
  })
}

export async function POST(req: Request) {
  const m = await memberFromRequest(req)
  if (!m) return NextResponse.json({ error: '로그인이 필요해요.' }, { status: 401 })
  const { programId } = (await req.json().catch(() => ({}))) as { programId?: number }
  if (!Number.isInteger(programId)) return NextResponse.json({ error: 'programId 가 필요해요.' }, { status: 400 })
  await sql`INSERT INTO member_saved_programs (member_id, program_id) VALUES (${m.id}, ${programId}) ON CONFLICT DO NOTHING`
  return NextResponse.json({ ok: true, saved: true })
}

export async function DELETE(req: Request) {
  const m = await memberFromRequest(req)
  if (!m) return NextResponse.json({ error: '로그인이 필요해요.' }, { status: 401 })
  const programId = Number(new URL(req.url).searchParams.get('programId'))
  if (!Number.isInteger(programId)) return NextResponse.json({ error: 'programId 가 필요해요.' }, { status: 400 })
  await sql`DELETE FROM member_saved_programs WHERE member_id = ${m.id} AND program_id = ${programId}`
  return NextResponse.json({ ok: true, saved: false })
}
