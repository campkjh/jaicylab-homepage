import { sql } from '@/lib/db'

// 정부지원사업(창업지원 공고) 모음.
// 출처: K-Startup 창업지원포털 "모집중" 목록 HTML(키 필요 없음). RSS 에는 기관·마감일이 없어 목록 HTML 을 읽는다.
// 목록은 탭 두 개로 나뉘고 서로 겹치지 않는다: PBC010(중앙부처·지자체·공공기관), PBC020(민간기관·교육기관).
//
// date 컬럼은 반드시 to_char(col, 'YYYY-MM-DD') 로 뽑는다(그냥 받으면 KST 에서 하루 밀린다 — db.ts 주석 참고).

const SOURCE = 'kstartup'
const LIST_URL = 'https://www.k-startup.go.kr/web/contents/bizpbanc-ongoing.do'
const UA =
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36'
const TABS = ['PBC010', 'PBC020'] as const
const MAX_PAGES = 40
const PAGE_GAP_MS = 300

/** 마지막 성공 동기화가 이보다 오래되면 /api/gov 가 백그라운드로 다시 긁는다. */
export const GOV_STALE_MS = 12 * 60 * 60 * 1000

export function kstartupDetailUrl(id: string): string {
  return `${LIST_URL}?schM=view&pbancSn=${encodeURIComponent(id)}`
}

// ───────────────────────── 스키마 ─────────────────────────

// Neon HTTP 드라이버는 한 번에 한 문장만 실행할 수 있어 DDL 을 하나씩 돌린다. (db.ts 의 ensureSchema 와 같은 방식)
const GOV_DDL = [
  `CREATE TABLE IF NOT EXISTS gov_programs (
    id            serial PRIMARY KEY,
    source        text NOT NULL,
    source_id     text NOT NULL,
    title         text NOT NULL,
    summary       text,
    org           text,
    agency        text,
    category      text,
    tags          text[] NOT NULL DEFAULT '{}',
    posted_at     date,
    start_at      date,
    end_at        date,
    url           text NOT NULL,
    views         integer NOT NULL DEFAULT 0,
    score         integer NOT NULL DEFAULT 0,
    relevant      boolean NOT NULL DEFAULT false,
    active        boolean NOT NULL DEFAULT true,
    first_seen_at timestamptz NOT NULL DEFAULT now(),
    last_seen_at  timestamptz NOT NULL DEFAULT now(),
    UNIQUE (source, source_id)
  )`,
  `CREATE INDEX IF NOT EXISTS gov_programs_active_end_idx ON gov_programs (active, end_at)`,
  // 동기화 기록. 마지막 성공 시각(finished_at, ok=true)과 건수를 남긴다.
  `CREATE TABLE IF NOT EXISTS gov_sync_log (
    id          serial PRIMARY KEY,
    source      text NOT NULL,
    started_at  timestamptz NOT NULL DEFAULT now(),
    finished_at timestamptz,
    ok          boolean NOT NULL DEFAULT false,
    complete    boolean,
    pages       integer,
    fetched     integer,
    upserted    integer,
    relevant    integer,
    deactivated integer,
    error       text
  )`,
  `CREATE INDEX IF NOT EXISTS gov_sync_log_source_idx ON gov_sync_log (source, started_at DESC)`,
]

let govReady: Promise<void> | null = null

export function ensureGovSchema(): Promise<void> {
  if (!govReady) {
    govReady = (async () => {
      if (!process.env.DATABASE_URL) throw new Error('DATABASE_URL 환경변수가 없습니다.')
      for (const stmt of GOV_DDL) await sql.query(stmt)
    })().catch(err => {
      govReady = null // 다음 요청에서 다시 시도할 수 있게
      throw err
    })
  }
  return govReady
}

// ───────────────────────── 수집 ─────────────────────────

export type GovRawItem = {
  sourceId: string
  title: string
  /** 목록 아래줄 첫 칸(사업명). 제목과 같으면 null */
  summary: string | null
  org: string | null
  /** 공공 · 민간 · 교육 · 지자체 */
  agency: string | null
  /** 사업화 · 시설ㆍ공간ㆍ보육 · 멘토링ㆍ컨설팅ㆍ교육 … */
  category: string | null
  postedAt: string | null
  startAt: string | null
  endAt: string | null
  views: number
  url: string
}

