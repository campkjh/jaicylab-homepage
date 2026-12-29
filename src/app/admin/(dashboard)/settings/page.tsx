import { cookies } from 'next/headers'
import { ensureSchema, sql, type EventCategory, type TimelineStatusDef, type AccountCategory } from '@/lib/db'
import { requireAdmin, isOwnerAdmin, isScreenViewer, isRestrictedAdmin } from '@/lib/session'
import { canApproveMembers, listTeamMembers } from '@/lib/team-members'
import MembersApproval from '@/components/admin/MembersApproval'
import { PageContainer, SectionTitle } from '@/components/admin/ui'
import CategoryEditor from '@/components/admin/CategoryEditor'
import TimelineStatusEditor from '@/components/admin/TimelineStatusEditor'
import AccountCategoryEditor from '@/components/admin/AccountCategoryEditor'
import AvatarUploader from '@/components/admin/AvatarUploader'
import AccessLogTable, { type AccessSummary, type AccessDay } from '@/components/admin/AccessLogTable'
import SettingsTabs from '@/components/admin/SettingsTabs'
import ThemePicker from '@/components/admin/ThemePicker'
import { THEME_COOKIE, themeOf } from '@/lib/admin-theme'
import RemoteScreen from '@/components/admin/RemoteScreen'
import { accessLog } from '@/lib/access-log'

export const dynamic = 'force-dynamic'

export default async function SettingsPage() {
  const admin = await requireAdmin()
  await ensureSchema()

  const [categoryRows, usageRows, statusRows, statusUsageRows, acctCatRows, acctUsageRows, profileRows] = await Promise.all([
    sql`SELECT id, name, color, position FROM event_categories ORDER BY position, id`,
    sql`SELECT category_id, count(*)::int AS count FROM schedule_events WHERE category_id IS NOT NULL GROUP BY category_id`,
    sql`SELECT id, key, label, color, is_done, position FROM timeline_statuses ORDER BY position, id`,
    sql`SELECT status, count(*)::int AS count FROM schedule_timelines WHERE status IS NOT NULL GROUP BY status`,
    sql`SELECT id, key, label, position FROM account_categories ORDER BY position, id`,
    sql`SELECT category, count(*)::int AS count FROM client_accounts GROUP BY category`,
    sql`SELECT avatar_url, position FROM admin_profiles WHERE name = ${admin}`,
  ])

  const categories = categoryRows as EventCategory[]
  const usage = Object.fromEntries(
    (usageRows as { category_id: number; count: number }[]).map(r => [r.category_id, r.count]),
  )
  const statuses = statusRows as TimelineStatusDef[]
  const statusUsage = Object.fromEntries(
    (statusUsageRows as { status: string; count: number }[]).map(r => [r.status, r.count]),
  )
  const acctCategories = acctCatRows as AccountCategory[]
  const acctUsage = Object.fromEntries(
    (acctUsageRows as { category: string; count: number }[]).map(r => [r.category, r.count]),
  )
  const profile = (profileRows as { avatar_url: string | null; position: string | null }[])[0]
  const approver = canApproveMembers(admin, isRestrictedAdmin)
  const members = approver ? await listTeamMembers() : []
  const pendingCount = members.filter(m => m.status === 'pending').length

  // 직원 접속로그 — 대표만 본다. 날짜 구분은 KST 기준(자정 넘긴 접속은 시작한 날로).
  const owner = isOwnerAdmin(admin)
  // 화면 자동 캡처를 끈 동안에는 '원격 화면 보기' 섹션도 숨긴다 (layout 의 스위치와 함께 켜고 끈다)
  const screenViewer = false && isScreenViewer(admin)
  const { summary: summaryRows, days: dayRows, pages: pageRows } = owner ? await accessLog() : { summary: [], days: [], pages: [] }

  // 사람별로 페이지 묶기 (최근 7일, 체류 30초 이상만)
  type PageRow = { name: string; location: string; seconds: number; last_at: string }
  const pageByName = new Map<string, PageRow[]>()
  for (const r of pageRows as PageRow[]) {
    const arr = pageByName.get(r.name) ?? []
    arr.push(r)
    pageByName.set(r.name, arr)
  }
  const PAGE_LABEL: Record<string, string> = {
    '/admin': '대시보드', '/admin/schedule': '스케줄', '/admin/projects': '프로젝트',
    '/admin/clients': '계정', '/admin/quotes': '견적함', '/admin/contracts': '계약서',
    '/admin/phrases': '자주쓰는말', '/admin/settings': '설정',
  }
  const pageLabel = (loc: string) =>
    PAGE_LABEL[loc] ?? Object.entries(PAGE_LABEL).find(([k]) => loc.startsWith(k + '/'))?.[1] ?? loc
  const fmtDur = (sec: number) => {
    const s = Math.max(0, Math.round(sec))
    const h = Math.floor(s / 3600), m = Math.round((s % 3600) / 60)
    if (h && m) return `${h}시간 ${m}분`
    if (h) return `${h}시간`
    return `${m}분`
  }

  const theme = themeOf((await cookies()).get(THEME_COOKIE)?.value)

  return (
    <PageContainer>
      <SettingsTabs
        sections={[
          { id: 'profile', label: '프로필', node: <AvatarUploader name={admin} initialUrl={profile?.avatar_url ?? null} initialPosition={profile?.position ?? null} /> },
          { id: 'theme', label: '테마', node: <ThemePicker initial={theme.id} /> },
          ...(approver ? [{ id: 'members', label: pendingCount ? `팀원 승인 ${pendingCount}` : '팀원 승인', node: <MembersApproval members={members} /> }] : []),
          { id: 'categories', label: '일정 카테고리', node: <CategoryEditor categories={categories} usage={usage} /> },
          { id: 'statuses', label: '타임라인 태그', node: <TimelineStatusEditor statuses={statuses} usage={statusUsage} /> },
          { id: 'accounts', label: '계정 종류', node: <AccountCategoryEditor categories={acctCategories} usage={acctUsage} /> },
          ...(owner
            ? [{
                id: 'log',
                label: '접속 기록',
                node: (
                  <>
                    <AccessLogTable summary={summaryRows as AccessSummary[]} days={dayRows as AccessDay[]} />
                    {pageByName.size > 0 && (
                      <section className="mt-10">
                        <SectionTitle count={pageByName.size}>화면별 사용 시간 (최근 7일)</SectionTitle>
          <div className="grid gap-2 sm:grid-cols-2 lg:grid-cols-3">
            {[...pageByName.entries()].map(([name, rows]) => (
              <div key={name} className="border-t border-line py-3">
                <div className="mb-2 text-sm font-semibold text-ink">{name}</div>
                <ul className="flex flex-col gap-1">
                  {rows.slice(0, 8).map(r => (
                    <li key={r.location} className="flex items-baseline justify-between gap-2 text-xs">
                      <span className="truncate text-ink-soft">{pageLabel(r.location)}</span>
                      <span className="shrink-0 tabular-nums text-ink-muted">{fmtDur(r.seconds)}</span>
                    </li>
                  ))}
                </ul>
              </div>
            ))}
          </div>
                      </section>
                    )}
                  </>
                ),
              }]
            : []),
          ...(screenViewer ? [{ id: 'screen', label: '원격 화면', node: <RemoteScreen /> }] : []),
        ]}
      />
    </PageContainer>
  )
}
