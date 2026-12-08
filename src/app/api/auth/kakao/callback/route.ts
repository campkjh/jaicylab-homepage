import { NextResponse } from 'next/server'
import { memberCookie, unsign, upsertMember } from '@/lib/member'

type State = { app: boolean; next: string; n: string; exp: number }

function finish(state: State | null, origin: string, result: { token?: string; error?: string }) {
  if (state?.app) {
    const back = new URL('jaicylab://auth')
    if (result.token) back.searchParams.set('token', result.token)
    if (result.error) back.searchParams.set('error', result.error)
    return NextResponse.redirect(back.toString())
  }
  const to = new URL(state?.next || '/my', origin)
  if (result.error) to.searchParams.set('login_error', result.error)
  const res = NextResponse.redirect(to)
  if (result.token) res.cookies.set(memberCookie(result.token))
  return res
}

export async function GET(req: Request) {
  const url = new URL(req.url)
  const state = unsign<State>(url.searchParams.get('state'))
  const nonce = req.headers.get('cookie')?.match(/(?:^|;\s*)jl_kstate=([^;]+)/)?.[1]
  if (!state || state.exp < Date.now() || !nonce || nonce !== state.n) {
    return finish(state, url.origin, { error: 'expired' })
  }
  const code = url.searchParams.get('code')
  if (!code) return finish(state, url.origin, { error: url.searchParams.get('error') === 'access_denied' ? 'cancelled' : 'failed' })

  try {
    const form = new URLSearchParams({
      grant_type: 'authorization_code',
      client_id: process.env.KAKAO_REST_API_KEY ?? '',
      redirect_uri: `${url.origin}/api/auth/kakao/callback`,
      code,
    })
    if (process.env.KAKAO_CLIENT_SECRET) form.set('client_secret', process.env.KAKAO_CLIENT_SECRET)
    const tr = await fetch('https://kauth.kakao.com/oauth/token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded;charset=utf-8' },
      body: form,
    })
    const tok = (await tr.json()) as { access_token?: string; error_description?: string }
    if (!tok.access_token) throw new Error('token: ' + (tok.error_description ?? tr.status))
    const ur = await fetch('https://kapi.kakao.com/v2/user/me', { headers: { Authorization: `Bearer ${tok.access_token}` } })
    const me = (await ur.json()) as {
      id?: number
      properties?: { nickname?: string }
      kakao_account?: { email?: string; is_email_valid?: boolean; profile?: { nickname?: string } }
    }
    if (!me.id) throw new Error('user/me ' + ur.status)
    const email = me.kakao_account?.is_email_valid === false ? null : (me.kakao_account?.email ?? null)
    const { token } = await upsertMember({
      provider: 'kakao',
      providerUserId: String(me.id),
      name: me.kakao_account?.profile?.nickname ?? me.properties?.nickname ?? null,
      email,
    })
    const res = finish(state, url.origin, { token })
    res.cookies.delete({ name: 'jl_kstate', path: '/api/auth/kakao' })
    return res
  } catch (err) {
    console.error('[auth/kakao]', err)
    return finish(state, url.origin, { error: 'failed' })
  }
}
