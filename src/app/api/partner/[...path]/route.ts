import { NextResponse, type NextRequest } from 'next/server'
import { answerCollab, readBody } from '@/lib/collab-route'
import { ensureCollab } from '@/lib/collab-schema'
import { sql } from '@/lib/db'
import { PARTNER_COOKIE, canOf, currentPartner, partnerCookie, type PartnerRow } from '@/lib/partner-auth'
import { verifyPassword } from '@/lib/team-members'

export const dynamic = 'force-dynamic'

/** 전달용 계정의 API — 로그인 · 로그아웃 · 허락한 폴더의 자료 */
async function handle(req: NextRequest, { params }: { params: Promise<{ path: string[] }> }) {
  const { path } = await params
  if (path[0] === 'login' && req.method === 'POST') return login(req)
  if (path[0] === 'logout' && req.method === 'POST') {
    const res = NextResponse.json({ ok: true })
    res.cookies.delete(PARTNER_COOKIE)
    return res
  }
  const row = await currentPartner()
  if (!row) return NextResponse.json({ error: '로그인이 필요해요.' }, { status: 401 })
  return answerCollab(req, path, { kind: 'partner', name: row.name, row, can: canOf(row.can) })
}

async function login(req: NextRequest) {
  const body = await readBody(req)
  const id = typeof body.id === 'string' ? body.id.trim().toLowerCase() : ''
  const password = typeof body.password === 'string' ? body.password.trim() : ''
  if (!id || !password) return NextResponse.json({ error: '아이디와 비밀번호를 적어 주세요.' }, { status: 400 })
  await ensureCollab()
  const row = ((await sql`SELECT * FROM partners WHERE lower(login_id) = ${id}`) as PartnerRow[])[0]
  if (!row || !(await verifyPassword(password, row.password_hash))) {
    await new Promise(r => setTimeout(r, 600)) // 마구 대입을 늦춘다
    return NextResponse.json({ error: '아이디 또는 비밀번호가 올바르지 않아요.' }, { status: 401 })
  }
  if (!row.active) return NextResponse.json({ error: '지금은 쓸 수 없는 계정이에요.' }, { status: 403 })
  await sql`UPDATE partners SET last_login_at = now() WHERE id = ${row.id}`
  const res = NextResponse.json({ name: row.name })
  res.cookies.set(partnerCookie(row))
  return res
}

export { handle as GET, handle as POST, handle as PATCH, handle as PUT, handle as DELETE }
