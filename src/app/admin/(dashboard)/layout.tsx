import Sidebar from '@/components/admin/Sidebar'
import Scene from '@/components/admin/Scene'
import PresenceProvider from '@/components/admin/PresenceProvider'
import ScreenShareProvider from '@/components/admin/ScreenShareProvider'
import { requireAdmin, isRestrictedAdmin, isScreenGroupMember } from '@/lib/session'

// 화면 자동 캡처 켜기/끄기 — 2026-10-08 사용자 요청으로 끔. true 로 바꾸면 다시 켜진다.
const SCREEN_CAPTURE_ON = false
import { cookies } from 'next/headers'
import { ensureSchema, sql } from '@/lib/db'
import { THEME_COOKIE, themeOf } from '@/lib/admin-theme'

export default async function DashboardLayout({ children }: { children: React.ReactNode }) {
  const admin = await requireAdmin()
  await ensureSchema()

  const rows = (await sql`SELECT avatar_url, position FROM admin_profiles WHERE name = ${admin}`) as {
    avatar_url: string | null
    position: string | null
  }[]

  return (
    <PresenceProvider me={admin}>
      <ScreenShareProvider active={SCREEN_CAPTURE_ON && isScreenGroupMember(admin)}>
      <div className="ad-shell">
        <Sidebar admin={admin} collab={!isRestrictedAdmin(admin)} myAvatar={rows[0]?.avatar_url ?? null} myPosition={rows[0]?.position ?? null} />
        <main className="admin-main ad-main">
          <div className="ad-panel">{children}</div>
        </main>
        <Scene theme={themeOf((await cookies()).get(THEME_COOKIE)?.value).id} admin={admin} />
      </div>
      </ScreenShareProvider>
    </PresenceProvider>
  )
}
