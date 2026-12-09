import type { TeamMember } from '@/lib/team-members'
import { decideMemberAction } from '@/app/admin/(dashboard)/settings/member-actions'

const PROVIDER: Record<TeamMember['provider'], string> = { password: '아이디', apple: 'Apple', kakao: '카카오' }
const STATUS: Record<TeamMember['status'], { label: string; cls: string }> = {
  pending: { label: '승인 대기', cls: 'bg-amber-500/15 text-amber-600' },
  approved: { label: '승인됨', cls: 'bg-emerald-500/15 text-emerald-600' },
  rejected: { label: '거절됨', cls: 'bg-zinc-500/15 text-ink-muted' },
}

function fmt(iso: string) {
  return new Date(iso).toLocaleString('ko-KR', { timeZone: 'Asia/Seoul', month: 'numeric', day: 'numeric', hour: '2-digit', minute: '2-digit' })
}

function Act({ id, action, label, tone }: { id: number; action: string; label: string; tone: 'primary' | 'soft' | 'danger' }) {
  const cls =
    tone === 'primary'
      ? 'bg-brand text-white hover:opacity-90'
      : tone === 'danger'
        ? 'text-red-500 hover:bg-red-500/10'
        : 'border border-line text-ink-soft hover:bg-line/40'
  return (
    <form action={decideMemberAction}>
      <input type="hidden" name="id" value={id} />
      <input type="hidden" name="action" value={action} />
      <button className={`h-8 rounded-lg px-3 text-xs font-semibold transition ${cls}`}>{label}</button>
    </form>
  )
}

/** 앱에서 '팀원 어드민' 가입 신청(아이디·Apple·카카오)한 사람 — 승인해야 로그인된다 */
export default function MembersApproval({ members }: { members: TeamMember[] }) {
  if (!members.length) {
    return (
      <div className="rounded-xl border border-dashed border-line px-4 py-6 text-center text-sm text-ink-muted">
        아직 가입 신청이 없어요. 팀원이 앱 › 마이 › 팀원 어드민에서 회원가입하면 여기에 나타나요.
      </div>
    )
  }
  return (
    <ul className="divide-y divide-line overflow-hidden rounded-xl border border-line bg-surface">
      {members.map(m => (
        <li key={m.id} className="flex flex-wrap items-center gap-3 px-4 py-3">
          <div className="min-w-0 flex-1">
            <div className="flex items-center gap-2">
              <span className="truncate text-sm font-semibold text-ink">{m.name}</span>
              <span className={`rounded-md px-1.5 py-0.5 text-[11px] font-medium ${STATUS[m.status].cls}`}>{STATUS[m.status].label}</span>
            </div>
            <div className="mt-0.5 truncate text-xs text-ink-muted">
              {PROVIDER[m.provider]}
              {m.loginId ? ` · ${m.loginId}` : ''} · 신청 {fmt(m.createdAt)}
              {m.decidedBy && m.decidedAt ? ` · ${m.decidedBy} ${fmt(m.decidedAt)}` : ''}
            </div>
          </div>
          <div className="flex items-center gap-1.5">
            {m.status !== 'approved' && <Act id={m.id} action="approve" label="승인" tone="primary" />}
            {m.status === 'pending' && <Act id={m.id} action="reject" label="거절" tone="soft" />}
            {m.status === 'approved' && <Act id={m.id} action="reject" label="승인 취소" tone="soft" />}
            <Act id={m.id} action="remove" label="삭제" tone="danger" />
          </div>
        </li>
      ))}
    </ul>
  )
}
