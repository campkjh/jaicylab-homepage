import { NextResponse, type NextRequest } from 'next/server'
import { memberFromToken } from '@/lib/member'
import { loginWithSocial } from '@/lib/team-members'
import { notifyApprovers } from '@/lib/push'
import { withAdminSession } from '@/lib/admin-login-response'

export const dynamic = 'force-dynamic'

// 앱 팀원 어드민의 Apple·카카오 로그인. 앱은 먼저 고객 로그인(/api/auth/apple · 카카오)으로 회원 토큰을 받고
// Authorization: Bearer <회원 토큰> 으로 여기를 부른다. 이어진 팀원이 승인돼 있으면 jl_admin 세션, 처음이면 승인 대기 신청(202).
export async function POST(req: NextRequest) {
  const token = req.headers.get('authorization')?.replace(/^Bearer\s+/i, '') ?? ''
  const member = await memberFromToken(token)
  if (!member) return NextResponse.json({ error: '로그인 정보를 확인하지 못했어요. 다시 시도해 주세요.' }, { status: 401 })
  const provider = member.provider === 'kakao' ? 'kakao' : 'apple'
  let name: string | null = null
  try {
    const body = (await req.json()) as { name?: unknown }
    if (typeof body.name === 'string' && body.name.trim()) name = body.name.trim()
  } catch {}
  const result = await loginWithSocial(member.id, provider, name ?? member.name ?? null)
  if (result.ok) return withAdminSession(result.name)
  if (result.created) {
    await notifyApprovers({ title: '팀원 가입 신청', body: `${provider === 'kakao' ? '카카오' : 'Apple'}로 팀원 가입 신청이 왔어요. 설정에서 승인해 주세요.`, path: '/admin/settings#members' })
  }
  return NextResponse.json({ error: result.error, pending: result.pending ?? false }, { status: result.status })
}
