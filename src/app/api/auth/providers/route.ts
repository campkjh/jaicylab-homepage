import { NextResponse } from 'next/server'

export const dynamic = 'force-dynamic'

// 앱이 로그인 단추를 고를 때 본다. 카카오 키가 들어가면 앱 업데이트 없이 카카오 단추가 나타난다.
export function GET() {
  return NextResponse.json({ kakao: !!process.env.KAKAO_REST_API_KEY, apple: true })
}
