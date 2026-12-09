import { NextResponse, type NextRequest } from 'next/server'
import { revalidatePath } from 'next/cache'
import { currentAdmin, isRestrictedAdmin } from '@/lib/session'
import { canApproveMembers, decideTeamMember } from '@/lib/team-members'

export const dynamic = 'force-dynamic'

// 설정 › 팀원 승인(앱) — { action: approve | reject | remove }
export async function POST(req: NextRequest, ctx: { params: Promise<{ id: string }> }) {
  const admin = await currentAdmin()
  if (!admin) return NextResponse.json({ error: '로그인이 필요해요.' }, { status: 401 })
  if (!canApproveMembers(admin, isRestrictedAdmin)) return NextResponse.json({ error: '승인 권한이 없어요.' }, { status: 403 })
  const id = Number((await ctx.params).id)
  let action = ''
  try {
    action = String(((await req.json()) as { action?: unknown }).action ?? '')
  } catch {}
  if (!Number.isInteger(id) || !['approve', 'reject', 'remove'].includes(action)) {
    return NextResponse.json({ error: '잘못된 요청이에요.' }, { status: 400 })
  }
  const member = await decideTeamMember(id, action as 'approve' | 'reject' | 'remove', admin)
  if (!member) return NextResponse.json({ error: '이미 없는 신청이에요.' }, { status: 404 })
  revalidatePath('/admin/settings')
  return NextResponse.json({ member })
}
