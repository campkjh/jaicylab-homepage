'use server'

import { revalidatePath } from 'next/cache'
import { requireAdmin, isRestrictedAdmin } from '@/lib/session'
import { canApproveMembers, decideTeamMember } from '@/lib/team-members'

// 설정 › 팀원 승인(웹) — 승인·거절·삭제. 앱은 /api/admin/members/{id} 로 같은 일을 한다.
export async function decideMemberAction(fd: FormData): Promise<void> {
  const admin = await requireAdmin()
  if (!canApproveMembers(admin, isRestrictedAdmin)) return
  const id = Number(fd.get('id'))
  const action = String(fd.get('action') ?? '')
  if (!Number.isInteger(id) || !['approve', 'reject', 'remove'].includes(action)) return
  await decideTeamMember(id, action as 'approve' | 'reject' | 'remove', admin)
  revalidatePath('/admin/settings')
}
