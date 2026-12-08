import type { Metadata } from 'next'
import { setRequestLocale } from 'next-intl/server'
import { GovClient } from './GovClient'

// 정부지원사업 모음(/gov). 목록은 클라이언트가 /api/gov 에서 받아 온다.
export const metadata: Metadata = {
  title: '정부지원사업 모음',
  description:
    '앱·서비스 개발비로 쓸 수 있는 정부지원사업을 매일 모아 드려요. 예비·초기창업패키지, TIPS, 바우처, R&D 등 K-Startup 모집중 공고를 마감 순으로 정리했습니다.',
  keywords: ['정부지원사업', '창업지원사업', '예비창업패키지', '초기창업패키지', 'TIPS', '바우처', '앱 개발 지원', 'K-Startup'],
  alternates: { canonical: 'https://jaicylab.com/gov' },
  openGraph: {
    title: '정부지원사업 모음 | 제이씨랩',
    description: '앱·서비스 개발비로 쓸 수 있는 정부지원사업을 매일 모아 드려요.',
    url: 'https://jaicylab.com/gov',
    type: 'website',
  },
}

export default async function GovPage({ params }: { params: Promise<{ locale: string }> }) {
  const { locale } = await params
  setRequestLocale(locale)
  return <GovClient />
}