const NAMED_ENTITIES: Record<string, string> = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: ' ', middot: '·' }

function decodeEntities(s: string): string {
  return s.replace(/&(#x[0-9a-f]+|#\d+|[a-z]+);/gi, (m, e: string) => {
    if (e[0] === '#') {
      const code = e[1] === 'x' || e[1] === 'X' ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10)
      return Number.isFinite(code) && code > 0 && code < 0x110000 ? String.fromCodePoint(code) : m
    }
    return NAMED_ENTITIES[e.toLowerCase()] ?? m
  })
}

/** 태그 제거 + 엔티티 풀기 + 공백 정리 */
function cleanText(html: string): string {
  return decodeEntities(html.replace(/<[^>]*>/g, ' ')).replace(/\s+/g, ' ').trim()
}

function pickDate(s: string): string | null {
  const m = s.match(/(\d{4})[-.](\d{2})[-.](\d{2})/)
  return m ? `${m[1]}-${m[2]}-${m[3]}` : null
}

/**
 * 목록 페이지 HTML 에서 공고를 뽑는다.
 * 페이지 위 슬라이드(ann_slide-wrap)는 목록과 같은 공고가 중복으로 들어 있어 건너뛰고,
 * id="bizPbancList" 안의 <li class="notice"> 만 읽는다.
 * 목록 영역 자체가 없으면(차단·마크업 변경) null 을 돌려준다.
 */
export function parseKStartupList(html: string): GovRawItem[] | null {
  const start = html.indexOf('id="bizPbancList"')
  if (start < 0) return null
  let end = html.indexOf('class="paginate"', start)
  if (end < 0) end = html.length
  const list = html.slice(start, end)

  const out: GovRawItem[] = []
  for (const chunk of list.split(/<li class="notice"\s*>/).slice(1)) {
    const id = chunk.match(/go_view\((\d+)\)/)?.[1]
    if (!id) continue // "등록된 데이터가 없습니다." 줄

    const titleHtml = chunk.match(/<p class="tit">([\s\S]*?)<\/p>/)?.[1]
    const title = titleHtml ? cleanText(titleHtml) : ''
    if (!title) continue

    let agency: string | null = null
    let category: string | null = null
    for (const m of chunk.matchAll(/<span class="flag ([^"]*)">([\s\S]*?)<\/span>/g)) {
      const cls = m[1]
      const text = cleanText(m[2])
      if (!text) continue
      if (/\bagency\b/.test(cls)) agency ??= text
      else if (/\btype\d+\b/.test(cls)) category ??= text
      // "flag day"(D-8 · 오늘마감)는 우리가 마감일로 다시 계산한다.
    }

    let postedAt: string | null = null
    let startAt: string | null = null
    let endAt: string | null = null
    let views = 0
    const plain: string[] = []
    for (const m of chunk.matchAll(/<span class="list">([\s\S]*?)<\/span>/g)) {
      const t = cleanText(m[1])
      if (!t) continue
      if (t.startsWith('등록일자')) postedAt = pickDate(t)
      else if (t.startsWith('시작일자')) startAt = pickDate(t)
      else if (t.startsWith('마감일자')) endAt = pickDate(t)
      else if (t.startsWith('조회')) views = parseInt(t.replace(/[^\d]/g, ''), 10) || 0
      else plain.push(t)
    }
    // 아래줄 순서: 사업명, 기관명, 등록일자, 시작일자, 마감일자, 조회
    const summaryRaw = plain.length >= 2 ? plain[0] : null
    const org = plain.length >= 2 ? plain[1] : (plain[0] ?? null)

    out.push({
      sourceId: id,
      title,
      summary: summaryRaw && summaryRaw !== title ? summaryRaw : null,
      org,
      agency,
      category,
      postedAt,
      startAt,
      endAt,
      views,
      url: kstartupDetailUrl(id),
    })
  }
  return out
}

const sleep = (ms: number) => new Promise(r => setTimeout(r, ms))

