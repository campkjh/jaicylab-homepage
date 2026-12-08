import { NextResponse, type NextRequest } from 'next/server'
import { SESSION_COOKIE, verifySession } from '@/lib/auth'
import { syncGov } from '@/lib/gov'

// 정부지원사업 수집. Vercel Cron(vercel.json, 매일 06:00 KST)이 Authorization: Bearer $CRON_SECRET 으로 부른다.
// 관리자 로그인 쿠키가 있어도 손으로 돌릴 수 있다.
export const dynamic = 'force-dynamic'
export const maxDuration = 60

async function authorized(req: NextRequest): Promise<boolean> {
  const secret = process.env.CRON_SECRET
  if (secret && req.headers.get('authorization') === `Bearer ${secret}`) return true
  return Boolean(await verifySession(req.cookies.get(SESSION_COOKIE)?.value))
}

export async function GET(req: NextRequest) {
  if (!(await authorized(req))) {
    return NextResponse.json({ error: '권한이 없습니다.' }, { status: 401, headers: { 'Cache-Control': 'no-store' } })
  }
  try {
    const result = await syncGov()
    return NextResponse.json(result, { status: result.ok ? 200 : 502, headers: { 'Cache-Control': 'no-store' } })
  } catch (err) {
    console.error('[gov-sync] 실패', err)
    return NextResponse.json(
      { ok: false, error: err instanceof Error ? err.message : String(err) },
      { status: 500, headers: { 'Cache-Control': 'no-store' } },
    )
  }
}
