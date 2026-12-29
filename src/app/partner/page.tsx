import { redirect } from 'next/navigation'
import Collab from '@/components/admin/Collab'
import { handleCollab } from '@/lib/collab'
import { canOf, currentPartner } from '@/lib/partner-auth'

export const dynamic = 'force-dynamic'

export default async function PartnerPage() {
  const row = await currentPartner()
  if (!row) redirect('/partner/login')
  const home = await handleCollab({ actor: { kind: 'partner', name: row.name, row, can: canOf(row.can) }, method: 'GET', path: ['home'], body: {}, query: new URLSearchParams() })
  return (
    <div className="ad-shell pt-shell">
      <main className="ad-main"><div className="ad-panel"><Collab base="/api/partner" home={home as React.ComponentProps<typeof Collab>['home']} /></div></main>
    </div>
  )
}
