import { NextResponse, type NextRequest } from 'next/server'
import { LOGIN_ID_RULE, TeamMemberError, signUpWithPassword } from '@/lib/team-members'
import { notifyApprovers } from '@/lib/push'

export const dynamic = 'force-dynamic'

// 앱 '팀원 어드민' 회원가입 — 승인 대기로 만들고 승인 권한자에게 알린다. 로그인은 설정 › 팀원 승인 뒤에.
export async function POST(req: NextRequest) {
  let body: { loginId?: unknown; password?: unknown; name?: unknown } = {}
  try {
    body = await req.json()
  } catch {}
  const loginId = typeof body.loginId === 'string' ? body.loginId.trim() : ''
  const password = typeof body.password === 'string' ? body.password : ''
  const name = typeof body.name === 'string' ? body.name.trim() : ''
  if (!LOGIN_ID_RULE.test(loginId)) return NextResponse.json({ error: '아이디는 영문·숫자 4~20자로 만들어 주세요.' }, { status: 400 })
  if (password.length < 8 || password.length > 64) return NextResponse.json({ error: '비밀번호는 8자 이상으로 만들어 주세요.' }, { status: 400 })
  if (!name || name.length > 20) return NextResponse.json({ error: '이름을 20자 안으로 적어 주세요.' }, { status: 400 })
  try {
    const member = await signUpWithPassword({ loginId, password, name })
    await notifyApprovers({ title: '팀원 가입 신청', body: `${member.name}님이 팀원 가입을 신청했어요. 설정에서 승인해 주세요.`, path: '/admin/settings#members' })
    return NextResponse.json({ member }, { status: 201 })
  } catch (err) {
    if (err instanceof TeamMemberError) return NextResponse.json({ error: err.message }, { status: err.status })
    console.error('[admin/signup]', err)
    return NextResponse.json({ error: '가입 신청을 하지 못했어요. 잠시 후 다시 시도해 주세요.' }, { status: 500 })
  }
}
