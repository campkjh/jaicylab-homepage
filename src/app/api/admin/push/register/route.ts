import { NextResponse, type NextRequest } from 'next/server'
import { currentAdmin } from '@/lib/session'
import { registerDevice, unregisterDevice, type PushEnv } from '@/lib/push'

export const dynamic = 'force-dynamic'

// 앱 → 기기 토큰 올리기(로그인한 팀원) · DELETE = 로그아웃 때 지우기
export async function POST(req: NextRequest) {
  const admin = await currentAdmin()
  if (!admin) return NextResponse.json({ error: '로그인이 필요해요.' }, { status: 401 })
  let token = ''
  let env: PushEnv = 'production'
  try {
    const body = (await req.json()) as { token?: unknown; env?: unknown }
    token = typeof body.token === 'string' ? body.token.trim() : ''
    env = body.env === 'sandbox' ? 'sandbox' : 'production'
  } catch {}
  if (!/^[0-9a-f]{32,200}$/i.test(token)) return NextResponse.json({ error: '잘못된 토큰이에요.' }, { status: 400 })
  await registerDevice(admin, token, env)
  return NextResponse.json({ ok: true })
}

export async function DELETE(req: NextRequest) {
  let token = ''
  try {
    const body = (await req.json()) as { token?: unknown }
    token = typeof body.token === 'string' ? body.token.trim() : ''
  } catch {}
  if (token) await unregisterDevice(token)
  return NextResponse.json({ ok: true })
}
