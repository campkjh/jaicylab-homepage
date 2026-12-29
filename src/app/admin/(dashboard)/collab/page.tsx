import { redirect } from 'next/navigation'
import Collab from '@/components/admin/Collab'
import { handleCollab } from '@/lib/collab'
import { isOwnerAdmin, isRestrictedAdmin, requireAdmin } from '@/lib/session'

export const dynamic = 'force-dynamic'

export default async function CollabPage() {
  const name = await requireAdmin()
  if (isRestrictedAdmin(name)) redirect('/admin')
  const home = await handleCollab({ actor: { kind: 'admin', name, owner: isOwnerAdmin(name) }, method: 'GET', path: ['home'], body: {}, query: new URLSearchParams() })
  return <Collab base="/api/admin/collab" home={home as React.ComponentProps<typeof Collab>['home']} />
}
