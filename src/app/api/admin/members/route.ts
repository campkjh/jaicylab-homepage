import { NextResponse } from 'next/server'
import { currentAdmin, isRestrictedAdmin } from '@/lib/session'
import { canApproveMembers, listTeamMembers } from '@/lib/team-members'

export const dynamic = 'force-dynamic'

// 설정 › 팀원 승인(앱) — 목록. 승인 권한(ADMIN_USERS 내부 계정)이 없으면 canApprove:false + 빈 목록.
export async function GET() {
  const admin = await currentAdmin()
  if (!admin) return NextResponse.json({ error: '로그인이 필요해요.' }, { status: 401 })
  const canApprove = canApproveMembers(admin, isRestrictedAdmin)
  return NextResponse.json({ canApprove, members: canApprove ? await listTeamMembers() : [] })
}
