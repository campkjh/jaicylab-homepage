import 'server-only'
import crypto from 'node:crypto'
import { promisify } from 'node:util'
import { sql } from './db'
import { adminLoginIdOf, adminLoginIds, adminNames } from './auth'

// 팀원 계정(앱 '팀원 어드민' 가입) — 아이디·비밀번호 또는 Apple·카카오로 가입 신청 → 설정 › 팀원 승인에서 승인되면 로그인된다.
// 기존 ADMIN_USERS 계정(이름:비밀번호)은 그대로 쓰고, 아이디 = 그 이름("이름|아이디:비번"이면 그 아이디)이다.
// 세션은 기존 jl_admin(이름 서명) 그대로 — 그래서 이름은 ADMIN_USERS·다른 팀원과 겹치면 안 되고,
// 승인을 거두면(거절·삭제) 그 이름의 세션도 currentAdmin() 에서 막힌다(session.ts).

const scrypt = promisify(crypto.scrypt) as (pw: string, salt: Buffer, len: number) => Promise<Buffer>

export type TeamMemberStatus = 'pending' | 'approved' | 'rejected'
export type TeamMemberProvider = 'password' | 'apple' | 'kakao'

export type TeamMember = {
  id: number
  loginId: string | null
  name: string
  status: TeamMemberStatus
  provider: TeamMemberProvider
  createdAt: string
  decidedAt: string | null
  decidedBy: string | null
}

type Row = {
  id: number
  login_id: string | null
  name: string
  password_hash: string | null
  provider: TeamMemberProvider
  member_id: number | null
  status: TeamMemberStatus
  created_at: string
  decided_at: string | null
  decided_by: string | null
}

let ready: Promise<void> | null = null
export function ensureTeamMemberSchema(): Promise<void> {
  if (!ready) {
    ready = (async () => {
      await sql.query(`CREATE TABLE IF NOT EXISTS admin_members (
        id            serial PRIMARY KEY,
        login_id      text,
        name          text NOT NULL,
        password_hash text,
        provider      text NOT NULL DEFAULT 'password',
        member_id     integer,
        status        text NOT NULL DEFAULT 'pending',
        created_at    timestamptz NOT NULL DEFAULT now(),
        decided_at    timestamptz,
        decided_by    text
      )`)
      await sql.query(`CREATE UNIQUE INDEX IF NOT EXISTS admin_members_login_id ON admin_members (lower(login_id)) WHERE login_id IS NOT NULL`)
      await sql.query(`CREATE UNIQUE INDEX IF NOT EXISTS admin_members_name ON admin_members (name)`)
      await sql.query(`CREATE UNIQUE INDEX IF NOT EXISTS admin_members_member ON admin_members (member_id) WHERE member_id IS NOT NULL`)
    })().catch(err => {
      ready = null
      throw err
    })
  }
  return ready
}

export function publicTeamMember(r: Row): TeamMember {
  return {
    id: r.id,
    loginId: r.login_id,
    name: r.name,
    status: r.status,
    provider: r.provider,
    createdAt: new Date(r.created_at).toISOString(),
    decidedAt: r.decided_at ? new Date(r.decided_at).toISOString() : null,
    decidedBy: r.decided_by,
  }
}

// MARK: 비밀번호(scrypt)

export async function hashPassword(password: string): Promise<string> {
  const salt = crypto.randomBytes(16)
  const key = await scrypt(password, salt, 32)
  return `scrypt$${salt.toString('base64url')}$${key.toString('base64url')}`
}

export async function verifyPassword(password: string, stored: string | null): Promise<boolean> {
  if (!stored) return false
  const [kind, saltB64, keyB64] = stored.split('$')
  if (kind !== 'scrypt' || !saltB64 || !keyB64) return false
  const want = Buffer.from(keyB64, 'base64url')
  const got = await scrypt(password, Buffer.from(saltB64, 'base64url'), want.length)
  return got.length === want.length && crypto.timingSafeEqual(got, want)
}

// MARK: 검사

export const LOGIN_ID_RULE = /^[a-z0-9][a-z0-9._-]{3,19}$/i

/** 이름이 ADMIN_USERS 나 다른 팀원과 겹치나 */
export async function nameTaken(name: string): Promise<boolean> {
  if (adminNames().some(n => n === name)) return true
  await ensureTeamMemberSchema()
  const rows = (await sql`SELECT 1 FROM admin_members WHERE name = ${name} LIMIT 1`) as unknown[]
  return rows.length > 0
}

/** 소셜 가입 이름이 겹치면 뒤에 (2)(3)… */
async function uniqueName(base: string): Promise<string> {
  const clean = base.trim().slice(0, 20) || '팀원'
  if (!(await nameTaken(clean))) return clean
  for (let i = 2; i < 100; i++) {
    const candidate = `${clean}(${i})`
    if (!(await nameTaken(candidate))) return candidate
  }
  return `${clean}-${crypto.randomBytes(2).toString('hex')}`
}

// MARK: 가입·로그인

