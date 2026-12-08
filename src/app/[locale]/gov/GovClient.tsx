'use client'

import { useCallback, useEffect, useRef, useState } from 'react'
import { useLocale } from 'next-intl'
import { ArrowUpRight, Building2, CalendarDays, RotateCw, Search, X } from 'lucide-react'
import { Link } from '@/i18n/navigation'
import { Logo } from '@/components/Logo'
import { LanguageSwitcher } from '@/components/LanguageSwitcher'
import { MobileMenu } from '@/components/MobileMenu'
import type { GovProgram, GovScope, GovSort } from '@/lib/gov'
import { govNavLabel } from '@/lib/gov-nav'

type Locale = 'ko' | 'en' | 'ja' | 'zh'

// 머리줄 메뉴만 다른 페이지와 같은 말로 맞춘다. 본문은 국내 지원사업이라 한국어로 둔다.
const NAV: Record<Locale, { about: string; estimate: string; guides: string; contact: string; cta: string }> = {
  ko: { about: '회사소개', estimate: '자가견적', guides: '가이드', contact: '문의', cta: '프로젝트 의뢰' },
  en: { about: 'About', estimate: 'Estimate', guides: 'Guides', contact: 'Contact', cta: 'Start a Project' },
  ja: { about: '会社紹介', estimate: '見積もり', guides: 'ガイド', contact: 'お問い合わせ', cta: 'プロジェクト依頼' },
  zh: { about: '公司介绍', estimate: '在线报价', guides: '指南', contact: '联系', cta: '委托项目' },
}

type ApiResponse = {
  items: GovProgram[]
  total: number
  categories: { name: string; count: number }[]
  scopeCounts?: { relevant: number; all: number }
  syncedAt: string | null
}

const PAGE_SIZE = 50

function kstYear(): number {
  return Number(new Intl.DateTimeFormat('en-US', { timeZone: 'Asia/Seoul', year: 'numeric' }).format(new Date()))
}

/** 2026-12-04 → 12.04 (올해가 아니면 2027.01.03) */
function fmtDate(d: string | null, thisYear: number): string {
  if (!d) return ''
  const [y, m, day] = d.split('-')
  return Number(y) === thisYear ? `${m}.${day}` : `${y}.${m}.${day}`
}

function fmtSynced(iso: string | null): string | null {
  if (!iso) return null
  try {
    return new Date(iso).toLocaleString('ko-KR', {
      timeZone: 'Asia/Seoul',
      month: 'long',
      day: 'numeric',
      hour: 'numeric',
      minute: '2-digit',
    })
  } catch {
    return null
  }
}

function DdayBadge({ dday }: { dday: number | null }) {
  if (dday == null) {
    return <span className="shrink-0 rounded-md bg-white/[0.06] px-2 py-0.5 text-[11px] font-bold text-white/55">상시</span>
  }
  const urgent = dday <= 7
  return (
    <span
      className={`shrink-0 rounded-md px-2 py-0.5 text-[11px] font-bold tabular-nums ${
        urgent ? 'bg-[#FF4D4F]/15 text-[#FF6B6B]' : 'bg-white/[0.06] text-white/60'
      }`}
    >
      {dday === 0 ? '오늘 마감' : `D-${dday}`}
    </span>
  )
}

function ProgramCard({ p, thisYear }: { p: GovProgram; thisYear: number }) {
  const period =
    p.startAt || p.endAt ? `${fmtDate(p.startAt, thisYear) || '?'} ~ ${fmtDate(p.endAt, thisYear) || '상시'}` : '기간 정보 없음'
  return (
    <a
      href={p.url}
      target="_blank"
      rel="noopener noreferrer"
      className="group flex h-full flex-col rounded-[14px] border border-white/8 bg-white/[0.02] p-5 transition-all hover:border-[#2979FF]/35 hover:bg-[#2979FF]/[0.04]"
    >
      <div className="flex items-center gap-2">
        {p.category && (
          <span className="min-w-0 truncate rounded-md bg-white/[0.06] px-2 py-0.5 text-[11px] font-semibold text-white/65">
            {p.category}
          </span>
        )}
        {p.isNew && (
          <span className="shrink-0 rounded-md bg-[#2979FF]/15 px-2 py-0.5 text-[11px] font-bold text-[#6EA8FF]">NEW</span>
        )}
        <span className="flex-1" />
        <DdayBadge dday={p.dday} />
      </div>

      <h3 className="mt-3 line-clamp-2 text-[16px] font-bold leading-snug tracking-tight text-white/95 group-hover:text-white">
        {p.title}
      </h3>

      {p.org && (
        <p className="mt-2 flex items-center gap-1.5 text-[13px] text-white/45">
          <Building2 className="h-3.5 w-3.5 shrink-0" />
          <span className="truncate">{p.org}</span>
        </p>
      )}

      {p.tags.length > 0 && (
        <div className="mt-3 flex flex-wrap gap-1.5">
          {p.tags.slice(0, 4).map(t => (
            <span key={t} className="rounded-md border border-[#2979FF]/25 px-1.5 py-0.5 text-[10.5px] font-semibold text-[#6EA8FF]">
              #{t}
            </span>
          ))}
        </div>
      )}

      <div className="mt-auto flex items-center justify-between gap-3 pt-4 text-[12px] text-white/40">
        <span className="flex items-center gap-1.5 tabular-nums">
          <CalendarDays className="h-3.5 w-3.5 shrink-0" />
          {period}
        </span>
        <span className="flex shrink-0 items-center gap-0.5 font-semibold text-white/55 transition-colors group-hover:text-[#6EA8FF]">
          원문 보기
          <ArrowUpRight className="h-3.5 w-3.5" />
        </span>
      </div>
    </a>
  )
}