async function fetchListPage(tab: string, page: number): Promise<string> {
  const url = `${LIST_URL}?page=${page}&pbancClssCd=${tab}`
  let lastErr: unknown
  for (let attempt = 0; attempt < 2; attempt++) {
    try {
      const res = await fetch(url, {
        headers: {
          'User-Agent': UA,
          Accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
          'Accept-Language': 'ko-KR,ko;q=0.9,en;q=0.5',
        },
        cache: 'no-store',
        signal: AbortSignal.timeout(15_000),
      })
      if (!res.ok) throw new Error(`HTTP ${res.status}`)
      return await res.text()
    } catch (err) {
      lastErr = err
      if (attempt === 0) await sleep(1000)
    }
  }
  throw new Error(`${tab} ${page}쪽: ${lastErr instanceof Error ? lastErr.message : String(lastErr)}`)
}

export type FetchResult = {
  items: GovRawItem[]
  pages: number
  /** 모든 탭을 끝까지(새 id 가 없는 쪽까지) 읽었으면 true. 중간에 실패하면 false → 사라진 공고 비활성화를 건너뛴다. */
  complete: boolean
  errors: string[]
}

/** K-Startup 모집중 공고 전체. 탭마다 1쪽부터 차례로, 새 id 가 안 나오는 쪽에서 멈춘다(최대 40쪽). */
export async function fetchKStartup(): Promise<FetchResult> {
  const byId = new Map<string, GovRawItem>()
  const errors: string[] = []
  let pages = 0
  let complete = true

  for (const tab of TABS) {
    for (let page = 1; page <= MAX_PAGES; page++) {
      if (pages > 0) await sleep(PAGE_GAP_MS)
      let html: string
      try {
        html = await fetchListPage(tab, page)
      } catch (err) {
        errors.push(err instanceof Error ? err.message : String(err))
        complete = false
        break
      }
      pages++
      const items = parseKStartupList(html)
      if (!items) {
        errors.push(`${tab} ${page}쪽: 목록 영역을 찾지 못함`)
        complete = false
        break
      }
      let fresh = 0
      for (const it of items) {
        if (!byId.has(it.sourceId)) {
          byId.set(it.sourceId, it)
          fresh++
        }
      }
      if (fresh === 0) break
      if (page === MAX_PAGES) complete = false
    }
  }
  return { items: [...byId.values()], pages, complete, errors }
}

// ───────────────────────── 관련도 점수 ─────────────────────────
// "앱·소프트웨어 제품을 만드는 데 돈을 댈 수 있는 사업인가"를 가늠한다.
// 공간·입주, 행사·네트워킹, 채용 장려금, 비자·귀화, 주관기관(기관용) 모집은 깎는다.
// 실제 목록을 보고 맞춘 값이다(2026-12 기준 144건).

const L = '(?<![A-Za-z])'
const R = '(?![A-Za-z])'

type Rule = { re: RegExp; w: number; tag?: string }

const POSITIVE: Rule[] = [
  { re: /앱|어플|애플리케이션/, w: 4, tag: '앱' },
  { re: /모바일/, w: 3, tag: '모바일' },
  { re: new RegExp(`소프트웨어|${L}SW${R}`), w: 3, tag: 'SW' },
  { re: new RegExp(`${L}ICT${R}`), w: 3, tag: 'ICT' },
  { re: new RegExp(`${L}IT${R}`), w: 2, tag: 'IT' },
  { re: /디지털/, w: 2, tag: '디지털' },
  { re: new RegExp(`${L}(AI|AX)${R}|인공지능`), w: 3, tag: 'AI' },
  { re: /데이터/, w: 2, tag: '데이터' },
  { re: /클라우드/, w: 3, tag: '클라우드' },
  { re: /플랫폼/, w: 1, tag: '플랫폼' },
  // 정보화 = 업무 시스템·앱 구축 지원
  { re: /정보화/, w: 4, tag: '정보화' },
  { re: /비대면/, w: 2, tag: '비대면' },
  { re: /스마트/, w: 1, tag: '스마트' },
  { re: /바우처/, w: 3, tag: '바우처' },
  { re: new RegExp(`시제품|제품\\s?개발|${L}MVP${R}`), w: 4, tag: '시제품' },
  { re: /사업화/, w: 2, tag: '사업화' },
  { re: /예비\s?창업/, w: 3, tag: '예비창업' },
  { re: /초기\s?창업/, w: 3, tag: '초기창업' },
  { re: /창업\s?도약/, w: 3, tag: '창업도약' },
  { re: /창업\s?패키지|성공\s?패키지/, w: 2, tag: '창업패키지' },
  { re: /창업\s?사관학교/, w: 3, tag: '창업사관학교' },
  { re: new RegExp(`R&D|기술\\s?개발|연구\\s?개발`), w: 3, tag: 'R&D' },
  { re: new RegExp(`${L}TIPS${R}|팁스`), w: 3, tag: 'TIPS' },
  // 투자로 이어지는 엑셀러레이팅·시드 프로그램
  { re: new RegExp(`투자\\s?연계|${L}LIPS${R}|(?<![가-힣])립스|시드|씨드|${L}Seed${R}|인셉션|창공|액셀러레이팅|엑셀러레이팅`, 'i'), w: 2, tag: '투자연계' },
  { re: new RegExp(`오픈\\s?이노베이션|${L}PoC${R}`), w: 2, tag: '오픈이노베이션' },
  { re: /실증/, w: 2, tag: '실증' },
  { re: /사업비|지원금|자금\s?지원/, w: 2, tag: '자금지원' },
  // 한 해 창업지원사업 전체 목록
  { re: /통합\s?공고/, w: 2, tag: '통합공고' },
  { re: /콘텐츠/, w: 1, tag: '콘텐츠' },
]

