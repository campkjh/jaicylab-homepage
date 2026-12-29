import { NextResponse, type NextRequest } from 'next/server'
import { currentAdmin } from '@/lib/session'
import { ApiError, handleAdminApp } from '@/lib/admin-app'

export const dynamic = 'force-dynamic'
// 계정 AI 칸이 사진을 읽는 동안 기다린다
export const maxDuration = 60

// iOS 앱 네이티브 팀 어드민 JSON API — 경로별 처리는 src/lib/admin-app.ts.
// 인증 = 웹뷰와 같은 jl_admin 쿠키(앱이 Cookie 헤더로 실어 보낸다). 미들웨어는 /api 를 타지 않아 여기서 막는다.
async function handle(req: NextRequest, { params }: { params: Promise<{ path: string[] }> }) {
  const admin = await currentAdmin()
  if (!admin) return NextResponse.json({ error: '로그인이 필요해요.' }, { status: 401 })
  const { path } = await params
  let body: Record<string, unknown> = {}
  if (req.method !== 'GET' && req.method !== 'DELETE') {
    try {
      const parsed = (await req.json()) as unknown
      if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) body = parsed as Record<string, unknown>
    } catch {}
  }
  try {
    const pushToken = req.headers.get('x-push-token')?.trim() || undefined
    const result = await handleAdminApp({ admin, method: req.method, path, body, query: req.nextUrl.searchParams, pushToken })
    return NextResponse.json(result, { headers: { 'Cache-Control': 'no-store' } })
  } catch (e) {
    if (e instanceof ApiError) return NextResponse.json({ error: e.message }, { status: e.status })
    console.error('[admin-app]', req.method, path.join('/'), e)
    return NextResponse.json({ error: '잠시 후 다시 시도해 주세요.' }, { status: 500 })
  }
}

export { handle as GET, handle as POST, handle as PATCH, handle as PUT, handle as DELETE }
