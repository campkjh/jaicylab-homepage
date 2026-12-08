import crypto from 'node:crypto'
import { NextResponse } from 'next/server'
import { memberCookie, publicMember, upsertMember } from '@/lib/member'

// iOS 앱의 'Apple로 계속하기' — 기기에서 받은 identityToken(JWT)을 Apple 공개키로 검증한다.
const APPLE_ISS = 'https://appleid.apple.com'
const AUDIENCES = new Set(['com.jaicylab.app'])

type Jwk = crypto.JsonWebKey & { kid: string }
let keyCache: { at: number; keys: Jwk[] } | null = null

async function appleKeys(force = false): Promise<Jwk[]> {
  if (!force && keyCache && Date.now() - keyCache.at < 6 * 3600_000) return keyCache.keys
  const r = await fetch('https://appleid.apple.com/auth/keys', { cache: 'no-store' })
  if (!r.ok) throw new Error('apple keys ' + r.status)
  const { keys } = (await r.json()) as { keys: Jwk[] }
  keyCache = { at: Date.now(), keys }
  return keys
}

async function verifyIdentityToken(token: string) {
  const [h, p, s] = token.split('.')
  if (!h || !p || !s) throw new Error('형식이 잘못된 토큰')
  const header = JSON.parse(Buffer.from(h, 'base64url').toString()) as { kid: string; alg: string }
  if (header.alg !== 'RS256') throw new Error('지원하지 않는 서명')
  let jwk = (await appleKeys()).find(k => k.kid === header.kid)
  if (!jwk) jwk = (await appleKeys(true)).find(k => k.kid === header.kid)
  if (!jwk) throw new Error('키를 찾을 수 없음')
  const ok = crypto.verify('RSA-SHA256', Buffer.from(`${h}.${p}`), crypto.createPublicKey({ key: jwk, format: 'jwk' }), Buffer.from(s, 'base64url'))
  if (!ok) throw new Error('서명 불일치')
  const claims = JSON.parse(Buffer.from(p, 'base64url').toString()) as {
    iss: string; aud: string; exp: number; sub: string; email?: string
  }
  if (claims.iss !== APPLE_ISS) throw new Error('발급자 불일치')
  if (!AUDIENCES.has(claims.aud)) throw new Error('대상 불일치')
  if (claims.exp * 1000 < Date.now()) throw new Error('만료된 토큰')
  if (!claims.sub) throw new Error('사용자 없음')
  return claims
}

export async function POST(req: Request) {
  try {
    const body = (await req.json()) as { identityToken?: string; name?: string | null }
    if (!body.identityToken) return NextResponse.json({ error: 'identityToken 이 필요해요.' }, { status: 400 })
    const claims = await verifyIdentityToken(body.identityToken)
    // 이름은 첫 로그인 때만 기기에서 넘어온다. 이메일은 '나의 이메일 가리기'면 릴레이 주소다.
    const name = typeof body.name === 'string' && body.name.trim() ? body.name.trim().slice(0, 40) : null
    const { member, token } = await upsertMember({ provider: 'apple', providerUserId: claims.sub, name, email: claims.email ?? null })
    const res = NextResponse.json({ token, member: publicMember(member) })
    res.cookies.set(memberCookie(token))
    return res
  } catch (err) {
    console.error('[auth/apple]', err)
    return NextResponse.json({ error: 'Apple 로그인을 확인하지 못했어요.' }, { status: 401 })
  }
}
