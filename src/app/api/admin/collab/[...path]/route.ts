import { NextResponse, type NextRequest } from 'next/server'
import { answerCollab } from '@/lib/collab-route'
import { currentAdmin, isOwnerAdmin, isRestrictedAdmin } from '@/lib/session'

export const dynamic = 'force-dynamic'

/** 협업(사내) — 거래처 계정(메디니티)은 못 연다 */
async function handle(req: NextRequest, { params }: { params: Promise<{ path: string[] }> }) {
  const name = await currentAdmin()
  if (!name) return NextResponse.json({ error: '로그인이 필요해요.' }, { status: 401 })
  if (isRestrictedAdmin(name)) return NextResponse.json({ error: '볼 수 없는 화면이에요.' }, { status: 403 })
  return answerCollab(req, (await params).path, { kind: 'admin', name, owner: isOwnerAdmin(name) })
}

export { handle as GET, handle as POST, handle as PATCH, handle as PUT, handle as DELETE }
