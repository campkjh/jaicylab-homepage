import { NextResponse, type NextRequest } from 'next/server'
import { authenticate } from '@/lib/auth'
import { withAdminSession } from '@/lib/admin-login-response'
import { loginWithId } from '@/lib/team-members'

export const dynamic = 'force-dynamic'

// iOS 앱의 네이티브 팀 어드민 로그인. 응답의 Set-Cookie(jl_admin)를 앱이 웹뷰 쿠키 저장소로 옮겨 어드민 웹 화면도 그대로 로그인된다.
// { id, password } = 원라인식 아이디·비밀번호(팀원 계정 → 승인돼야 통과 · ADMIN_USERS 는 아이디 = 이름)
// { password } 만 = 예전 앱(1.0.0 빌드 2)·웹과 같은 비밀번호 로그인
export async function POST(req: NextRequest) {
  let id = ''
  let password = ''
  try {
    const body = (await req.json()) as { id?: unknown; password?: unknown }
    id = typeof body.id === 'string' ? body.id.trim() : ''
    password = typeof body.password === 'string' ? body.password.trim() : ''
  } catch {}
  if (!password) return NextResponse.json({ error: '비밀번호를 입력해 주세요.' }, { status: 400 })

  let name: string | null = null
  if (id) {
    const result = await loginWithId(id, password, authenticate)
    if (!result.ok) {
      if (result.status === 401) await new Promise(resolve => setTimeout(resolve, 600)) // 마구 대입을 늦춘다
      return NextResponse.json({ error: result.error, pending: result.pending ?? false }, { status: result.status })
    }
    name = result.name
  } else {
    name = await authenticate(password)
    if (!name) {
      await new Promise(resolve => setTimeout(resolve, 600))
      return NextResponse.json({ error: '비밀번호가 올바르지 않아요.' }, { status: 401 })
    }
  }

  return withAdminSession(name)
}
