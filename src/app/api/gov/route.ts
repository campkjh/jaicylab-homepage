import { NextResponse, after, type NextRequest } from 'next/server'
import {
  GOV_STALE_MS,
  countGovPrograms,
  getGovSyncState,
  listGovPrograms,
  syncGov,
  type GovScope,
  type GovSort,
} from '@/lib/gov'

// 정부지원사업 목록. 마지막 동기화가 12시간보다 오래되면 응답을 먼저 주고 뒤에서 다시 긁는다.
// 테이블이 비어 있으면(첫 배포) 한 번은 기다렸다가 돌려준다.
export const dynamic = 'force-dynamic'
export const maxDuration = 60

function intParam(v: string | null, def: number, min: number, max: number): number {
  const n = v == null || v === '' ? NaN : Number(v)
  if (!Number.isFinite(n)) return def
  return Math.min(max, Math.max(min, Math.trunc(n)))
}

export async function GET(req: NextRequest) {
  const sp = req.nextUrl.searchParams
  const scope: GovScope = sp.get('scope') === 'all' ? 'all' : 'relevant'
  const sort: GovSort = sp.get('sort') === 'new' ? 'new' : 'deadline'
  const category = sp.get('category')?.trim() || null
  const q = sp.get('q')?.trim().slice(0, 100) || null
  const limit = intParam(sp.get('limit'), 50, 1, 200)
  const offset = intParam(sp.get('offset'), 0, 0, 100_000)

  try {
    let state = await getGovSyncState()
    const stale = !state.syncedAt || Date.now() - new Date(state.syncedAt).getTime() > GOV_STALE_MS

    if (stale && !state.running && !state.recentFailure) {
      if ((await countGovPrograms()) === 0) {
        try {
          await syncGov()
        } catch (err) {
          console.error('[gov] 첫 동기화 실패', err)
        }
        state = await getGovSyncState()
      } else {
        after(async () => {
          try {
            await syncGov()
          } catch (err) {
            console.error('[gov] 백그라운드 동기화 실패', err)
          }
        })
      }
    }

    const result = await listGovPrograms({ scope, category, q, sort, limit, offset })
    return NextResponse.json(
      { ...result, syncedAt: state.syncedAt },
      { headers: { 'Cache-Control': 'public, s-maxage=300, stale-while-revalidate=600' } },
    )
  } catch (err) {
    console.error('[gov] 목록 조회 실패', err)
    return NextResponse.json(
      { error: '정부지원사업 목록을 불러오지 못했어요.' },
      { status: 500, headers: { 'Cache-Control': 'no-store' } },
    )
  }
}
