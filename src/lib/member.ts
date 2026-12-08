import 'server-only'
import crypto from 'node:crypto'
import { sql } from './db'

// 고객 회원(카카오·Apple 로그인). 관리자 세션(jl_admin)과는 완전히 별개다.
// 토큰 = base64url(JSON{id,v,iat}).서명 — 앱은 Keychain 에 두고 Bearer 로, 웹은 jl_member 쿠키로 보낸다.

export const MEMBER_COOKIE = 'jl_member'
export const MEMBER_MAX_AGE = 60 * 60 * 24 * 400

export type Member = {
  id: number
  provider: 'kakao' | 'apple'
  name: string | null
  email: string | null
  created_at: string
}

const DDL = [
  `CREATE TABLE IF NOT EXISTS members (
    id               serial PRIMARY KEY,
    provider         text NOT NULL,
    provider_user_id text NOT NULL,
    name             text,
    email            text,
    token_version    integer NOT NULL DEFAULT 1,
    created_at       timestamptz NOT NULL DEFAULT now(),
    last_login_at    timestamptz NOT NULL DEFAULT now(),
    UNIQUE (provider, provider_user_id)
  )`,
  `CREATE TABLE IF NOT EXISTS member_saved_programs (
    member_id  integer NOT NULL REFERENCES members(id) ON DELETE CASCADE,
    program_id integer NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (member_id, program_id)
  )`,
  `CREATE TABLE IF NOT EXISTS inquiries (
    id         serial PRIMARY KEY,
    member_id  integer REFERENCES members(id) ON DELETE SET NULL,
    name       text NOT NULL,
    phone      text NOT NULL,
    email      text,
    memo       text,
    kind       text NOT NULL DEFAULT 'contact',
    created_at timestamptz NOT NULL DEFAULT now()
  )`,
  `CREATE INDEX IF NOT EXISTS idx_inquiries_member ON inquiries(member_id)`,
]

let ready: Promise<void> | null = null
export function ensureMemberSchema(): Promise<void> {
  if (!ready) {
    ready = (async () => {
      for (const stmt of DDL) await sql.query(stmt)
    })().catch(err => {
      ready = null
      throw err
    })
  }
  return ready
}

function secret(): string {
  const s = process.env.MEMBER_SESSION_SECRET || process.env.ADMIN_SESSION_SECRET
  if (!s) throw new Error('MEMBER_SESSION_SECRET 환경변수가 없습니다.')
  // 관리자 세션 비밀값을 빌려 쓰더라도 서명이 서로 호환되지 않게 용도를 섞는다.
  return `${s}:member`
}

const b64u = (buf: Buffer | string) => Buffer.from(buf).toString('base64url')

export function sign(payload: object): string {
  const body = b64u(JSON.stringify(payload))
  const sig = crypto.createHmac('sha256', secret()).update(body).digest('base64url')
  return `${body}.${sig}`
}

export function unsign<T>(token: string | null | undefined): T | null {
  if (!token) return null
  const [body, sig] = token.split('.')
  if (!body || !sig) return null
  const expected = crypto.createHmac('sha256', secret()).update(body).digest()
  const given = Buffer.from(sig, 'base64url')
  if (given.length !== expected.length || !crypto.timingSafeEqual(given, expected)) return null
  try {
    return JSON.parse(Buffer.from(body, 'base64url').toString('utf8')) as T
  } catch {
    return null
  }
}

export function memberToken(id: number, version: number): string {
  return sign({ m: id, v: version, iat: Math.floor(Date.now() / 1000) })
}

/** 쿠키 또는 Authorization: Bearer 에서 회원을 찾는다. 탈퇴·토큰 무효화(version)도 여기서 걸러진다. */
export async function memberFromRequest(req: Request): Promise<Member | null> {
  const auth = req.headers.get('authorization')
  let token = auth?.startsWith('Bearer ') ? auth.slice(7).trim() : null
  if (!token) {
    const cookie = req.headers.get('cookie') ?? ''
    const m = cookie.match(/(?:^|;\s*)jl_member=([^;]+)/)
    token = m ? decodeURIComponent(m[1]) : null
  }
  return memberFromToken(token)
}

export async function memberFromToken(token: string | null | undefined): Promise<Member | null> {
  const p = unsign<{ m: number; v: number }>(token)
  if (!p || typeof p.m !== 'number') return null
  await ensureMemberSchema()
  const rows = (await sql`
    SELECT id, provider, name, email, token_version, to_char(created_at AT TIME ZONE 'Asia/Seoul', 'YYYY-MM-DD') AS created_at
    FROM members WHERE id = ${p.m}
  `) as (Member & { token_version: number })[]
  const row = rows[0]
  if (!row || row.token_version !== p.v) return null
  return { id: row.id, provider: row.provider, name: row.name, email: row.email, created_at: row.created_at }
}

/** 로그인 성공 시 회원을 만들거나 갱신하고 새 토큰을 준다. 이름·이메일은 새 값이 있을 때만 덮어쓴다. */
export async function upsertMember(input: {
  provider: 'kakao' | 'apple'
  providerUserId: string
  name?: string | null
  email?: string | null
}): Promise<{ member: Member; token: string }> {
  await ensureMemberSchema()
  const rows = (await sql`
    INSERT INTO members (provider, provider_user_id, name, email)
    VALUES (${input.provider}, ${input.providerUserId}, ${input.name ?? null}, ${input.email ?? null})
    ON CONFLICT (provider, provider_user_id) DO UPDATE SET
      name = COALESCE(EXCLUDED.name, members.name),
      email = COALESCE(EXCLUDED.email, members.email),
      last_login_at = now()
    RETURNING id, provider, name, email, token_version, to_char(created_at AT TIME ZONE 'Asia/Seoul', 'YYYY-MM-DD') AS created_at
  `) as (Member & { token_version: number })[]
  const r = rows[0]
  return {
    member: { id: r.id, provider: r.provider, name: r.name, email: r.email, created_at: r.created_at },
    token: memberToken(r.id, r.token_version),
  }
}

export async function deleteMember(id: number): Promise<{ provider: string; provider_user_id: string } | null> {
  await ensureMemberSchema()
  const rows = (await sql`DELETE FROM members WHERE id = ${id} RETURNING provider, provider_user_id`) as {
    provider: string
    provider_user_id: string
  }[]
  return rows[0] ?? null
}

export function memberCookie(token: string) {
  return {
    name: MEMBER_COOKIE,
    value: token,
    httpOnly: true,
    sameSite: 'lax' as const,
    secure: process.env.NODE_ENV === 'production',
    path: '/',
    maxAge: MEMBER_MAX_AGE,
  }
}

export function publicMember(m: Member) {
  return { id: m.id, provider: m.provider, name: m.name, email: m.email, joinedAt: m.created_at }
}
