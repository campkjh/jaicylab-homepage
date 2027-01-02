import { NextResponse } from 'next/server'
import { sql, ensureSchema } from '@/lib/db'
import { currentAdmin, isOwnerAdmin, isRestrictedAdmin } from '@/lib/session'

export const dynamic = 'force-dynamic'

// 앱의 어드민 '마이페이지'(네이티브)가 쓴다. 웹뷰의 jl_admin 쿠키를 그대로 실어 보낸다.
export async function GET() {
  const name = await currentAdmin()
  if (!name) return NextResponse.json({ error: '로그인이 필요해요.' }, { status: 401 })
  await ensureSchema()
  const rows = (await sql`SELECT avatar_url, position FROM admin_profiles WHERE name = ${name}`) as {
    avatar_url: string | null
    position: string | null
  }[]
  return NextResponse.json({
    name,
    position: rows[0]?.position ?? null,
    avatarUrl: rows[0]?.avatar_url ?? null,
    owner: isOwnerAdmin(name),
    restricted: isRestrictedAdmin(name),
  })
}
