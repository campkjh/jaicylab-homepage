import { NextResponse } from 'next/server'
import { APP_LOCALES, buildAppContent } from '@/lib/app-content'

/** iOS 앱 고객 화면 내용(로그인 없이 보는 공개 글·가격). 배포할 때만 바뀐다. */
export function GET(req: Request) {
  const asked = new URL(req.url).searchParams.get('locale')
  const locale = APP_LOCALES.find(l => l === asked) ?? 'ko'
  return NextResponse.json(buildAppContent(locale), {
    headers: { 'Cache-Control': 'public, max-age=0, s-maxage=600, stale-while-revalidate=86400' },
  })
}
