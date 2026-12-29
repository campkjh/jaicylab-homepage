'use client'

import { useState, useMemo, useEffect, useRef, useLayoutEffect } from 'react'
import Script from 'next/script'
import { Link } from '@/i18n/navigation'
import {
  Check, ArrowRight, ChevronDown, ChevronLeft, ChevronRight, Send, AlertCircle, Search, X,
  Smartphone, Palette, ShieldCheck, CreditCard, Bell, MessageSquare, Image as ImgIcon, MapPin,
  Sparkles, CalendarCheck, BarChart3, Lock, Server, Package as PackageIcon, Wand2, ShoppingBag,
  Trophy, Briefcase, Home, Users2, UtensilsCrossed, BookOpen, Heart,
  User, Scale, Building2, Calendar, Building, Calculator, HardHat,
  Shirt, ShoppingCart, Leaf, Gem, Repeat, Factory, Gavel, TrendingUp,
  Receipt, Coffee, ChefHat, Utensils, Soup, Baby, Languages, Terminal, GraduationCap, Award,
  Dumbbell, Brain, Apple, Dog, Stethoscope, PartyPopper, Church,
  CheckSquare, NotebookPen, Users, Kanban, FileText, MessageCircle,
  SprayCan, Truck, Wrench, Plane,
} from 'lucide-react'
import { toast } from 'sonner'
import { Logo } from '@/components/Logo'
import { EstimateIcon } from '@/components/estimate/EstimateIcon'
import { UiIcon } from '@/components/estimate/UiIcon'
import { WebQuotePanel } from '@/components/estimate/WebQuotePanel'
import { MedinitySectionIcon } from '@/components/medinity/MedinitySectionIcon'
import { AnimatedWon } from '@/components/medinity/AnimatedWon'
import { PrintableSpec, type SpecGroup } from '@/components/estimate/PrintableSpec'
import { motion } from 'framer-motion'
import { FileDropzone } from '@/components/FileDropzone'
import { LanguageSwitcher } from '@/components/LanguageSwitcher'
import { MobileMenu } from '@/components/MobileMenu'
import { govNavLabel } from '@/lib/gov-nav'
import { useLocale } from 'next-intl'
import { PACKAGES, PACKAGE_CATEGORIES, PACKAGE_EXAMPLES, TIER_ORDER, TIER_META, type TierId, type Pkg } from '@/data/packages'
import { CATEGORIES, DESIGNS, TIMELINES, MM_RATE, ITEM_LOOKUP, calcEstimate, nativeModeOf } from '@/data/estimate-items'
import { ESTIMATE_CONTENT, type Locale } from './content'

// ───────────────────────────── DATA ─────────────────────────────

// 아이콘 테마 — 전 카테고리 공통 뉴트럴 그레이
const ICON_THEME = {
  bg: 'bg-[#F2F3F5]',
  bgActive: 'bg-[#EAF2FF]',
  icon: '',
  iconActive: '',
}

function fmt(manwon: number) {
  if (manwon >= 10000) return `${(manwon / 10000).toFixed(2)}억 ${(manwon % 10000).toLocaleString()}만`
  return `${Math.round(manwon).toLocaleString()}만`
}
function priceOf(ids: string[]) { return ids.reduce((s, id) => s + (ITEM_LOOKUP[id]?.price ?? 0), 0) }

// 알약 pill 색상은 전 티어 공통 다크 그레이
const TIER_HEX: Record<TierId, string> = {
  mvp: '#334155', basic: '#334155', premium: '#334155', deluxe: '#334155', enterprise: '#334155',
}

/** 비슷한 서비스 파비콘. 파비콘이 없는 사이트는 mono 지구본 아이콘으로 대체한다. */
function ServiceFavicon({ domain, name }: { domain: string; name: string }) {
  const [failed, setFailed] = useState(false)
  if (failed) {
    return (
      <span className="flex h-4 w-4 shrink-0 items-center justify-center rounded-sm bg-[#F2F3F5] text-[#A4ABBA]">
        <UiIcon name="globe" className="h-3 w-3" />
      </span>
    )
  }
  return (
    // eslint-disable-next-line @next/next/no-img-element
    <img
      src={`https://www.google.com/s2/favicons?domain=${domain}&sz=64`}
      alt={name}
      width={16}
      height={16}
      className="h-4 w-4 shrink-0 rounded-sm bg-[#F2F3F5] object-contain"
      onError={() => setFailed(true)}
      onLoad={e => {
        // 구글이 주는 기본(지구본) 파비콘 = 16px 원본 → 실제 파비콘이 없는 사이트
        const img = e.currentTarget
        if (img.naturalWidth > 0 && img.naturalWidth <= 16) setFailed(true)
      }}
    />
  )
}

// ───────────────────────────── PackageCard ─────────────────────────────

function PackageCard({
  p, idx, isActivePkg, activeTier, applyTier, onHoverEnter, onHoverLeave, c, expanded = false,
}: {
  p: Pkg; idx: number; isActivePkg: boolean; activeTier: TierId | null; expanded?: boolean;
  applyTier: (pkg: Pkg, tier: TierId) => void;
  onHoverEnter: (tier: TierId, rect: DOMRect) => void;
  onHoverLeave: (tier: TierId) => void;
  c: typeof ESTIMATE_CONTENT['ko'];
}) {
  // 카드 하단 키워드 태그 (sub를 '·'로 분리)
  const keywords = p.sub.split(/\s*[·•,]\s*/).filter(Boolean)

  // 평균 견적 금액 (Basic 티어 기준 공급가)
  const avgPrice = priceOf(p.tiers.basic)

  return (
    <div
      role="button"
      tabIndex={0}
      onClick={() => applyTier(p, 'basic')}
      onKeyDown={e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); applyTier(p, 'basic') } }}
      style={{ animationDelay: `${idx * 40}ms` }}
      className={`group relative flex animate-[fadeUp_0.5s_ease-out_both] flex-col cursor-pointer rounded-[18px] bg-white p-5 transition-all duration-300 hover:-translate-y-1 ${expanded ? 'w-full' : 'w-[300px] shrink-0 snap-start'}`}
    >
      <div className="flex items-start gap-3">
        <div
          className={`flex h-12 w-12 shrink-0 items-center justify-center rounded-[14px] transition-colors duration-300 ${isActivePkg ? ICON_THEME.bgActive : ICON_THEME.bg}`}
        >
          <EstimateIcon name={p.iconKey} className="h-7 w-7" />
        </div>
        <div className="flex-1 min-w-0">
          <p className="truncate text-[14px] font-bold text-[#2B313D]">{p.label}</p>
          {/* 키워드 태그 */}
          <div className="mt-1.5 flex flex-wrap gap-1">
            {keywords.map((k, i) => (
              <span key={i} className="rounded-md bg-[#F2F3F5] px-1.5 py-[2px] text-[10px] font-medium text-[#51535C]">
                {k}
              </span>
            ))}
          </div>
        </div>
      </div>

      {/* 평균 견적 금액 */}
      <div className="mt-3 flex items-baseline gap-1.5 text-[11px] text-[#51535C]">
        <span className="font-medium">{c.avgPriceLabel}</span>
        <span className="text-[15px] font-bold text-[#3180F7]">{avgPrice.toLocaleString()}{c.manwonSuffix}</span>
        <span className="text-[#A4ABBA]">{c.basicReference}</span>
      </div>

      {isActivePkg && activeTier && (
        <div className="mt-3 flex items-center gap-1.5 text-[11px]">
          <span className={`rounded-[5px] px-1.5 py-[2px] text-[10px] font-medium ${TIER_META[activeTier].soft}`}>{TIER_META[activeTier].label}</span>
          <span className="text-[#C8CEDA]">·</span>
          <span className="text-[#51535C]">{c.pricingItemsCount(p.tiers[activeTier].length, priceOf(p.tiers[activeTier]).toLocaleString())}</span>
        </div>
      )}

      {PACKAGE_EXAMPLES[p.id] && (
        <div className="mt-3 border-t border-[#F2F3F5] pt-3">
          <p className="text-[9px] font-bold uppercase tracking-wider text-[#A4ABBA]">{c.similarService}</p>
          <div className="mt-1.5 flex flex-wrap items-center gap-x-3 gap-y-1.5">
            {PACKAGE_EXAMPLES[p.id].map(ex => (
              <div key={ex.domain} className="flex items-center gap-1.5 transition-transform duration-200 group-hover:-translate-y-px">
                <ServiceFavicon domain={ex.domain} name={ex.name} />
                <span className="text-[11px] font-medium text-[#51535C]">{ex.name}</span>
              </div>
            ))}
          </div>
        </div>
      )}
    </div>
  )
}

