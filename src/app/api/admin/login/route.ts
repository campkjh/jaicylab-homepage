import { NextResponse, type NextRequest } from 'next/server'
import { SESSION_COOKIE, authenticate, createSession } from '@/lib/auth'

export const dynamic = 'force-dynamic'

// iOS 앱의 네이티브 팀 어드민 로그인. 웹 로그인(서버 액션 login)과 같은 규칙이고,
// 응답의 Set-Cookie(jl_admin)를 앱이 웹뷰 쿠키 저장소로 옮겨 어드민 웹 화면이 그대로 로그인된다.
export async function POST(req: NextRequest) {
  let password = ''
  try {
    const body = (await req.json()) as { password?: unknown }
    password = typeof body.password === 'string' ? body.password.trim() : ''
  } catch {}
  if (!password) return NextResponse.json({ error: '비밀번호를 입력해 주세요.' }, { status: 400 })

  const name = await authenticate(password)
  if (!name) {
    // 마구 대입을 늦춘다
    await new Promise(resolve => setTimeout(resolve, 600))
    return NextResponse.json({ error: '비밀번호가 올바르지 않아요.' }, { status: 401 })
  }

  const { value, maxAge } = await createSession(name)
  const res = NextResponse.json({ name })
  res.cookies.set(SESSION_COOKIE, value, {
    httpOnly: true,
    sameSite: 'lax',
    secure: process.env.NODE_ENV === 'production',
    path: '/',
    maxAge,
  })
  return res
}
