import 'server-only'
import { NextResponse } from 'next/server'
import { SESSION_COOKIE, createSession } from './auth'

/** 앱 로그인 응답 — { name } + jl_admin 쿠키(웹 로그인과 같은 설정) */
export async function withAdminSession(name: string, status = 200) {
  const { value, maxAge } = await createSession(name)
  const res = NextResponse.json({ name }, { status })
  res.cookies.set(SESSION_COOKIE, value, {
    httpOnly: true,
    sameSite: 'lax',
    secure: process.env.NODE_ENV === 'production',
    path: '/',
    maxAge,
  })
  return res
}