function SkeletonCard() {
  return (
    <div className="h-[178px] animate-pulse rounded-[14px] border border-white/5 bg-white/[0.02] p-5">
      <div className="flex justify-between">
        <div className="h-4 w-20 rounded bg-white/[0.06]" />
        <div className="h-4 w-10 rounded bg-white/[0.06]" />
      </div>
      <div className="mt-4 h-4 w-4/5 rounded bg-white/[0.06]" />
      <div className="mt-2 h-4 w-3/5 rounded bg-white/[0.06]" />
      <div className="mt-4 h-3 w-1/3 rounded bg-white/[0.05]" />
    </div>
  )
}

export function GovClient() {
  const locale = useLocale() as Locale
  const nav = { ...(NAV[locale] ?? NAV.ko), gov: govNavLabel(locale) }
  const [scrollY, setScrollY] = useState(0)
  const [thisYear] = useState(kstYear)

  const [scope, setScope] = useState<GovScope>('relevant')
  const [sort, setSort] = useState<GovSort>('deadline')
  const [category, setCategory] = useState<string | null>(null)
  const [query, setQuery] = useState('')
  const [debouncedQuery, setDebouncedQuery] = useState('')

  const [data, setData] = useState<ApiResponse | null>(null)
  const [loading, setLoading] = useState(true)
  const [loadingMore, setLoadingMore] = useState(false)
  const [error, setError] = useState(false)
  const [moreError, setMoreError] = useState(false)
  const [reloadKey, setReloadKey] = useState(0)
  const abortRef = useRef<AbortController | null>(null)

  useEffect(() => {
    const fn = () => setScrollY(window.scrollY)
    window.addEventListener('scroll', fn, { passive: true })
    return () => window.removeEventListener('scroll', fn)
  }, [])

  useEffect(() => {
    const t = setTimeout(() => setDebouncedQuery(query.trim()), 250)
    return () => clearTimeout(t)
  }, [query])

  const buildUrl = useCallback(
    (offset: number) => {
      const sp = new URLSearchParams({ scope, sort, limit: String(PAGE_SIZE), offset: String(offset) })
      if (category) sp.set('category', category)
      if (debouncedQuery) sp.set('q', debouncedQuery)
      return `/api/gov?${sp.toString()}`
    },
    [scope, sort, category, debouncedQuery],
  )

  useEffect(() => {
    abortRef.current?.abort()
    const ac = new AbortController()
    abortRef.current = ac
    setLoading(true)
    setError(false)
    fetch(buildUrl(0), { signal: ac.signal })
      .then(r => (r.ok ? (r.json() as Promise<ApiResponse>) : Promise.reject(new Error(String(r.status)))))
      .then(json => setData(json))
      .catch(err => {
        if ((err as Error).name === 'AbortError') return
        setData(null) // 다른 조건의 목록이 남아 보이지 않게
        setError(true)
      })
      .finally(() => {
        if (!ac.signal.aborted) setLoading(false)
      })
    return () => ac.abort()
  }, [buildUrl, reloadKey])

  const loadMore = async () => {
    if (!data || loadingMore) return
    setLoadingMore(true)
    setMoreError(false)
    try {
      const r = await fetch(buildUrl(data.items.length))
      if (!r.ok) throw new Error(String(r.status))
      const json = (await r.json()) as ApiResponse
      setData(prev => (prev ? { ...json, items: [...prev.items, ...json.items] } : json))
    } catch {
      setMoreError(true)
    } finally {
      setLoadingMore(false)
    }
  }

  const changeScope = (s: GovScope) => {
    if (s === scope) return
    setScope(s)
    setCategory(null)
  }

  const items = data?.items ?? []
  const categories = data?.categories ?? []
  const categoryTotal = categories.reduce((a, c) => a + c.count, 0)
  const synced = fmtSynced(data?.syncedAt ?? null)
  const hasFilter = Boolean(category || debouncedQuery)

  return (
    <div className="min-h-screen overflow-x-hidden bg-[#050505] text-white">
      <header
        className={`fixed left-0 right-0 top-0 z-50 transition-all duration-500 ${
          scrollY > 50 ? 'border-b border-white/5 bg-black/60 backdrop-blur-2xl' : 'bg-transparent'
        }`}
      >
        <div className="mx-auto flex h-[60px] max-w-[1200px] items-center justify-between px-6">
          <Link href="/" className="flex items-center gap-3">
            <Logo height={22} className="text-white" />
          </Link>
          <nav className="hidden items-center gap-1 rounded-2xl bg-white/[0.06] p-1 md:flex">
            <Link href="/about" className="rounded-[13px] px-4 py-1.5 text-[13px] font-semibold text-white/45 transition-colors hover:text-white">{nav.about}</Link>
            <Link href="/estimate" className="rounded-[13px] px-4 py-1.5 text-[13px] font-semibold text-white/45 transition-colors hover:text-white">{nav.estimate}</Link>
            <Link href="/guides" className="rounded-[13px] px-4 py-1.5 text-[13px] font-semibold text-white/45 transition-colors hover:text-white">{nav.guides}</Link>
            <Link href="/gov" className="rounded-[13px] bg-white/95 px-4 py-1.5 text-[13px] font-bold text-[#0b0b0b] transition-colors">{nav.gov}</Link>
            <Link href="/about#contact" className="rounded-[13px] px-4 py-1.5 text-[13px] font-semibold text-white/45 transition-colors hover:text-white">{nav.contact}</Link>
          </nav>
          <div className="flex items-center gap-2 sm:gap-3">
            <LanguageSwitcher />
            <Link href="/about#contact" className="hidden bg-white px-5 py-2 text-[13px] font-bold text-black transition-all hover:bg-white/90 active:scale-95 md:inline-block">{nav.cta}</Link>
            <MobileMenu
              theme="dark"
              items={[
                { label: nav.about, href: '/about' },
                { label: nav.estimate, href: '/estimate' },
                { label: nav.guides, href: '/guides' },
                { label: nav.gov, href: '/gov', active: true },
                { label: nav.contact, href: '/about#contact' },
              ]}
              cta={{ label: nav.cta, href: '/about#contact' }}
            />
          </div>
        </div>
      </header>

      <main className="mx-auto max-w-[1100px] px-6 pb-24 pt-[116px]">
        {/* 제목 */}
        <p className="text-[11px] font-bold tracking-wide text-[#2979FF]">정부지원사업</p>
        <h1 className="mt-3 text-[30px] font-bold leading-tight tracking-tight md:text-[38px]">정부지원</h1>
        <p className="mt-3 text-[15px] leading-relaxed text-white/55">앱·서비스 개발비로 쓸 수 있는 정부지원사업을 매일 모아 드려요</p>
        {synced && <p className="mt-2 text-[12px] text-white/30">마지막 업데이트 {synced}</p>}

        {/* 추천/전체 · 정렬 · 검색 */}
        <div className="mt-9 flex flex-col gap-3 md:flex-row md:items-center md:justify-between">
          <div className="flex items-center gap-2">
            <div className="flex items-center gap-1 rounded-2xl bg-white/[0.06] p-1" role="tablist" aria-label="보기 범위">
              {(['relevant', 'all'] as const).map(s => {
                const active = scope === s
                const n = data?.scopeCounts?.[s]
                return (
                  <button
                    key={s}
                    type="button"
                    role="tab"
                    aria-selected={active}
                    onClick={() => changeScope(s)}
                    className={`rounded-[13px] px-4 py-1.5 text-[13px] transition-colors ${
                      active ? 'bg-white/95 font-bold text-[#0b0b0b]' : 'font-semibold text-white/45 hover:text-white'
                    }`}
                  >
                    {s === 'relevant' ? '추천' : '전체'}
                    {n != null && <span className={`ml-1 tabular-nums ${active ? 'text-black/45' : 'text-white/30'}`}>{n}</span>}
                  </button>
                )
              })}
            </div>
            <div className="flex items-center gap-1 rounded-2xl bg-white/[0.06] p-1" aria-label="정렬">
              {(['deadline', 'new'] as const).map(s => (
                <button
                  key={s}
                  type="button"
                  aria-pressed={sort === s}
                  onClick={() => setSort(s)}
                  className={`rounded-[13px] px-3 py-1.5 text-[12.5px] transition-colors ${
                    sort === s ? 'bg-white/[0.14] font-bold text-white' : 'font-semibold text-white/40 hover:text-white'
                  }`}
                >
                  {s === 'deadline' ? '마감 임박순' : '최신 등록순'}
                </button>
              ))}
            </div>
          </div>

          <div className="relative w-full md:max-w-[320px]">
            <Search className="pointer-events-none absolute left-4 top-1/2 h-4 w-4 -translate-y-1/2 text-white/30" />
            <input
              value={query}
              onChange={e => setQuery(e.target.value)}
              placeholder="사업명·기관 검색"
              aria-label="사업명·기관 검색"
              className="h-11 w-full rounded-full bg-white/[0.06] pl-11 pr-10 text-[16px] text-white outline-none transition-colors placeholder:text-white/30 focus:bg-white/[0.09] md:text-[13.5px]"
            />
            {query && (
              <button
                type="button"
                onClick={() => setQuery('')}
                aria-label="검색어 지우기"
                className="absolute right-3.5 top-1/2 -translate-y-1/2 text-white/35 transition-colors hover:text-white/70"
              >
                <X className="h-3.5 w-3.5" />
              </button>
            )}
          </div>
        </div>

        {scope === 'relevant' && (
          <p className="mt-3 text-[12px] leading-relaxed text-white/35">
            추천은 사업화·R&amp;D·바우처·창업패키지처럼 앱·소프트웨어 개발에 쓸 수 있는 공고만 골라 보여 드려요. 입주·행사·채용 공고는 전체에서 볼 수 있어요.
          </p>
        )}

        {/* 분류 칩 */}
        {categories.length > 0 && (
          <div className="mt-5 flex flex-wrap gap-2">
            <button
              type="button"
              onClick={() => setCategory(null)}
              className={`rounded-full border px-3.5 py-1.5 text-[12.5px] transition-colors ${
                !category ? 'border-white/80 bg-white font-bold text-black' : 'border-white/10 font-semibold text-white/55 hover:border-white/25 hover:text-white'
              }`}
            >
              전체 <span className="tabular-nums opacity-60">{categoryTotal}</span>
            </button>
            {categories.map(c => {
              const active = category === c.name
              return (
                <button
                  key={c.name}
                  type="button"
                  onClick={() => setCategory(active ? null : c.name)}
                  className={`rounded-full border px-3.5 py-1.5 text-[12.5px] transition-colors ${
                    active ? 'border-white/80 bg-white font-bold text-black' : 'border-white/10 font-semibold text-white/55 hover:border-white/25 hover:text-white'
                  }`}
                >
                  {c.name} <span className="tabular-nums opacity-60">{c.count}</span>
                </button>
              )
            })}
          </div>
        )}

        {/* 목록 */}
        <section className="mt-6" aria-live="polite" aria-busy={loading}>
          {loading && !data ? (
            <div className="grid gap-3 md:grid-cols-2">
              {Array.from({ length: 6 }, (_, i) => <SkeletonCard key={i} />)}
            </div>
          ) : error && !data ? (
            <div className="rounded-[14px] border border-white/8 bg-white/[0.02] px-6 py-16 text-center">
              <p className="text-[15px] font-semibold text-white/80">목록을 불러오지 못했어요</p>
              <p className="mt-1.5 text-[13px] text-white/40">잠시 뒤 다시 시도해 주세요.</p>
              <button
                type="button"
                onClick={() => setReloadKey(k => k + 1)}
                className="mt-5 inline-flex items-center gap-1.5 rounded-full bg-white px-4 py-2 text-[13px] font-bold text-black transition-transform active:scale-95"
              >
                <RotateCw className="h-3.5 w-3.5" />
                다시 시도
              </button>
            </div>
          ) : items.length === 0 ? (
            <div className="rounded-[14px] border border-white/8 bg-white/[0.02] px-6 py-16 text-center">
              <p className="text-[15px] font-semibold text-white/80">
                {hasFilter ? '조건에 맞는 공고가 없어요' : '지금 모집 중인 공고가 없어요'}
              </p>
              <p className="mt-1.5 text-[13px] text-white/40">
                {hasFilter
                  ? '검색어나 분류를 바꿔 보세요.'
                  : scope === 'relevant'
                    ? '전체 공고에서 다른 사업을 찾아보세요.'
                    : '새 공고는 매일 아침 모아 드려요.'}
              </p>
              <div className="mt-5 flex justify-center gap-2">
                {hasFilter && (
                  <button
                    type="button"
                    onClick={() => {
                      setCategory(null)
                      setQuery('')
                    }}
                    className="rounded-full border border-white/15 px-4 py-2 text-[13px] font-semibold text-white/75 transition-colors hover:bg-white/[0.06]"
                  >
                    조건 지우기
                  </button>
                )}
                {scope === 'relevant' && (
                  <button
                    type="button"
                    onClick={() => changeScope('all')}
                    className="rounded-full bg-white px-4 py-2 text-[13px] font-bold text-black transition-transform active:scale-95"
                  >
                    전체 공고 보기
                  </button>
                )}
              </div>
            </div>
          ) : (
            <>
              <div className={`grid gap-3 transition-opacity md:grid-cols-2 ${loading ? 'opacity-50' : ''}`}>
                {items.map(p => (
                  <ProgramCard key={p.id} p={p} thisYear={thisYear} />
                ))}
              </div>
              {data && items.length < data.total && (
                <div className="mt-6 flex justify-center">
                  <button
                    type="button"
                    onClick={loadMore}
                    disabled={loadingMore}
                    className="rounded-full border border-white/15 px-6 py-2.5 text-[13px] font-semibold text-white/75 transition-colors hover:bg-white/[0.06] disabled:opacity-50"
                  >
                    {loadingMore ? '불러오는 중…' : moreError ? '불러오지 못했어요 · 다시 시도' : `더 보기 (${items.length}/${data.total})`}
                  </button>
                </div>
              )}
            </>
          )}
        </section>

        {/* 제이씨랩 안내 */}
        <section className="mt-16 rounded-[18px] border border-white/8 bg-gradient-to-br from-[#2979FF]/[0.10] to-transparent p-7 md:p-9">
          <h2 className="text-[20px] font-bold tracking-tight md:text-[24px]">지원사업으로 앱을 만들 계획이라면</h2>
          <p className="mt-2 text-[14px] leading-relaxed text-white/55">
            사업계획서에 넣을 개발 범위·견적·일정부터 같이 정리해 드려요.
          </p>
          <div className="mt-6 flex flex-wrap gap-2.5">
            <Link href="/estimate" className="rounded-[12px] bg-white px-5 py-2.5 text-[13.5px] font-bold text-black transition-transform active:scale-95">
              자가견적 받기
            </Link>
            <Link href="/about#contact" className="rounded-[12px] border border-white/15 px-5 py-2.5 text-[13.5px] font-semibold text-white/80 transition-colors hover:bg-white/[0.06]">
              개발 문의하기
            </Link>
          </div>
        </section>

        {/* 출처 */}
        <p className="mt-10 text-[12px] leading-relaxed text-white/30">
          출처:{' '}
          <a href="https://www.k-startup.go.kr" target="_blank" rel="noopener noreferrer" className="underline underline-offset-2 hover:text-white/55">
            K-Startup 창업지원포털
          </a>{' '}
          모집중 공고를 매일 오전 6시에 모아 정리합니다. 지원 자격·마감일 등 정확한 내용은 반드시 원문 공고에서 확인해 주세요.
        </p>
      </main>

      <footer className="border-t border-white/5 py-12">
        <div className="mx-auto max-w-[1100px] px-6">
          <div className="flex flex-col gap-6 md:flex-row md:items-center md:justify-between">
            <div>
              <div className="flex items-center gap-3">
                <Logo height={20} className="text-white" />
                <span className="text-[13px] text-white/30">제이씨랩</span>
              </div>
              <p className="mt-2 text-[11px] text-white/15">App Development Studio · jaicylab2009@gmail.com</p>
              <p className="text-[10px] text-white/10">Copyright &copy; JAICYLAB. All rights reserved.</p>
            </div>
            <div className="flex gap-4 text-[12px] text-white/25">
              <Link href="/" className="transition-colors hover:text-white/50">홈</Link>
              <Link href="/estimate" className="transition-colors hover:text-white/50">자가견적</Link>
              <Link href="/guides" className="transition-colors hover:text-white/50">가이드</Link>
              <Link href="/privacy" className="transition-colors hover:text-white/50">개인정보처리방침</Link>
            </div>
          </div>
        </div>
      </footer>
    </div>
  )
}
