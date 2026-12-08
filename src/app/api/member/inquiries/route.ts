import { NextResponse } from 'next/server'
import { sql } from '@/lib/db'
import { memberFromRequest } from '@/lib/member'

export const dynamic = 'force-dynamic'

export async function GET(req: Request) {
  const m = await memberFromRequest(req)
  if (!m) return NextResponse.json({ error: '로그인이 필요해요.' }, { status: 401 })
  const rows = (await sql`
    SELECT id, kind, memo, to_char(created_at AT TIME ZONE 'Asia/Seoul', 'YYYY-MM-DD HH24:MI') AS created_at
    FROM inquiries WHERE member_id = ${m.id} ORDER BY created_at DESC LIMIT 50
  `) as { id: number; kind: string; memo: string | null; created_at: string }[]
  return NextResponse.json({ items: rows.map(r => ({ id: r.id, kind: r.kind, memo: r.memo, createdAt: r.created_at })) })
}
