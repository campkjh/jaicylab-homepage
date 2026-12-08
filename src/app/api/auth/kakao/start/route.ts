import crypto from 'node:crypto'
import { NextResponse } from 'next/server'
import { sign } from '@/lib/member'

// 카카오 로그인 시작. 앱은 ASWebAuthenticationSession 으로 ?app=1 을 열고, 끝나면 jaicylab://auth 로 돌아온다.
export async function GET(req: Request) {
  const url = new URL(req.url)
  const key = process.env.KAKAO_REST_API_KEY
  const app = url.searchParams.get('app') === '1'
  if (!key) {
    if (app) return NextResponse.redirect('jaicylab://auth?error=unavailable')
    return NextResponse.json({ error: '카카오 로그인이 아직 설정되지 않았어요.' }, { status: 503 })
  }
  const next = url.searchParams.get('next') || '/'
  const nonce = crypto.randomBytes(12).toString('base64url')
  const state = sign({ app, next: next.startsWith('/') && !next.startsWith('//') ? next : '/', n: nonce, exp: Date.now() + 10 * 60_000 })
  const auth = new URL('https://kauth.kakao.com/oauth/authorize')
  auth.searchParams.set('client_id', key)
  auth.searchParams.set('redirect_uri', `${url.origin}/api/auth/kakao/callback`)
  auth.searchParams.set('response_type', 'code')
  auth.searchParams.set('state', state)
  const res = NextResponse.redirect(auth)
  // 콜백이 같은 브라우저에서 왔는지 확인(로그인 CSRF 방지)
  res.cookies.set({ name: 'jl_kstate', value: nonce, httpOnly: true, sameSite: 'lax', secure: url.protocol === 'https:', path: '/api/auth/kakao', maxAge: 600 })
  return res
}