const NEGATIVE: Rule[] = [
  // 공간·입주
  { re: /입주|입점|임대|대관|공유\s?오피스|공유형\s?공간|보육센터|멤버십|Membership|수의계약|상가|기숙사|스튜디오/i, w: -4 },
  // 행사·네트워킹
  { re: /행사|세미나|포럼|네트워킹|밋업|데모데이|설명회|성과\s?공유회|컨퍼런스|파트너링|홈\s?커밍|Home\s?Coming|커뮤니티|참관|상담회/i, w: -3 },
  // 교육 프로그램(개발비가 아니라 수업)
  { re: /특강|교육생|아카데미|마스터\s?클래스|무료\s?교육|교육\s?지원|과정\s?참여자/, w: -3 },
  // 기관용 공고(창업기업이 신청하는 게 아님)
  { re: /주관기관|운영기관|운영\s?제안|위원단|평가위원|협의체|회원\s?모집/, w: -8 },
  // 채용·인건비 장려금
  { re: /일자리|장려금|인턴|구인|구직|취업|채용/, w: -6 },
  // 비자·귀화
  { re: /비자|귀화|visa|naturalization/i, w: -10 },
  // 노무·세무·인증 대행류
  { re: /노무|노동|이익잉여금|가지급금|세무|벤처\s?확인|벤처기업\s?인증|인증\s?(획득|준비)/, w: -4 },
  { re: /통역|언론\s?홍보|기사\s?배포/, w: -3 },
  { re: /특허|지식재산/, w: -3 },
  { re: /수요\s?조사/, w: -3 },
  // 앱과 거리가 먼 업종
  { re: /농촌|농산업|식품|가죽|패션|3D\s?프린팅|금형|양산|하드웨어|제조|카페|관광|마이스|기후테크|바이오/, w: -2 },
]

const CATEGORY_WEIGHT: [RegExp, number][] = [
  [/사업화/, 3],
  [/기술개발|R&D/, 3],
  [/판로|해외진출/, 1],
  [/글로벌/, 1],
  [/융자|보증/, 1],
  [/멘토링|컨설팅/, 0],
  [/창업교육/, -1],
  [/시설|공간|보육/, -2],
  [/행사|네트워크/, -3],
  [/인력/, -3],
]

// ICT·디지털 전담 기관이 낸 공고는 조금 올린다.
const ICT_ORG = /정보통신산업진흥원|정보통신기획평가원|지능정보사회진흥원|데이터산업진흥원|디지털혁신진흥원|정보산업진흥원|소프트웨어|콘텐츠진흥원|정보문화산업진흥원/

/** 이 점수 이상이면 "추천" */
export const RELEVANT_MIN_SCORE = 4