// ───────────────────────────── PAGE ─────────────────────────────

export default function EstimatePage() {
  const localeRaw = useLocale() as Locale
  const c = ESTIMATE_CONTENT[localeRaw] ?? ESTIMATE_CONTENT.ko
  const [selected, setSelected] = useState<Set<string>>(new Set(PACKAGES.find(p => p.id === 'shop')!.tiers.basic))
  const [open, setOpen] = useState<Set<string>>(new Set(['platform']))
  const [design, setDesign] = useState('custom')
  const [timeline, setTimeline] = useState('normal')
  const [contact, setContact] = useState({ company: '', name: '', phone: '', email: '', memo: '' })
  const [files, setFiles] = useState<File[]>([])
  const [quickOpen, setQuickOpen] = useState(false)
  const [quick, setQuick] = useState({ name: '', phone: '', email: '', memo: '' })
  const [quickSending, setQuickSending] = useState(false)
  const [quickAgree, setQuickAgree] = useState(false)
  const [aiDrafting, setAiDrafting] = useState(false)

  // UnicornStudio 재초기화 (모달 열릴 때마다 재시도)
  useEffect(() => {
    if (!quickOpen) return
    let cancelled = false
    let attempts = 0
    function tryInit() {
      if (cancelled) return
      const us = (window as unknown as { UnicornStudio?: { init?: () => void } }).UnicornStudio
      if (us?.init) {
        us.init()
        return
      }
      attempts += 1
      if (attempts < 40) setTimeout(tryInit, 100)
    }
    setTimeout(tryInit, 80)
    return () => { cancelled = true }
  }, [quickOpen])
  const [sending, setSending] = useState(false)
  const [scrollY, setScrollY] = useState(0)
  const [activePkg, setActivePkg] = useState<string | null>('shop')
  const [activeTier, setActiveTier] = useState<TierId | null>('basic')
  const [pkgCategory, setPkgCategory] = useState<string>('all')
  // 프리셋 전체 펼치기 — 캐러셀(가로 스크롤) ↔ 그리드(한눈에 보기) 전환
  const [presetsExpanded, setPresetsExpanded] = useState(false)
  // 프리셋 검색어 (분류탭 옆 검색창)
  const [presetQuery, setPresetQuery] = useState('')
  // 견적 종류 탭 — 앱 / 홈페이지(메디니티 카탈로그)
  const [quoteKind, setQuoteKind] = useState<'app' | 'web'>('app')
  // 탭 전환 시 이전 탭의 스크롤 상태(프리셋 바 부착)가 남지 않도록 초기화
  function switchQuoteKind(kind: 'app' | 'web') {
    if (kind === quoteKind) return
    setPresetStuck(false)
    setQuoteKind(kind)
    window.scrollTo({ top: 0, behavior: 'auto' })
  }
  const [hoverPkgTier, setHoverPkgTier] = useState<{ pkg: string; tier: TierId } | null>(null)
  const [tooltipPos, setTooltipPos] = useState<{ top: number; left: number } | null>(null)
  const [query, setQuery] = useState('')
  const [mounted, setMounted] = useState(false)

  const carouselRef = useRef<HTMLDivElement>(null)
  const tabsRef = useRef<HTMLDivElement>(null)
  const presetSectionRef = useRef<HTMLElement>(null)
  const [presetStuck, setPresetStuck] = useState(false)

  useEffect(() => {
    const el = presetSectionRef.current
    if (!el) return
    function check() {
      if (!el) return
      const rect = el.getBoundingClientRect()
      // 섹션 하단이 헤더(60px) 위로 올라가면 stuck
      setPresetStuck(rect.bottom < 60)
    }
    check()
    window.addEventListener('scroll', check, { passive: true })
    window.addEventListener('resize', check)
    return () => {
      window.removeEventListener('scroll', check)
      window.removeEventListener('resize', check)
    }
  }, [quoteKind])
  const [pill, setPill] = useState<{ left: number; top: number; width: number; height: number } | null>(null)

  useLayoutEffect(() => {
    function update() {
      const container = tabsRef.current
      if (!container) return
      const active = container.querySelector<HTMLElement>(`[data-tab-id="${pkgCategory}"]`)
      if (!active) return
      const cr = container.getBoundingClientRect()
      const r = active.getBoundingClientRect()
      setPill({ left: r.left - cr.left, top: r.top - cr.top, width: r.width, height: r.height })
    }
    update()
    window.addEventListener('resize', update)
    return () => window.removeEventListener('resize', update)
  }, [pkgCategory])

  useEffect(() => {
    const h = () => setScrollY(window.scrollY)
    window.addEventListener('scroll', h, { passive: true })
    setMounted(true)
    return () => window.removeEventListener('scroll', h)
  }, [])

  function toggle(id: string) {
    setSelected(prev => { const n = new Set(prev); n.has(id) ? n.delete(id) : n.add(id); return n })
    setActivePkg(null); setActiveTier(null)
  }
  function toggleCat(catId: string) {
    setOpen(prev => { const n = new Set(prev); n.has(catId) ? n.delete(catId) : n.add(catId); return n })
  }
  function selectAllInCat(catId: string) {
    const cat = CATEGORIES.find(c => c.id === catId)!
    setSelected(prev => { const n = new Set(prev); cat.items.forEach(i => n.add(i.id)); return n })
    setActivePkg(null); setActiveTier(null)
  }
  function clearCat(catId: string) {
    const cat = CATEGORIES.find(c => c.id === catId)!
    setSelected(prev => { const n = new Set(prev); cat.items.forEach(i => n.delete(i.id)); return n })
    setActivePkg(null); setActiveTier(null)
  }
  function applyTier(pkg: Pkg, tier: TierId) {
    const ids = pkg.tiers[tier]
    setSelected(new Set(ids))
    setActivePkg(pkg.id); setActiveTier(tier)
    const cats = new Set<string>()
    ids.forEach(id => { const e = ITEM_LOOKUP[id]; if (e) cats.add(e.catId) })
    setOpen(cats)
    document.getElementById('categories-section')?.scrollIntoView({ behavior: 'smooth', block: 'start' })
  }
  function clearAll() { setSelected(new Set()); setActivePkg(null); setActiveTier(null) }

  function scrollCarousel(dir: 'left' | 'right') {
    const el = carouselRef.current
    if (!el) return
    const w = el.clientWidth * 0.85
    el.scrollBy({ left: dir === 'right' ? w : -w, behavior: 'smooth' })
  }

  const filteredPackages = useMemo(() => {
    const base = pkgCategory === 'all' ? PACKAGES : PACKAGES.filter(p => p.category === pkgCategory)
    const q = presetQuery.trim().toLowerCase()
    if (!q) return base
    return base.filter(p => `${p.label} ${p.sub}`.toLowerCase().includes(q))
  }, [pkgCategory, presetQuery])

  // 검색 필터
  const q = query.trim().toLowerCase()
  const searchMatches = useMemo(() => {
    if (!q) return null
    const matches: Record<string, Set<string>> = {}
    CATEGORIES.forEach(cat => {
      const hits = cat.items.filter(it => it.label.toLowerCase().includes(q) || cat.title.toLowerCase().includes(q) || cat.tag.toLowerCase().includes(q))
      if (hits.length) matches[cat.id] = new Set(hits.map(h => h.id))
    })
    return matches
  }, [q])

  const nativeMode = useMemo(() => nativeModeOf(selected), [selected])

  // 선택 항목 목록 (견적 요약 카드용) — 카테고리 표시 순서 유지
  const selectedLines = useMemo(() => {
    const out: { id: string; label: string; price: number; catTitle: string }[] = []
    for (const cat of CATEGORIES) {
      for (const it of cat.items) {
        if (selected.has(it.id)) {
          out.push({ id: it.id, label: it.label, price: it.price, catTitle: c.categoryTitles[cat.id]?.title ?? cat.title })
        }
      }
    }
    return out
  }, [selected, c])

  // 견적서 PDF — 카테고리별 기능명세 그룹
  const specGroups: SpecGroup[] = useMemo(() => {
    const out: SpecGroup[] = []
    for (const cat of CATEGORIES) {
      const items = cat.items.filter(it => selected.has(it.id))
      if (items.length === 0) continue
      out.push({
        title: c.categoryTitles[cat.id]?.title ?? cat.title,
        items: items.map(it => ({ label: it.label, price: it.price })),
      })
    }
    return out
  }, [selected, c])

  const [printDate, setPrintDate] = useState('')
  function printSpec() {
    const d = new Date()
    setPrintDate(`${d.getFullYear()}. ${d.getMonth() + 1}. ${d.getDate()}`)
    setTimeout(() => window.print(), 80)
  }

  const calc = useMemo(() => calcEstimate(selected, design, timeline), [selected, design, timeline])

  function buildSummary() {
    return {
      subtotal: calc.subtotal,
      vat: calc.vat,
      total: calc.subtotal + calc.vat,
      totalMM: calc.totalMM,
      calMonths: calc.calMonths,
      selectedCount: selected.size,
      activePkg: activePkg ? (PACKAGES.find(p => p.id === activePkg)?.label ?? activePkg) : null,
      activeTier: activeTier ? (TIER_META[activeTier]?.label ?? activeTier) : null,
      nativeMode: nativeMode.label,
      design: DESIGNS.find(d => d.id === design)?.label,
      timeline: TIMELINES.find(t => t.id === timeline)?.label,
    }
  }

  async function sendInquiry(payload: { name: string; phone: string; email: string; memo?: string }) {
    const selectedLabels = Array.from(selected).map(id => ITEM_LOOKUP[id]?.label).filter(Boolean) as string[]
    const res = await fetch('/api/inquiry', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ...payload, summary: buildSummary(), items: selectedLabels }),
    })
    if (!res.ok) {
      const data = await res.json().catch(() => ({}))
      throw new Error(data.error || c.errSendFail)
    }
    return res.json()
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!contact.name || !contact.phone) { toast.error(c.toastNeedName); return }
    if (selected.size === 0) { toast.error(c.toastNeedItem); return }
    setSending(true)
    try {
      await sendInquiry({ name: contact.name, phone: contact.phone, email: contact.email })
      const fileNote = files.length ? c.toastFileNote(files.length) : ''
      toast.success(c.toastInquiryReceived(fileNote))
      setContact({ company: '', name: '', phone: '', email: '', memo: '' }); setFiles([])
    } catch (err) {
      toast.error(err instanceof Error ? err.message : c.toastSendFailed)
    } finally {
      setSending(false)
    }
  }

  async function handleQuickSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!quickAgree) { toast.error(c.toastNeedConsent); return }
    if (!quick.phone || !quick.email) { toast.error(c.toastNeedContact); return }
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(quick.email)) { toast.error(c.toastBadEmail); return }
    if (selected.size === 0) { toast.error(c.toastNeedItem); return }
    setQuickSending(true)
    try {
      await sendInquiry({ name: quick.email.split('@')[0], phone: quick.phone, email: quick.email, memo: quick.memo })
      toast.success(c.toastQuickOk)
      setQuick({ name: '', phone: '', email: '', memo: '' })
      setQuickAgree(false)
      setQuickOpen(false)
    } catch (err) {
      toast.error(err instanceof Error ? err.message : c.toastSendFailed)
    } finally {
      setQuickSending(false)
    }
  }

  async function handleAiDraft() {
    if (selected.size === 0) { toast.error(c.toastNeedItemFirst); return }
    setAiDrafting(true)
    try {
      const selectedLabels = Array.from(selected).map(id => ITEM_LOOKUP[id]?.label).filter(Boolean) as string[]
      const pkg = activePkg ? PACKAGES.find(p => p.id === activePkg) : null
      const res = await fetch('/api/ai-draft', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          items: selectedLabels,
          packageName: pkg?.label,
          tier: activeTier ? TIER_META[activeTier]?.label : undefined,
          subtotal: calc.subtotal,
          totalMM: calc.totalMM,
          calMonths: calc.calMonths,
          nativeMode: nativeMode.label,
          design: DESIGNS.find(d => d.id === design)?.label,
          timeline: TIMELINES.find(t => t.id === timeline)?.label,
        }),
      })
      if (!res.ok) throw new Error(c.errSendFail)
      const data = await res.json() as { text: string; ai?: boolean }
      setQuick(q => ({ ...q, memo: data.text }))
      toast.success(data.ai ? c.toastAiOk : c.toastAiTemplateOk)
    } catch {
      toast.error(c.toastAiFail)
    } finally {
      setAiDrafting(false)
    }
  }

  const totalItems = CATEGORIES.reduce((a, c) => a + c.items.length, 0)

  return (
    <div className="min-h-screen bg-gradient-to-b from-[#fafafa] to-[#f0f4f9] text-[#2B313D] print:bg-white">
      <style dangerouslySetInnerHTML={{ __html: '@media print{body>*{visibility:hidden}.print-doc,.print-doc *{visibility:visible}}' }} />
      <Script
        src="https://cdn.jsdelivr.net/gh/hiunicornstudio/unicornstudio.js@v2.1.6/dist/unicornStudio.umd.js"
        strategy="afterInteractive"
        onLoad={() => {
          const us = (window as unknown as { UnicornStudio?: { init?: () => void; isInitialized?: boolean } }).UnicornStudio
          if (us?.init) us.init()
        }}
      />

      {/* Header */}
      <header className={`fixed top-0 left-0 right-0 z-50 transition-all duration-500 ${scrollY > 50 || presetStuck ? 'bg-white/80 backdrop-blur-2xl shadow-[0_2px_12px_-6px_rgba(15,23,42,0.08)]' : 'bg-transparent'}`}>
        <div className="mx-auto flex h-[60px] max-w-[1320px] items-center justify-between px-6">
          <Link href="/" className="flex items-center gap-3">
            <Logo height={22} className="text-[#2B313D]" />
          </Link>
          <nav className="hidden items-center gap-1 rounded-2xl bg-[#F2F3F5] p-1 md:flex">
            <Link href="/about" className="rounded-[13px] px-4 py-1.5 text-[13px] font-semibold text-[#A4ABBA] transition-colors hover:text-[#51535C]">{c.navAbout}</Link>
            <Link href="/estimate" className="rounded-[13px] bg-white px-4 py-1.5 text-[13px] font-bold text-[#2B313D] shadow-sm transition-colors">{c.navEstimate}</Link>
            <Link href="/guides" className="rounded-[13px] px-4 py-1.5 text-[13px] font-semibold text-[#A4ABBA] transition-colors hover:text-[#51535C]">{c.navGuides}</Link>
            <Link href="/gov" className="rounded-[13px] px-4 py-1.5 text-[13px] font-semibold text-[#A4ABBA] transition-colors hover:text-[#51535C]">{govNavLabel(localeRaw)}</Link>
            <Link href="/about#문의" className="rounded-[13px] px-4 py-1.5 text-[13px] font-semibold text-[#A4ABBA] transition-colors hover:text-[#51535C]">{c.navContact}</Link>
          </nav>
          <div className="flex items-center gap-2 sm:gap-3">
            <LanguageSwitcher />
            <Link href="/about#문의" className="hidden rounded-xl bg-[#2B313D] px-5 py-2 text-[13px] font-bold text-white transition-all hover:bg-[#3A414F] active:scale-95 md:inline-block">{c.ctaProject}</Link>
            <MobileMenu
              items={[
                { label: c.navAbout, href: '/about' },
                { label: c.navEstimate, href: '/estimate', active: true },
                { label: c.navGuides, href: '/guides' },
                { label: govNavLabel(localeRaw), href: '/gov' },
                { label: c.navContact, href: '/about#문의' },
              ]}
              cta={{ label: c.ctaProject, href: '/about#문의' }}
            />
          </div>
        </div>

        {/* 프리셋 바 — 헤더와 같은 표면 위에서 높이가 접히듯 펼쳐진다 (경계 없음) */}
        <div
          aria-hidden={!presetStuck || quoteKind !== 'app'}
          className={`grid transition-all duration-[420ms] ease-out ${
            presetStuck && quoteKind === 'app' ? 'pointer-events-auto grid-rows-[1fr] opacity-100' : 'pointer-events-none grid-rows-[0fr] opacity-0'
          }`}
          style={{ transitionTimingFunction: 'cubic-bezier(0.22, 1, 0.36, 1)' }}
        >
          <div className="overflow-hidden">
            <div className="mx-auto max-w-[1320px] px-4">
              <div className="scrollbar-hide flex items-center gap-2 overflow-x-auto pb-2.5">
            <span className="shrink-0 px-2 text-[10px] font-semibold tracking-wide text-[#A4ABBA]">{c.presets}</span>
            {filteredPackages.map(p => {
              const isActive = activePkg === p.id
              const tier = isActive && activeTier ? activeTier : 'basic'
              const price = priceOf(p.tiers[tier])
              return (
                <button
                  key={p.id}
                  type="button"
                  onClick={() => applyTier(p, isActive && activeTier ? activeTier : 'basic')}
                  className={`group flex shrink-0 items-center gap-2 rounded-full px-2.5 py-1.5 transition-all duration-200 hover:-translate-y-px ${
                    isActive
                      ? 'bg-[#EAF2FF] text-[#3180F7]'
                      : 'bg-[#F2F3F5] text-[#51535C] hover:bg-[#E3E6EB]'
                  }`}
                >
                  <div className={`flex h-6 w-6 items-center justify-center rounded-md ${isActive ? 'bg-white' : 'bg-[#F2F3F5]'}`}>
                    <EstimateIcon name={p.iconKey} className="h-4 w-4" />
                  </div>
                  <span className="whitespace-nowrap text-[12px] font-semibold">{p.label}</span>
                  <span className={`whitespace-nowrap text-[11px] font-bold ${isActive ? 'text-[#3180F7]' : 'text-[#3180F7]'}`}>
                    {price.toLocaleString()}{c.manwonSuffix}
                  </span>
                </button>
              )
            })}
          </div>
            </div>
          </div>
        </div>
      </header>


      {/* 견적 종류 탭 — 메디니티 홈 탭 디자인/애니메이션 (슬라이딩 pill) */}
      <div className="mx-auto max-w-[1320px] px-6 pt-[76px] app:pt-[calc(16px+var(--jl-sat,0px))]">
        <div className="flex w-full max-w-[360px] gap-1 rounded-2xl bg-[#F2F3F5] p-1">
          {([['app', c.tabApp], ['web', c.tabWeb]] as const).map(([id, label]) => {
            const on = quoteKind === id
            return (
              <button
                key={id}
                type="button"
                onClick={() => switchQuoteKind(id)}
                className={`relative flex-1 rounded-[13px] px-3 py-2 text-[13px] font-semibold transition-colors ${on ? 'text-[#2B313D]' : 'text-[#A4ABBA] hover:text-[#51535C]'}`}
              >
                {on && (
                  <motion.span
                    layoutId="quoteKindPill"
                    className="absolute inset-0 rounded-[13px] bg-white shadow-sm"
                    transition={{ type: 'spring', stiffness: 420, damping: 34 }}
                  />
                )}
                <span className="relative">{label}</span>
              </button>
            )
          })}
        </div>
      </div>

      {quoteKind === 'web' ? (
        <section className="pb-12 pt-6">
          <WebQuotePanel onSubmit={() => setQuickOpen(true)} />
        </section>
      ) : (
      <>
      {/* PACKAGES CAROUSEL */}
      <section ref={presetSectionRef} className={`relative pb-1 transition-all duration-700 ${mounted ? 'translate-y-0 opacity-100' : 'translate-y-3 opacity-0'}`}>
        <div className="mx-auto max-w-[1320px] px-6">
          <div className="flex flex-col gap-2.5 sm:flex-row sm:items-end sm:justify-between sm:gap-4">
            <h2 className="text-[18px] font-bold tracking-tight text-[#2B313D] sm:text-[20px]">{c.packageCountTitle(PACKAGES.length)}</h2>
            <div className="flex shrink-0 items-center gap-3">
              {activePkg && <button onClick={clearAll} className="text-[12px] text-[#A4ABBA] hover:text-[#51535C]">{c.resetSelection}</button>}
              {!presetsExpanded && (
                <div className="hidden items-center gap-1 md:flex">
                  <button type="button" onClick={() => scrollCarousel('left')} aria-label={c.ariaPrev}
                    className="group grid h-9 w-9 place-items-center rounded-full bg-[#F2F3F5] transition-colors hover:bg-[#E3E6EB] active:scale-95">
                    <UiIcon name="chevron-left" className="h-4 w-4 text-[#51535C] transition-transform duration-200 group-hover:-translate-x-0.5" />
                  </button>
                  <button type="button" onClick={() => scrollCarousel('right')} aria-label={c.ariaNext}
                    className="group grid h-9 w-9 place-items-center rounded-full bg-[#F2F3F5] transition-colors hover:bg-[#E3E6EB] active:scale-95">
                    <UiIcon name="chevron-right" className="h-4 w-4 text-[#51535C] transition-transform duration-200 group-hover:translate-x-0.5" />
                  </button>
                </div>
              )}
              <button
                type="button"
                onClick={() => setPresetsExpanded(v => !v)}
                className="flex items-center gap-1.5 rounded-full bg-[#F2F3F5] px-3.5 py-2 text-[12px] font-semibold text-[#51535C] transition-all hover:bg-[#E3E6EB] active:scale-95"
              >
                {presetsExpanded ? c.presetsCollapse : c.presetsExpand(filteredPackages.length)}
                <UiIcon name="chevron-down" className={`h-3.5 w-3.5 transition-transform duration-300 ${presetsExpanded ? 'rotate-180' : ''}`} />
              </button>
            </div>
          </div>

          {/* 카테고리 분류탭 — 아이콘 위 / 라벨 아래 (stady 모의고사 분류탭 스타일) */}
          {/* 모바일: 검색창을 아래 한 줄로 내려 카테고리 스크롤과 겹치지 않게. sm+: 좌우 배치 */}
          <div className="mt-3.5 flex flex-col gap-2.5 sm:flex-row sm:items-center sm:gap-3">
          <div ref={tabsRef} className="scrollbar-hide flex w-full min-w-0 gap-0.5 overflow-x-auto sm:flex-1" style={{ scrollbarWidth: 'none' }}>
            {PACKAGE_CATEGORIES.map(cat => {
              const active = pkgCategory === cat.id
              return (
                <button
                  key={cat.id} type="button" data-tab-id={cat.id}
                  onClick={() => setPkgCategory(cat.id)}
                  className="group flex w-[76px] shrink-0 flex-col items-center gap-1 px-0.5 pb-1.5 pt-1"
                >
                  <span
                    className={`grid h-11 w-11 place-items-center rounded-[14px] transition-all duration-150 group-active:scale-[0.94] ${
                      active ? 'bg-[#F2F3F5]' : 'group-hover:bg-[#F2F3F5]/70'
                    }`}
                  >
                    <UiIcon name={`pkg-${cat.id}`} className={`h-6 w-6 transition-colors duration-150 ${active ? 'text-[#2B313D]' : 'text-[#A4ABBA]'}`} />
                  </span>
                  <span className={`whitespace-nowrap text-[11px] font-bold leading-tight tracking-tight transition-colors duration-150 ${active ? 'text-[#2B313D]' : 'text-[#A4ABBA]'}`}>
                    {cat.label}
                  </span>
                </button>
              )
            })}
            </div>

            {/* 프리셋 검색 — 탭과 같은 딤드 회색 배경 */}
            <div className="relative w-full shrink-0 sm:w-[190px]">
              <span className="pointer-events-none absolute left-3.5 top-1/2 -translate-y-1/2 text-[#A4ABBA]"><UiIcon name="search" className="h-4 w-4" /></span>
              <input
                value={presetQuery}
                onChange={e => setPresetQuery(e.target.value)}
                placeholder={c.presetSearchPlaceholder}
                className="h-10 w-full rounded-full bg-[#F2F3F5] pl-10 pr-9 text-[13px] text-[#2B313D] outline-none transition-colors placeholder:text-[#A4ABBA] focus:bg-[#E9EBEF]"
              />
              {presetQuery && (
                <button type="button" onClick={() => setPresetQuery('')} aria-label="검색어 지우기"
                  className="absolute right-3 top-1/2 -translate-y-1/2 text-[#A4ABBA] transition-colors hover:text-[#51535C]">
                  <UiIcon name="x" className="h-3.5 w-3.5" />
                </button>
              )}
            </div>
          </div>

          {/* Carousel / 펼침 그리드 */}
          <div className="relative mt-2">
            <div ref={carouselRef} key={`${pkgCategory}-${presetsExpanded}`}
              className={presetsExpanded
                ? 'grid grid-cols-[repeat(auto-fill,minmax(280px,1fr))] gap-3 px-1 py-3'
                : 'scrollbar-hide flex snap-x snap-mandatory gap-3 overflow-x-auto overflow-y-visible scroll-smooth px-1 py-3'}
              style={presetsExpanded ? { scrollbarWidth: 'none' } : {
                scrollbarWidth: 'none',
                maskImage: 'linear-gradient(to right, transparent 0, #000 28px, #000 calc(100% - 56px), transparent 100%)',
                WebkitMaskImage: 'linear-gradient(to right, transparent 0, #000 28px, #000 calc(100% - 56px), transparent 100%)',
              }}>
              {filteredPackages.map((p, idx) => (
                <PackageCard key={p.id} p={p} idx={idx} c={c} expanded={presetsExpanded}
                  isActivePkg={activePkg === p.id}
                  activeTier={activeTier}
                  applyTier={applyTier}
                  onHoverEnter={(tier, rect) => { setHoverPkgTier({ pkg: p.id, tier }); setTooltipPos({ top: rect.bottom + 10, left: rect.left + rect.width / 2 }) }}
                  onHoverLeave={(tier) => { setHoverPkgTier(prev => prev?.pkg === p.id && prev.tier === tier ? null : prev); setTooltipPos(null) }}
                />
              ))}
            </div>
          </div>
        </div>
      </section>


      {/* Floating Tooltip (fixed — carousel overflow 바깥) */}
      {hoverPkgTier && tooltipPos && (() => {
        const pkg = PACKAGES.find(p => p.id === hoverPkgTier.pkg)!
        const tierIds = pkg.tiers[hoverPkgTier.tier]
        const meta = TIER_META[hoverPkgTier.tier]
        // 뷰포트 우측 초과 방지
        const width = 320
        const vw = typeof window !== 'undefined' ? window.innerWidth : 1200
        const leftClamped = Math.min(Math.max(tooltipPos.left, width / 2 + 16), vw - width / 2 - 16)
        return (
          <div
            className="pointer-events-none fixed z-[100] w-[320px] -translate-x-1/2 animate-[tooltipIn_0.15s_ease-out] rounded-xl bg-white p-4 text-left shadow-[0_20px_60px_-10px_rgba(15,23,42,0.24)]"
            style={{ top: tooltipPos.top, left: leftClamped }}
          >
            <div className="flex items-center justify-between">
              <div className="flex items-center gap-2">
                <span className={`rounded-[5px] px-1.5 py-[2px] text-[10px] font-medium ${meta.soft}`}>{meta.label}</span>
                <span className="text-[11px] text-[#51535C]">{meta.desc}</span>
              </div>
              <span className="text-[11px] font-bold text-[#3180F7]">{priceOf(tierIds).toLocaleString()}{c.manwonSuffix}</span>
            </div>
            <p className="mt-2 text-[12px] font-bold text-[#2B313D]">{pkg.label}</p>
            <div className="mt-3">
              <p className="mb-1.5 text-[10px] font-bold text-[#A4ABBA]">{c.includedItems(tierIds.length)}</p>
              <ul className="space-y-1">
                {tierIds.slice(0, 10).map(id => {
                  const item = ITEM_LOOKUP[id]
                  return item ? (
                    <li key={id} className="flex items-center gap-1.5 text-[11px] text-[#51535C]">
                      <UiIcon name="check" className="h-3 w-3 shrink-0 text-emerald-500" />
                      <span className="truncate">{item.label}</span>
                    </li>
                  ) : null
                })}
                {tierIds.length > 10 && (
                  <li className="pl-5 text-[10px] text-[#A4ABBA]">{c.moreItems(tierIds.length - 10)}</li>
                )}
              </ul>
            </div>
          </div>
        )
      })()}

      {/* Body */}
      <section className="pb-12 pt-2" id="categories-section">
        <div className="mx-auto grid max-w-[1320px] gap-8 px-6 lg:grid-cols-[1fr_400px]">

          {/* LEFT */}
          <div className="space-y-4">

            {/* 카테고리 */}
            {CATEGORIES.map((cat, catIdx) => {
              if (searchMatches && !searchMatches[cat.id]) return null
              const isOpen = searchMatches ? true : open.has(cat.id)
              const selCount = cat.items.filter(i => selected.has(i.id)).length
              const catTotal = cat.items.filter(i => selected.has(i.id)).reduce((a, b) => a + b.price, 0)
              const visibleItems = searchMatches ? cat.items.filter(i => searchMatches[cat.id].has(i.id)) : cat.items
              return (
                <div key={cat.id} style={{ animationDelay: `${catIdx * 30}ms` }} className="animate-[fadeUp_0.5s_ease-out_both] rounded-[18px] bg-white transition-all duration-300">
                  <div className="flex items-center justify-between px-5 py-4">
                    <button type="button" onClick={() => toggleCat(cat.id)} className="flex flex-1 items-center gap-3 text-left">
                      <div className="flex h-10 w-10 items-center justify-center rounded-[12px] bg-[#F2F3F5] transition-transform duration-300 hover:scale-110">
                        <EstimateIcon name={`cat-${cat.id}`} className="h-6 w-6" />
                      </div>
                      <div>
                        <p className="text-[11px] font-medium text-[#A4ABBA]">{c.categoryTitles[cat.id]?.tag ?? cat.tag}</p>
                        <p className="text-[15px] font-bold text-[#2B313D]">{c.categoryTitles[cat.id]?.title ?? cat.title}</p>
                      </div>
                    </button>
                    <div className="flex items-center gap-3">
                      <span className="text-[11px] text-[#A4ABBA]">{selCount}/{cat.items.length}</span>
                      {catTotal > 0 && <span className="text-[12px] font-bold text-[#3180F7]">+{catTotal.toLocaleString()}{c.manwonSuffix}</span>}
                      {!searchMatches && (
                        <button type="button" onClick={() => toggleCat(cat.id)} className="text-[#A4ABBA] hover:text-[#51535C]">
                          <UiIcon name="chevron-down" className={`h-4 w-4 transition-transform duration-300 ${isOpen ? 'rotate-180' : ''}`} />
                        </button>
                      )}
                    </div>
                  </div>

                  {isOpen && (
                    <div className="animate-[fadeUp_0.3s_ease-out] border-t border-[#F2F3F5]">
                      {!searchMatches && (
                        <div className="flex items-center justify-end gap-3 px-5 py-2 text-[10px] text-[#A4ABBA]">
                          <button type="button" onClick={() => selectAllInCat(cat.id)} className="transition-colors hover:text-[#51535C]">{c.selectAll}</button>
                          <span className="text-[#C8CEDA]">|</span>
                          <button type="button" onClick={() => clearCat(cat.id)} className="transition-colors hover:text-[#51535C]">{c.clearAll}</button>
                        </div>
                      )}
                      <ul>
                        {visibleItems.map(item => {
                          const active = selected.has(item.id)
                          return (
                            <li key={item.id}>
                              <button type="button" onClick={() => toggle(item.id)}
                                className={`group flex w-full items-center gap-3 border-t border-[#F2F3F5] px-5 py-3 text-left transition-all duration-200 ${active ? 'bg-[#3180F7]/[0.06]' : 'hover:bg-[#F2F3F5]'}`}>
                                <div className={`flex h-5 w-5 shrink-0 items-center justify-center rounded-md border transition-all duration-200 ${active ? 'border-[#3180F7] bg-[#3180F7]' : 'border-[#C8CEDA] bg-white group-hover:border-[#A4ABBA]'}`}>
                                  {active && <UiIcon name="check" className="h-3.5 w-3.5 animate-[checkIn_0.25s_ease-out] text-white" />}
                                </div>
                                <span className={`flex-1 text-[13px] ${active ? 'text-[#2B313D]' : 'text-[#51535C] group-hover:text-[#2B313D]'}`}>{item.label}</span>
                                <span className={`text-[12px] ${active ? 'font-bold text-[#3180F7]' : 'text-[#A4ABBA]'}`}>+{item.price.toLocaleString()}{c.manwonSuffix}</span>
                              </button>
                            </li>
                          )
                        })}
                      </ul>
                    </div>
                  )}
                </div>
              )
            })}
          </div>

          {/* RIGHT */}
          <aside>
            <div className={`scrollbar-hide sticky space-y-4 overflow-y-auto pb-1 transition-all duration-300 ${presetStuck && quoteKind === 'app' ? 'top-[136px] app:top-[calc(76px+var(--jl-sat,0px))] max-h-[calc(100vh-152px)]' : 'top-[80px] app:top-[calc(20px+var(--jl-sat,0px))] max-h-[calc(100vh-96px)]'}`} style={{ scrollbarWidth: 'none' }}>
              {/* 견적 요약 — 메디니티 장바구니 구성 (헤더 + 선택 항목 + 컴팩트 합계) */}
              <div className="rounded-[24px] bg-white p-5">
                <div className="flex items-center gap-2">
                  <MedinitySectionIcon name="summary" className="size-5" />
                  <h2 className="text-[15px] font-bold text-[#2B313D]">{c.totalEstimate}</h2>
                  <span className="ml-auto rounded-full bg-[#F2F3F5] px-2 py-0.5 text-[11px] font-semibold text-[#51535C]">
                    {c.selectedCount(selectedLines.length)}
                  </span>
                </div>

                {selectedLines.length > 0 ? (
                  <ul className="mt-3 flex max-h-[34vh] flex-col gap-1 overflow-y-auto lg:max-h-[38vh]">
                    {selectedLines.map(l => (
                      <li key={l.id} className="group/li flex items-center gap-2 rounded-lg px-2 py-1.5 text-[13px] hover:bg-[#F2F3F5]">
                        <span className="min-w-0 flex-1">
                          <span className="block truncate font-medium text-[#2B313D]">{l.label}</span>
                          <span className="block truncate text-[11px] text-[#A4ABBA]">{l.catTitle}</span>
                        </span>
                        <span className="shrink-0 tabular-nums text-[#51535C]">{l.price.toLocaleString()}{c.manwonSuffix}</span>
                        <button onClick={() => toggle(l.id)} aria-label="제거" className="shrink-0 text-[#C8CEDA] transition hover:text-[#E36B74]">
                          <UiIcon name="x" className="h-3.5 w-3.5" />
                        </button>
                      </li>
                    ))}
                  </ul>
                ) : (
                  <p className="mt-3 rounded-lg bg-[#F2F3F5] px-3 py-6 text-center text-[12px] text-[#A4ABBA]">{c.selectItemsNotice}</p>
                )}

                <div className="mt-3 space-y-1 border-t border-[#C8CEDA] pt-3 text-[13px]">
                  <div className="flex justify-between text-[#51535C]"><span>{c.itemsTotal}</span><span className="tabular-nums">{calc.baseSum.toLocaleString()}{c.manwonSuffix}</span></div>
                  {calc.nativeAdd > 0 && (
                    <div className="flex justify-between text-[#51535C]"><span>{c.nativeAdjust} (×{nativeMode.mult.toFixed(2)})</span><span className="tabular-nums">+{Math.round(calc.nativeAdd).toLocaleString()}{c.manwonSuffix}</span></div>
                  )}
                  {calc.designAdd > 0 && (
                    <div className="flex justify-between text-[#51535C]"><span>{c.designAdjust} (×{calc.designMult.toFixed(2)})</span><span className="tabular-nums">+{Math.round(calc.designAdd).toLocaleString()}{c.manwonSuffix}</span></div>
                  )}
                  {calc.timeAdd > 0 && (
                    <div className="flex justify-between text-[#51535C]"><span>{c.timelineAdjust} (×{calc.timeMult.toFixed(2)})</span><span className="tabular-nums">+{Math.round(calc.timeAdd).toLocaleString()}{c.manwonSuffix}</span></div>
                  )}
                  <div className="flex justify-between text-[#51535C]"><span>{c.supplyPriceBold}</span><span className="tabular-nums">{calc.subtotal.toLocaleString()}{c.manwonSuffix}</span></div>
                  <div className="flex justify-between text-[#51535C]"><span>{c.vatLine}</span><span className="tabular-nums">+{calc.vat.toLocaleString()}{c.manwonSuffix}</span></div>
                  <div className="flex items-center justify-between pt-1 text-base font-bold">
                    <span className="text-[#2B313D]">{c.vatIncludedFinal}</span>
                    <span className="tabular-nums text-[#3180F7]"><AnimatedWon value={calc.subtotal + calc.vat} format={v => `${Math.round(v).toLocaleString()}${c.manwonSuffix}`} /></span>
                  </div>
                </div>
              </div>

              <div className="space-y-2">
                <button type="button" onClick={printSpec}
                  className="flex w-full items-center justify-center gap-2 rounded-[14px] bg-[#F2F3F5] py-3 text-[13px] font-bold text-[#51535C] transition-colors hover:bg-[#E3E6EB] active:scale-[0.98]">
                  <MedinitySectionIcon name="printer" className="size-4" /> {c.printQuote}
                </button>
                <button type="button" onClick={() => setQuickOpen(true)}
                  className="flex w-full items-center justify-center rounded-[14px] bg-[#3180F7] py-3.5 text-[14px] font-bold text-white transition-colors duration-200 hover:bg-[#2470E6] active:scale-[0.98]">
                  {c.ctaSubmit}
                </button>
                <Link href="/about#문의" className="flex w-full items-center justify-center rounded-[14px] bg-[#F2F3F5] py-3 text-[13px] font-bold text-[#51535C] transition-all hover:bg-[#E3E6EB]">
                  {c.ctaDirectConsult}
                </Link>
              </div>

              <p className="text-[10px] leading-relaxed text-[#A4ABBA]">
                {c.disclaimer}
              </p>
            </div>
          </aside>
        </div>
      </section>
      </>
      )}

      {/* 견적서 PDF (인쇄 전용) — 요약 + 맨먼스/투입인원 + 기능명세서.
          앱 견적 탭일 때만 마운트 — 항상 렌더하면 홈페이지 탭의 PDF 출력까지
          이 앱 견적서가 덮어버린다 (2026-09-10 실사고) */}
      {quoteKind === 'app' && (
      <div className="print-doc hidden print:fixed print:inset-0 print:z-[999] print:block print:bg-white">
        <PrintableSpec
          title={c.quoteDocTitle}
          date={printDate}
          groups={specGroups}
          subtotal={calc.subtotal}
          vat={calc.vat}
          total={calc.subtotal + calc.vat}
          unit={c.manwonSuffix}
          totalMM={calc.totalMM}
          months={Math.max(0.5, calc.calMonths)}
          team={calc.team.map(({ role, mm }) => ({ role: c.roleLabels[role] || role, mm }))}
          mmRateLabel={c.mmFootnote(MM_RATE.toLocaleString())}
        />
      </div>
      )}

      {/* Quick Inquiry Modal — 글래스모피즘 + 전체 Spline 배경 */}
      {quickOpen && (
        <div
          className="fixed inset-0 z-[100] flex items-end justify-center animate-[fadeIn_0.2s_ease-out] sm:items-center"
          onClick={() => !quickSending && setQuickOpen(false)}
        >
          <div
            className="relative mx-auto flex max-h-[92vh] w-full max-w-[440px] animate-[fadeUp_0.35s_ease-out] flex-col overflow-hidden rounded-t-3xl bg-white shadow-[0_24px_80px_rgba(15,23,42,0.3)] sm:rounded-3xl"
            onClick={e => e.stopPropagation()}
          >
            {/* 닫기 */}
            <button
              type="button"
              onClick={() => !quickSending && setQuickOpen(false)}
              aria-label={c.ariaClose}
              className="absolute right-4 top-4 z-20 flex h-8 w-8 items-center justify-center rounded-full bg-[#F2F3F5] text-[#51535C] transition-colors hover:bg-[#E3E6EB]"
            >
              <UiIcon name="x" className="h-4 w-4" />
            </button>

            <div className="scrollbar-hide relative z-10 flex-1 overflow-y-auto">
              {/* 헤더 — 검정 텍스트 (애니메이션 아래 위치) */}
              <div className="animate-[fadeUp_0.5s_ease-out_both] px-7 pb-4 pt-8 text-[#2B313D]" style={{ animationDelay: '80ms' }}>
                <h2 className="text-[26px] font-bold leading-tight tracking-tight text-[#2B313D]">{c.ctaSubmit}</h2>
                <p className="mt-2 text-[12.5px] leading-relaxed text-[#51535C]" dangerouslySetInnerHTML={{ __html: c.modalSubtitle }} />
              </div>

              {/* 폼 */}
              <form onSubmit={handleQuickSubmit} className="px-7 pb-7 pt-2">
                <div className="space-y-3">
                  {[
                    { key: 'phone', label: c.quickPhone, required: true, value: quick.phone, placeholder: c.quickPhonePh },
                    { key: 'email', label: c.quickEmail, required: true, value: quick.email, placeholder: c.quickEmailPh },
                  ].map((f, i) => (
                    <div key={f.key} className="group relative animate-[fadeUp_0.5s_ease-out_both]" style={{ animationDelay: `${260 + i * 70}ms` }}>
                      <input
                        id={`quick-${f.key}`}
                        type={f.key === 'email' ? 'email' : 'text'}
                        value={f.value}
                        onChange={e => setQuick({ ...quick, [f.key]: e.target.value })}
                        required={f.required}
                        placeholder=" "
                        className="peer h-14 w-full rounded-xl bg-[#F2F3F5] px-4 pt-5 text-[14px] font-medium text-[#2B313D] outline-none transition-colors duration-200 hover:bg-[#E3E6EB] focus:bg-white focus:ring-2 focus:ring-[#3180F7]"
                      />
                      <label
                        htmlFor={`quick-${f.key}`}
                        className="pointer-events-none absolute left-4 top-1/2 -translate-y-1/2 text-[13px] font-medium text-[#A4ABBA] transition-all duration-300 peer-focus:top-[10px] peer-focus:translate-y-0 peer-focus:text-[10px] peer-focus:font-bold peer-focus:text-[#3180F7] peer-[:not(:placeholder-shown)]:top-[10px] peer-[:not(:placeholder-shown)]:translate-y-0 peer-[:not(:placeholder-shown)]:text-[10px] peer-[:not(:placeholder-shown)]:font-bold peer-[:not(:placeholder-shown)]:text-[#51535C]"
                      >
                        {f.label}{f.required && <span className="ml-0.5 text-[#3180F7]">*</span>}
                      </label>
                      {/* 플레이스홀더 (포커스 시만) */}
                      <span
                        className="pointer-events-none absolute left-4 top-1/2 -translate-y-1/2 text-[13px] text-[#C8CEDA] opacity-0 transition-opacity duration-200 peer-focus:opacity-100"
                        style={{ top: '32px' }}
                      >
                        {f.value ? '' : f.placeholder}
                      </span>
                    </div>
                  ))}

                  {/* 요청사항 */}
                  <div className="group relative animate-[fadeUp_0.5s_ease-out_both]" style={{ animationDelay: '500ms' }}>
                    <textarea
                      id="quick-memo"
                      value={quick.memo}
                      onChange={e => setQuick({ ...quick, memo: e.target.value })}
                      placeholder=" "
                      rows={5}
                      className="peer w-full resize-none rounded-xl bg-[#F2F3F5] px-4 pb-4 pt-7 text-[13px] font-medium leading-relaxed text-[#2B313D] outline-none transition-colors duration-200 hover:bg-[#E3E6EB] focus:bg-white focus:ring-2 focus:ring-[#3180F7]"
                    />
                    <label
                      htmlFor="quick-memo"
                      className="pointer-events-none absolute left-4 top-3 text-[13px] font-medium text-[#A4ABBA] transition-all duration-300 peer-focus:text-[10px] peer-focus:font-bold peer-focus:text-[#3180F7] peer-[:not(:placeholder-shown)]:text-[10px] peer-[:not(:placeholder-shown)]:font-bold peer-[:not(:placeholder-shown)]:text-[#51535C]"
                    >
                      {c.requestNote}
                    </label>
                  </div>
                </div>

                {/* 개인정보 수집·이용 동의 (필수) */}
                <label className="mt-5 flex cursor-pointer items-center gap-2 select-none">
                  <input type="checkbox" checked={quickAgree} onChange={e => setQuickAgree(e.target.checked)} className="peer sr-only" />
                  <span className="flex size-[18px] shrink-0 items-center justify-center rounded-[6px] bg-[#F2F3F5] transition-colors peer-checked:bg-[#3180F7]">
                    <UiIcon name="check" className={`h-3 w-3 ${quickAgree ? 'text-white' : 'text-[#C8CEDA]'}`} />
                  </span>
                  <span className="text-[12px] text-[#51535C]">{c.quickConsent}</span>
                </label>

                <button
                  type="submit"
                  disabled={quickSending || !quickAgree}
                  style={{ animationDelay: '580ms' }}
                  className={`mt-3 flex h-12 w-full animate-[fadeUp_0.5s_ease-out_both] items-center justify-center rounded-[14px] text-[15px] font-bold text-white transition-colors duration-200 active:scale-[0.98] ${quickSending || !quickAgree ? 'bg-[#C8CEDA]' : 'bg-[#3180F7] hover:bg-[#2470E6]'}`}
                >
                  {quickSending ? c.quickSending : c.ctaSubmit}
                </button>


              </form>
            </div>
          </div>
        </div>
      )}

      {/* Footer */}
      <footer className="bg-white py-12">
        <div className="mx-auto max-w-[1320px] px-6">
          <div className="flex flex-col gap-6 md:flex-row md:items-center md:justify-between">
            <div>
              <div className="flex items-center gap-3">
                <Logo height={20} className="text-[#2B313D]" />
                <span className="text-[13px] text-[#51535C]">{c.footerTag}</span>
              </div>
              <p className="mt-2 text-[11px] text-[#A4ABBA]">{c.footerTagline}</p>
              <p className="text-[10px] text-[#C8CEDA]">{c.footerCopyright}</p>
            </div>
            <div className="flex gap-4 text-[12px] text-[#A4ABBA]">
              <Link href="/" className="transition-colors hover:text-[#51535C]">{c.footerHome}</Link>
              <Link href="/about" className="transition-colors hover:text-[#51535C]">{c.footerAbout}</Link>
              <Link href="/about#문의" className="transition-colors hover:text-[#51535C]">{c.footerContact}</Link>
            </div>
          </div>
        </div>
      </footer>
    </div>
  )
}