export async function signUpWithPassword(input: { loginId: string; password: string; name: string }): Promise<TeamMember> {
  await ensureTeamMemberSchema()
  const loginId = input.loginId.trim()
  const lower = loginId.toLowerCase()
  if (adminLoginIds().includes(lower)) throw new TeamMemberError('이미 쓰고 있는 아이디예요.', 409)
  const dup = (await sql`SELECT 1 FROM admin_members WHERE lower(login_id) = ${lower} LIMIT 1`) as unknown[]
  if (dup.length) throw new TeamMemberError('이미 쓰고 있는 아이디예요.', 409)
  const name = input.name.trim()
  if (await nameTaken(name)) throw new TeamMemberError('이미 등록된 이름이에요. 다른 이름(예: 이름+직급)으로 신청해 주세요.', 409)
  const hash = await hashPassword(input.password)
  const rows = (await sql`
    INSERT INTO admin_members (login_id, name, password_hash, provider)
    VALUES (${loginId}, ${name}, ${hash}, 'password')
    RETURNING *`) as Row[]
  return publicTeamMember(rows[0])
}

export type LoginResult =
  | { ok: true; name: string }
  | { ok: false; status: number; error: string; pending?: boolean }

/** 아이디·비밀번호 로그인 — 팀원 계정 먼저, 없으면 ADMIN_USERS(아이디 = 이름) */
export async function loginWithId(loginId: string, password: string, envAuthenticate: (pw: string) => Promise<string | null>): Promise<LoginResult> {
  await ensureTeamMemberSchema()
  const lower = loginId.trim().toLowerCase()
  const rows = (await sql`SELECT * FROM admin_members WHERE lower(login_id) = ${lower} LIMIT 1`) as Row[]
  const row = rows[0]
  if (row && (await verifyPassword(password, row.password_hash))) return decide(row)
  // ADMIN_USERS: 비밀번호로 찾은 계정의 아이디(따로 정한 아이디, 없으면 이름)와 같아야 한다
  const envName = await envAuthenticate(password)
  if (envName && (adminLoginIdOf(envName) === lower || envName.toLowerCase() === lower)) return { ok: true, name: envName }
  return { ok: false, status: 401, error: '아이디 또는 비밀번호가 올바르지 않아요.' }
}

/** Apple·카카오 — 고객 회원(members.id)과 이어진 팀원. 처음이면 승인 대기 신청을 만든다. */
export async function loginWithSocial(memberId: number, provider: 'apple' | 'kakao', fallbackName: string | null): Promise<LoginResult & { created?: boolean }> {
  await ensureTeamMemberSchema()
  const rows = (await sql`SELECT * FROM admin_members WHERE member_id = ${memberId} LIMIT 1`) as Row[]
  if (rows[0]) return decide(rows[0])
  const name = await uniqueName(fallbackName ?? '')
  await sql`INSERT INTO admin_members (name, provider, member_id) VALUES (${name}, ${provider}, ${memberId})`
  return { ok: false, status: 202, pending: true, created: true, error: `${name}님의 팀원 가입을 신청했어요. 승인되면 로그인할 수 있어요.` }
}

function decide(row: Row): LoginResult {
  if (row.status === 'approved') return { ok: true, name: row.name }
  if (row.status === 'pending') return { ok: false, status: 403, pending: true, error: '팀원 승인을 기다리고 있어요. 승인되면 로그인할 수 있어요.' }
  return { ok: false, status: 403, error: '팀원 가입이 승인되지 않았어요. 관리자에게 문의해 주세요.' }
}

// MARK: 승인

/** 승인할 수 있는 사람 = ADMIN_USERS 의 내부 계정(제한 계정 제외). 팀원으로 가입한 사람은 승인 권한이 없다. */
export function canApproveMembers(name: string | null, restricted: (n: string) => boolean): boolean {
  return !!name && adminNames().includes(name) && !restricted(name)
}

export async function listTeamMembers(): Promise<TeamMember[]> {
  await ensureTeamMemberSchema()
  const rows = (await sql`
    SELECT * FROM admin_members
    ORDER BY CASE status WHEN 'pending' THEN 0 WHEN 'approved' THEN 1 ELSE 2 END, created_at DESC`) as Row[]
  return rows.map(publicTeamMember)
}

export async function countPendingMembers(): Promise<number> {
  await ensureTeamMemberSchema()
  const rows = (await sql`SELECT count(*)::int AS n FROM admin_members WHERE status = 'pending'`) as { n: number }[]
  return rows[0]?.n ?? 0
}

export async function decideTeamMember(id: number, action: 'approve' | 'reject' | 'remove', by: string): Promise<TeamMember | null> {
  await ensureTeamMemberSchema()
  if (action === 'remove') {
    const rows = (await sql`DELETE FROM admin_members WHERE id = ${id} RETURNING *`) as Row[]
    return rows[0] ? publicTeamMember(rows[0]) : null
  }
  const status: TeamMemberStatus = action === 'approve' ? 'approved' : 'rejected'
  const rows = (await sql`
    UPDATE admin_members SET status = ${status}, decided_at = now(), decided_by = ${by}
    WHERE id = ${id} RETURNING *`) as Row[]
  return rows[0] ? publicTeamMember(rows[0]) : null
}

/** 세션 이름이 지금 승인된 팀원인가(ADMIN_USERS 가 아닌 이름만 여기로 온다) */
export async function isApprovedMemberName(name: string): Promise<boolean> {
  try {
    await ensureTeamMemberSchema()
    const rows = (await sql`SELECT 1 FROM admin_members WHERE name = ${name} AND status = 'approved' LIMIT 1`) as unknown[]
    return rows.length > 0
  } catch {
    return false
  }
}

export class TeamMemberError extends Error {
  constructor(message: string, readonly status: number) {
    super(message)
  }
}