export function scoreProgram(
  p: Pick<GovRawItem, 'title' | 'summary' | 'org' | 'category'> & { agency?: string | null },
): {
  score: number
  tags: string[]
  relevant: boolean
} {
  const text = `${p.title} ${p.summary ?? ''}`
  let score = 0
  const tags: string[] = []

  for (const r of POSITIVE) {
    if (r.re.test(text)) {
      score += r.w
      if (r.tag && !tags.includes(r.tag)) tags.push(r.tag)
    }
  }
  for (const r of NEGATIVE) if (r.re.test(text)) score += r.w
  if (p.category) {
    const hit = CATEGORY_WEIGHT.find(([re]) => re.test(p.category!))
    if (hit) score += hit[1]
  }
  if (p.org && ICT_ORG.test(p.org)) score += 1
  // 민간 탭에는 컨설팅·홍보 대행 광고성 글이 섞여 있어 살짝 깎는다.
  if (p.agency === '민간') score -= 1

  return { score, tags, relevant: score >= RELEVANT_MIN_SCORE }
}

// ───────────────────────── 동기화 ─────────────────────────

export type GovSyncResult = {
  ok: boolean
  fetched: number
  upserted: number
  relevant: number
  deactivated: number
  pages: number
  complete: boolean
  errors: string[]
  ms: number
}

let inflight: Promise<GovSyncResult> | null = null

/** 한 인스턴스 안에서 겹쳐 부르면 진행 중인 동기화를 같이 기다린다. */
export function syncGov(): Promise<GovSyncResult> {
  if (!inflight) {
    inflight = runSync().finally(() => {
      inflight = null
    })
  }
  return inflight
}

async function runSync(): Promise<GovSyncResult> {
  const t0 = Date.now()
  await ensureGovSchema()
  const [{ id: logId }] = (await sql`
    INSERT INTO gov_sync_log (source) VALUES (${SOURCE}) RETURNING id
  `) as { id: number }[]

  try {
    const { items, pages, complete, errors } = await fetchKStartup()
    const runAt = new Date().toISOString()

    let upserted = 0
    let relevantCount = 0
    if (items.length) {
      const cols = {
        sourceId: [] as string[], title: [] as string[], summary: [] as (string | null)[],
        org: [] as (string | null)[], agency: [] as (string | null)[], category: [] as (string | null)[],
        tags: [] as string[], postedAt: [] as (string | null)[], startAt: [] as (string | null)[],
        endAt: [] as (string | null)[], url: [] as string[], views: [] as number[],
        score: [] as number[], relevant: [] as boolean[],
      }
      for (const it of items) {
        const s = scoreProgram(it)
        if (s.relevant) relevantCount++
        cols.sourceId.push(it.sourceId)
        cols.title.push(it.title)
        cols.summary.push(it.summary)
        cols.org.push(it.org)
        cols.agency.push(it.agency)
        cols.category.push(it.category)
        // text[] 의 배열은 unnest 로 못 펴므로 '|' 로 이어 보내고 SQL 에서 다시 나눈다.
        cols.tags.push(s.tags.join('|'))
        cols.postedAt.push(it.postedAt)
        cols.startAt.push(it.startAt)
        cols.endAt.push(it.endAt)
        cols.url.push(it.url)
        cols.views.push(it.views)
        cols.score.push(s.score)
        cols.relevant.push(s.relevant)
      }
      const rows = (await sql.query(
        `INSERT INTO gov_programs
           (source, source_id, title, summary, org, agency, category, tags,
            posted_at, start_at, end_at, url, views, score, relevant, active, first_seen_at, last_seen_at)
         SELECT $1, u.source_id, u.title, u.summary, u.org, u.agency, u.category,
                CASE WHEN u.tags = '' THEN '{}'::text[] ELSE string_to_array(u.tags, '|') END,
                u.posted_at::date, u.start_at::date, u.end_at::date, u.url, u.views, u.score, u.relevant,
                true, $16::timestamptz, $16::timestamptz
         FROM unnest($2::text[], $3::text[], $4::text[], $5::text[], $6::text[], $7::text[], $8::text[],
                     $9::text[], $10::text[], $11::text[], $12::text[], $13::int[], $14::int[], $15::boolean[])
              AS u(source_id, title, summary, org, agency, category, tags,
                   posted_at, start_at, end_at, url, views, score, relevant)
         ON CONFLICT (source, source_id) DO UPDATE SET
           title = EXCLUDED.title, summary = EXCLUDED.summary, org = EXCLUDED.org,
           agency = EXCLUDED.agency, category = EXCLUDED.category, tags = EXCLUDED.tags,
           posted_at = EXCLUDED.posted_at, start_at = EXCLUDED.start_at, end_at = EXCLUDED.end_at,
           url = EXCLUDED.url, views = EXCLUDED.views, score = EXCLUDED.score, relevant = EXCLUDED.relevant,
           active = true, last_seen_at = EXCLUDED.last_seen_at
         RETURNING id`,
        [
          SOURCE, cols.sourceId, cols.title, cols.summary, cols.org, cols.agency, cols.category, cols.tags,
          cols.postedAt, cols.startAt, cols.endAt, cols.url, cols.views, cols.score, cols.relevant, runAt,
        ],
      )) as { id: number }[]
      upserted = rows.length
    }

    // 이번에 안 보인 공고는 모집이 끝났거나 내려간 것. 목록을 끝까지 다 읽었을 때만 내린다.
    let deactivated = 0
    if (items.length > 0 && complete) {
      const rows = (await sql`
        UPDATE gov_programs SET active = false
        WHERE source = ${SOURCE} AND active AND last_seen_at < ${runAt}::timestamptz
        RETURNING id
      `) as { id: number }[]
      deactivated = rows.length
    }

    const ok = items.length > 0
    const errText = errors.length ? errors.join(' / ') : ok ? null : '가져온 공고가 없습니다.'
    await sql`
      UPDATE gov_sync_log SET finished_at = now(), ok = ${ok}, complete = ${complete}, pages = ${pages},
        fetched = ${items.length}, upserted = ${upserted}, relevant = ${relevantCount},
        deactivated = ${deactivated}, error = ${errText}
      WHERE id = ${logId}
    `
    // 기록은 90일만 남긴다.
    await sql`DELETE FROM gov_sync_log WHERE source = ${SOURCE} AND started_at < now() - interval '90 days'`
    return { ok, fetched: items.length, upserted, relevant: relevantCount, deactivated, pages, complete, errors, ms: Date.now() - t0 }
  } catch (err) {
    const msg = err instanceof Error ? err.message : String(err)
    await sql`UPDATE gov_sync_log SET finished_at = now(), ok = false, error = ${msg} WHERE id = ${logId}`.catch(() => {})
    throw err
  }
}

