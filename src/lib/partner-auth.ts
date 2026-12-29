import 'server-only'
import crypto from 'node:crypto'
import { cookies } from 'next/headers'
import { ensureCollab } from './collab-schema'
import { sql } from './db'
import { MAX_AGE_SEC } from './auth'

// 협업 계정(밖에 전달하는 계정)의 로그인. 사내 쿠키(jl_admin)와 이름도 서명도 달라서 사내 화면·API 는 이 쿠키로 열리지 않는다.
// 요청마다 DB 를 다시 보므로 끄기·범위 바꾸기·새 비밀번호가 바로 먹는다.

export const PARTNER_COOKIE = 'jl_partner'

export const SECTIONS = ['accounts', 'secrets', 'calendar', 'reports', 'handover'] as const
export type Section = (typeof SECTIONS)[number]
export type Can = Record<Section, boolean>

export type PartnerRow = {
  id: number
  login_id: string
  name: string
  password_hash: string
  client_ids: number[]
  can: Partial<Can>
  active: boolean
  token_version: number
  last_login_at: string | null
}

export const canOf = (raw: Partial<Can> | null): Can => {
  const can = Object.fromEntries(SECTIONS.map(k => [k, raw?.[k] === true])) as Can
  if (!can.accounts) can.secrets = false
  return can
}

function sign(payload: string): Buffer {
  const secret = process.env.ADMIN_SESSION_SECRET
  if (!secret) throw new Error('ADMIN_SESSION_SECRET 환경변수가 없습니다.')
  return crypto.createHmac('sha256', secret).update(`partner:${payload}`).digest()
}

export const partnerCookie = (p: Pick<PartnerRow, 'id' | 'token_version'>) => {
  const payload = `${p.id}-${p.token_version}`
  return {
    name: PARTNER_COOKIE,
    value: `${payload}.${sign(payload).toString('base64url')}`,
    httpOnly: true,
    sameSite: 'lax' as const,
    secure: process.env.NODE_ENV === 'production',
    path: '/',
    maxAge: MAX_AGE_SEC,
  }
}

export async function currentPartner(): Promise<PartnerRow | null> {
  const token = (await cookies()).get(PARTNER_COOKIE)?.value
  const m = /^(\d{1,9})-(\d{1,9})\.([\w-]{43})$/.exec(token ?? '')
  if (!m) return null
  const got = Buffer.from(m[3], 'base64url')
  const want = sign(`${m[1]}-${m[2]}`)
  if (got.length !== want.length || !crypto.timingSafeEqual(got, want)) return null
  await ensureCollab()
  const rows = (await sql`SELECT * FROM partners WHERE id = ${Number(m[1])} AND token_version = ${Number(m[2])} AND active`) as PartnerRow[]
  return rows[0] ?? null
}