export type GovSyncState = {
  /** 마지막 성공 동기화 시각(ISO). 없으면 null */
  syncedAt: string | null
  /** 10분 안에 시작했는데 아직 안 끝난 동기화가 있으면 true (다른 인스턴스 포함) */
  running: boolean
  /** 10분 안에 실패한 시도가 있으면 true — 원본 사이트를 연달아 두드리지 않게 */
  recentFailure: boolean
}

export async function getGovSyncState(): Promise<GovSyncState> {
  await ensureGovSchema()
  const [row] = (await sql`
    SELECT
      (SELECT max(finished_at) FROM gov_sync_log WHERE source = ${SOURCE} AND ok) AS synced_at,
      EXISTS (SELECT 1 FROM gov_sync_log WHERE source = ${SOURCE} AND finished_at IS NULL
              AND started_at > now() - interval '10 minutes') AS running,
      EXISTS (SELECT 1 FROM gov_sync_log WHERE source = ${SOURCE} AND NOT ok AND finished_at IS NOT NULL
              AND started_at > now() - interval '10 minutes') AS recent_failure
  `) as { synced_at: string | Date | null; running: boolean; recent_failure: boolean }[]
  const syncedAt = row?.synced_at ? new Date(row.synced_at).toISOString() : null
  return { syncedAt, running: Boolean(row?.running), recentFailure: Boolean(row?.recent_failure) }
}

// ───────────────────────── 조회 ─────────────────────────

export type GovScope = 'relevant' | 'all'
export type GovSort = 'deadline' | 'new'

export type GovProgram = {
  id: number
  title: string
  org: string | null
  category: string | null
  tags: string[]
  startAt: string | null
  endAt: string | null
  /** 마감까지 남은 날(KST). 오늘 마감이면 0, 마감일이 없으면 null */
  dday: number | null
  postedAt: string | null
  url: string
  views: number
  relevant: boolean
  /** 최근 3일(오늘 포함) 안에 등록 */
  isNew: boolean
}

export type GovListQuery = {
  scope: GovScope
  category?: string | null
  q?: string | null
  sort: GovSort
  limit: number
  offset: number
}

export type GovListResult = {
  items: GovProgram[]
  total: number
  categories: { name: string; count: number }[]
  /** 토글에 띄울 숫자: 검색어까지 반영, 분류는 반영하지 않음 */
  scopeCounts: { relevant: number; all: number }
}

const KST_TODAY = `(now() AT TIME ZONE 'Asia/Seoul')::date`

async function selectRows<T>(text: string, params: unknown[]): Promise<T[]> {
  return (await sql.query(text, params)) as T[]
}

export async function listGovPrograms(query: GovListQuery): Promise<GovListResult> {
  await ensureGovSchema()

  // 공통 조건: 활성 + 마감 안 지남 (+ 검색어)
  const base: string[] = ['active', `(end_at IS NULL OR end_at >= ${KST_TODAY})`]
  const params: unknown[] = []
  const q = query.q?.trim()
  if (q) {
    params.push(`%${q.replace(/[\\%_]/g, m => `\\${m}`)}%`)
    base.push(`(title ILIKE $${params.length} OR org ILIKE $${params.length} OR summary ILIKE $${params.length})`)
  }

  const scoped = [...base]
  if (query.scope === 'relevant') scoped.push('relevant')

  const filtered = [...scoped]
  const listParams = [...params]
  if (query.category) {
    listParams.push(query.category)
    filtered.push(`category = $${listParams.length}`)
  }

  const order =
    query.sort === 'new'
      ? 'posted_at DESC NULLS LAST, id DESC'
      : 'end_at ASC NULLS LAST, posted_at DESC NULLS LAST, id DESC'

  const pageParams = [...listParams, query.limit, query.offset]
  const itemsSql = `
    SELECT id, title, org, category, tags, url, views, relevant,
           to_char(start_at, 'YYYY-MM-DD') AS start_at,
           to_char(end_at, 'YYYY-MM-DD') AS end_at,
           to_char(posted_at, 'YYYY-MM-DD') AS posted_at,
           (end_at - ${KST_TODAY})::int AS dday,
           COALESCE(posted_at >= ${KST_TODAY} - 2, false) AS is_new
    FROM gov_programs
    WHERE ${filtered.join(' AND ')}
    ORDER BY ${order}
    LIMIT $${pageParams.length - 1} OFFSET $${pageParams.length}`

  const [rows, totalRows, catRows, scopeRows] = await Promise.all([
    selectRows<Record<string, unknown>>(itemsSql, pageParams),
    selectRows<{ n: number }>(`SELECT count(*)::int AS n FROM gov_programs WHERE ${filtered.join(' AND ')}`, listParams),
    selectRows<{ name: string; count: number }>(
      `SELECT category AS name, count(*)::int AS count FROM gov_programs
       WHERE ${scoped.join(' AND ')} AND category IS NOT NULL
       GROUP BY category ORDER BY count DESC, category`,
      params,
    ),
    selectRows<{ relevant: number; all: number }>(
      `SELECT count(*) FILTER (WHERE relevant)::int AS relevant, count(*)::int AS "all"
       FROM gov_programs WHERE ${base.join(' AND ')}`,
      params,
    ),
  ])

  const items: GovProgram[] = rows.map(r => ({
    id: r.id as number,
    title: r.title as string,
    org: (r.org as string | null) ?? null,
    category: (r.category as string | null) ?? null,
    tags: (r.tags as string[] | null) ?? [],
    startAt: (r.start_at as string | null) ?? null,
    endAt: (r.end_at as string | null) ?? null,
    dday: r.dday == null ? null : Number(r.dday),
    postedAt: (r.posted_at as string | null) ?? null,
    url: r.url as string,
    views: Number(r.views) || 0,
    relevant: Boolean(r.relevant),
    isNew: Boolean(r.is_new),
  }))

  return {
    items,
    total: totalRows[0]?.n ?? 0,
    categories: catRows.map(c => ({ name: c.name, count: c.count })),
    scopeCounts: { relevant: scopeRows[0]?.relevant ?? 0, all: scopeRows[0]?.all ?? 0 },
  }
}

export async function countGovPrograms(): Promise<number> {
  await ensureGovSchema()
  const [row] = (await sql`SELECT count(*)::int AS n FROM gov_programs WHERE source = ${SOURCE}`) as { n: number }[]
  return row?.n ?? 0
}
