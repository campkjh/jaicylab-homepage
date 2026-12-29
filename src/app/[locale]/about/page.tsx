'use client'

import { useState, useEffect, useRef } from 'react'
import { useInView } from 'framer-motion'
import { useLocale } from 'next-intl'
import Image from 'next/image'
import { Link } from '@/i18n/navigation'
import { ChevronRight, MapPin, Phone, Mail, Building2, FileText, Users, Clock, Send, Shield, X, CheckCircle, Zap, BarChart3, Smartphone, Server, Sparkles, Code2 } from 'lucide-react'
import { toast } from 'sonner'
import { Logo } from '@/components/Logo'
import { FileDropzone } from '@/components/FileDropzone'
import { TechMarquee } from '@/components/TechMarquee'
import { LanguageSwitcher } from '@/components/LanguageSwitcher'
import { MobileMenu } from '@/components/MobileMenu'
import { govNavLabel } from '@/lib/gov-nav'
import { Reveal } from '@/components/Reveal'
import { ABOUT_CONTENT as CONTENT, PORTFOLIO, PORTFOLIO_CATS, type Locale } from '@/content/about'

function CountUp({ target, suffix = '' }: { target: number; suffix?: string }) {
  const [val, setVal] = useState(0)
  const ref = useRef<HTMLSpanElement>(null)
  const visible = useInView(ref, { once: true, amount: 0.3 })
  useEffect(() => {
    if (!visible) return
    const dur = 1500; const st = Date.now()
    const tick = () => { const p = Math.min(1, (Date.now() - st) / dur); setVal(Math.round(target * p)); if (p < 1) requestAnimationFrame(tick) }
    tick()
  }, [visible, target])
  return <span ref={ref}>{val.toLocaleString()}{suffix}</span>
}

export default function AboutPage() {
  const locale = useLocale() as Locale
  const c = CONTENT[locale] ?? CONTENT.ko

  const [inquiry, setInquiry] = useState({ company: '', name: '', phone: '', email: '', message: '' })
  const [sending, setSending] = useState(false)
  const [files, setFiles] = useState<File[]>([])
  const [showPrivacy, setShowPrivacy] = useState(false)
  const [showTerms, setShowTerms] = useState(false)
  const [scrollY, setScrollY] = useState(0)

  useEffect(() => {
    const h = () => setScrollY(window.scrollY)
    window.addEventListener('scroll', h, { passive: true })
    return () => window.removeEventListener('scroll', h)
  }, [])

  function scrollTo(id: string) { document.getElementById(id)?.scrollIntoView({ behavior: 'smooth' }) }

  async function handleInquiry(e: React.FormEvent) {
    e.preventDefault()
    if (!inquiry.name || !inquiry.phone || !inquiry.message) { toast.error(c.formRequired); return }
    setSending(true)
    try {
      const res = await fetch('/api/inquiry', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          name: inquiry.name,
          phone: inquiry.phone,
          email: inquiry.email,
          memo: [
            inquiry.company ? `${c.formCompanyLabel}: ${inquiry.company}` : '',
            '',
            inquiry.message,
            files.length ? c.formAttachNote(files.length) : '',
          ].filter(Boolean).join('\n'),
        }),
      })
      if (!res.ok) {
        const data = await res.json().catch(() => ({}))
        throw new Error(data.error || c.formFail)
      }
      toast.success(c.formSuccess)
      setInquiry({ company: '', name: '', phone: '', email: '', message: '' })
      setFiles([])
    } catch (err) {
      toast.error(err instanceof Error ? err.message : c.formFail)
    } finally {
      setSending(false)
    }
  }

  return (
    <div className="min-h-screen bg-[#050505] text-white overflow-x-hidden">

      {/* Header */}
      <header className={`fixed top-0 left-0 right-0 z-50 transition-all duration-500 ${scrollY > 50 ? 'bg-black/60 backdrop-blur-2xl border-b border-white/5' : 'bg-transparent'}`}>
        <div className="mx-auto flex h-[60px] max-w-[1200px] items-center justify-between px-6">
          <Link href="/" className="flex items-center gap-3">
            <Logo height={22} className="text-white" />
          </Link>
          {/* 메뉴 — 회사소개 · 자가견적 · 가이드 · 문의 (메디니티식 세그먼트 탭) */}
          <nav className="hidden items-center gap-1 rounded-2xl bg-white/[0.06] p-1 md:flex">
            <button onClick={() => scrollTo('about')} className="rounded-[13px] bg-white/95 px-4 py-1.5 text-[13px] font-bold text-[#0b0b0b] transition-colors">{c.nav.about}</button>
            <Link href="/estimate" className="rounded-[13px] px-4 py-1.5 text-[13px] font-semibold text-white/45 transition-colors hover:text-white">{c.extraSelfEstimate}</Link>
            <Link href="/guides" className="rounded-[13px] px-4 py-1.5 text-[13px] font-semibold text-white/45 transition-colors hover:text-white">{c.extraGuides}</Link>
            <Link href="/gov" className="rounded-[13px] px-4 py-1.5 text-[13px] font-semibold text-white/45 transition-colors hover:text-white">{govNavLabel(locale)}</Link>
            <button onClick={() => scrollTo('contact')} className="rounded-[13px] px-4 py-1.5 text-[13px] font-semibold text-white/45 transition-colors hover:text-white">{c.nav.contact}</button>
          </nav>
          <div className="flex items-center gap-2 sm:gap-3">
            <LanguageSwitcher />
            <button onClick={() => scrollTo('contact')} className="hidden bg-white px-5 py-2 text-[13px] font-bold text-black transition-all hover:bg-white/90 active:scale-95 md:inline-block">{c.ctaInquiry}</button>
            <MobileMenu
              theme="dark"
              items={[
                { label: c.nav.about, onClick: () => scrollTo('about'), active: true },
                { label: c.extraSelfEstimate, href: '/estimate' },
                { label: c.extraGuides, href: '/guides' },
                { label: govNavLabel(locale), href: '/gov' },
                { label: c.nav.contact, onClick: () => scrollTo('contact') },
              ]}
              cta={{ label: c.ctaInquiry, onClick: () => scrollTo('contact') }}
            />
          </div>
        </div>
      </header>

      {/* Hero — Spline */}
      <section className="relative flex min-h-screen items-center justify-center pt-[60px] app:pt-[var(--jl-sat,0px)]">
        <div className="absolute inset-0 overflow-hidden">
          <iframe src="https://my.spline.design/unchained-23GT0claXxFpb4SHPFQ6IaFv/" className="h-full w-full border-none opacity-40" style={{ pointerEvents: 'none' }} />
        </div>
        <div className="absolute inset-0 bg-gradient-to-b from-transparent via-transparent to-[#050505]" />
        <div className="relative z-10 text-center px-6">
          <Reveal>
            <p className="mb-4 text-[12px] font-bold tracking-wide text-white/30">{c.heroKicker}</p>
          </Reveal>
          <Reveal delay={200}>
            <h1 className="break-keep text-[clamp(30px,9.6vw,44px)] font-bold leading-[1.1] tracking-tight md:text-[72px]">
              <span className="bg-gradient-to-r from-white to-white/60 bg-clip-text text-transparent">{c.heroTitle1}</span><br />
              <span className="bg-gradient-to-r from-[#2979FF] to-[#82b1ff] bg-clip-text text-transparent">{c.heroTitle2}</span>
            </h1>
          </Reveal>
          <Reveal delay={400}>
            <p className="mx-auto mt-6 max-w-[520px] break-keep text-[15px] leading-relaxed text-white/40">
              {c.heroDesc1}<br />
              {c.heroDesc2}
            </p>
          </Reveal>
          <Reveal delay={600}>
            <div className="mt-10 flex justify-center gap-3">
              <button onClick={() => scrollTo('contact')} className="whitespace-nowrap bg-white px-5 py-3.5 text-[15px] font-bold text-black transition-all min-[400px]:px-8 hover:bg-white/90 active:scale-95">{c.heroCta1}</button>
              <button onClick={() => scrollTo('services')} className="whitespace-nowrap border border-white/15 px-5 py-3.5 text-[15px] font-bold text-white/60 transition-all min-[400px]:px-8 hover:bg-white/5 hover:text-white">{c.heroCta2}</button>
            </div>
          </Reveal>
        </div>
        <div className="absolute bottom-8 left-1/2 -translate-x-1/2 animate-bounce"><ChevronRight className="h-5 w-5 rotate-90 text-white/15" /></div>
      </section>

      {/* About */}
      <section id="about" className="border-t border-white/5 py-28">
        <div className="mx-auto max-w-[1100px] px-6">
          <Reveal><p className="text-[11px] font-bold tracking-wide text-[#2979FF]">{c.aboutKicker}</p></Reveal>
          <Reveal delay={100}><h2 className="mt-3 text-[36px] font-bold tracking-tight">{c.aboutTitle}</h2></Reveal>
          <Reveal delay={200}>
            <p className="mt-6 max-w-[640px] text-[15px] leading-[1.9] text-white/40">
              {c.aboutDesc}
            </p>
          </Reveal>

          {/* Spline + stats */}
          <div className="mt-16 flex flex-col items-center gap-8 md:flex-row">
            <div className="w-full md:w-1/2 h-[350px] relative">
              <iframe src="https://my.spline.design/earthdayandnight-uYL2SNcaKz91RDsQEV88Kqig/" className="h-full w-full border-none rounded-2xl" style={{ pointerEvents: 'none' }} />
            </div>
            <div className="w-full md:w-1/2 space-y-6">
              <Reveal>
                <p className="text-[11px] font-bold tracking-wide text-white/20">{c.ourTrackKicker}</p>
                <h3 className="mt-2 text-[24px] font-bold">{c.ourTrackTitle1}<br />{c.ourTrackTitle2}</h3>
              </Reveal>
              <div className="grid grid-cols-2 gap-4">
                {[
                  { num: 30, suffix: '+', label: c.statLaunched, icon: <Building2 className="h-4 w-4" /> },
                  { num: 100, suffix: 'k+', label: c.statUsers, icon: <Users className="h-4 w-4" /> },
                  { num: 99, suffix: '.9%', label: c.statUptime, icon: <Zap className="h-4 w-4" /> },
                  { num: 24, suffix: '/7', label: c.statIssue, icon: <Clock className="h-4 w-4" /> },
                ].map((s, i) => (
                  <Reveal key={i} delay={i * 100}>
                    <div className="border border-white/8 bg-white/[0.02] p-4 transition-all hover:border-white/15 hover:bg-white/[0.04]">
                      <div className="flex items-center gap-2 text-white/20 mb-2">{s.icon}<span className="text-[10px] tracking-wider">{s.label}</span></div>
                      <p className="text-[28px] font-bold text-white"><CountUp target={s.num} suffix={s.suffix} /></p>
                    </div>
                  </Reveal>
                ))}
              </div>
            </div>
          </div>

          {/* Core values */}
          <div className="mt-20 grid gap-4 md:grid-cols-3">
            {[
              { icon: <Building2 className="h-6 w-6" />, title: c.value1Title, desc: c.value1Desc },
              { icon: <Users className="h-6 w-6" />, title: c.value2Title, desc: c.value2Desc },
              { icon: <BarChart3 className="h-6 w-6" />, title: c.value3Title, desc: c.value3Desc },
            ].map((item, i) => (
              <Reveal key={i} delay={i * 100}>
                <div className="group border border-white/8 p-6 transition-all duration-300 hover:border-[#2979FF]/30 hover:bg-[#2979FF]/[0.03]">
                  <div className="flex h-12 w-12 items-center justify-center bg-[#2979FF]/10 text-[#2979FF] transition-transform duration-300 group-hover:scale-110">{item.icon}</div>
                  <h3 className="mt-4 text-[17px] font-bold">{item.title}</h3>
                  <p className="mt-2 text-[13px] leading-relaxed text-white/40">{item.desc}</p>
                </div>
              </Reveal>
            ))}
          </div>
        </div>
      </section>

      {/* Tech stack — white */}
      <section id="tech" className="border-t border-white/5 bg-white py-24">
        <div className="mx-auto max-w-[1100px] px-6">
          <Reveal><p className="text-[11px] font-bold tracking-wide text-[#2979FF]">{c.techKicker}</p></Reveal>
          <Reveal delay={100}><h2 className="mt-3 text-[32px] font-bold tracking-tight text-slate-900">{c.techTitle}</h2></Reveal>
          <Reveal delay={200}>
            <p className="mt-4 max-w-[620px] text-[14px] leading-relaxed text-slate-500">
              {c.techDesc}
            </p>
          </Reveal>
          <Reveal delay={300}>
            <div className="mt-10">
              <TechMarquee />
            </div>
          </Reveal>
          <Reveal delay={400}>
            <div className="mt-6 flex flex-wrap gap-2">
              {[
                'Swift / SwiftUI', 'Kotlin / Compose', 'React Native', 'Flutter',
                'Next.js / React', 'Vue.js / Nuxt', 'Node.js / NestJS', 'Spring Boot',
                'Ionic / Capacitor', 'Supabase / Firebase', 'PostgreSQL / MongoDB', 'AWS / GCP / Vercel',
              ].map(t => (
                <span key={t} className="rounded-full border border-slate-200 bg-slate-50 px-3 py-1 text-[12px] font-medium text-slate-600">{t}</span>
              ))}
            </div>
          </Reveal>
        </div>
      </section>

      {/* Services */}
      <section id="services" className="border-t border-white/5 py-28 bg-white/[0.01]">
        <div className="mx-auto max-w-[1100px] px-6">
          <Reveal><p className="text-[11px] font-bold tracking-wide text-[#2979FF]">{c.servicesKicker}</p></Reveal>
          <Reveal delay={100}><h2 className="mt-3 text-[32px] font-bold tracking-tight">{c.servicesTitle1}<br />{c.servicesTitle2}</h2></Reveal>
          <div className="mt-12 grid gap-4 md:grid-cols-2">
            {[
              { icon: <Smartphone className="h-5 w-5" />, title: c.service1Title, desc: c.service1Desc },
              { icon: <Code2 className="h-5 w-5" />, title: c.service2Title, desc: c.service2Desc },
              { icon: <Server className="h-5 w-5" />, title: c.service3Title, desc: c.service3Desc },
              { icon: <Sparkles className="h-5 w-5" />, title: c.service4Title, desc: c.service4Desc },
            ].map((t, i) => (
              <Reveal key={i} delay={i * 80}>
                <div className="group flex items-start gap-4 border border-white/8 bg-white/[0.02] p-5 transition-all hover:border-[#2979FF]/30 hover:bg-[#2979FF]/[0.03]">
                  <div className="flex h-10 w-10 shrink-0 items-center justify-center bg-[#2979FF]/10 text-[#2979FF] transition-transform group-hover:scale-110">{t.icon}</div>
                  <div>
                    <p className="text-[15px] font-bold">{t.title}</p>
                    <p className="mt-1 text-[13px] text-white/40">{t.desc}</p>
                  </div>
                </div>
              </Reveal>
            ))}
          </div>
        </div>
      </section>

      {/* Portfolio */}
      <section id="portfolio" className="border-t border-white/5 py-28">
        <div className="mx-auto max-w-[1100px] px-6">
          <Reveal><p className="text-[11px] font-bold tracking-wide text-[#2979FF]">PORTFOLIO</p></Reveal>
          <Reveal delay={100}><h2 className="mt-3 text-[32px] font-bold tracking-tight">{c.nav.portfolio}</h2></Reveal>
          <div className="mt-12 grid gap-5 md:grid-cols-2">
            {PORTFOLIO.map((pf, i) => (
              <Reveal key={pf.name} delay={i * 70}>
                <div className="group overflow-hidden border border-white/8 bg-white/[0.02] transition-all duration-300 hover:border-[#2979FF]/30 hover:shadow-[0_18px_60px_rgba(41,121,255,0.14)]">
                  <div className="relative aspect-video overflow-hidden">
                    <Image src={pf.img} alt={pf.name} fill sizes="(max-width: 768px) 100vw, 550px"
                      className="object-cover transition-transform duration-[600ms] ease-out group-hover:scale-[1.04]" />
                  </div>
                  <div className="flex items-center justify-between gap-3 px-5 py-4">
                    <span className="text-[15px] font-bold text-white">{pf.name}</span>
                    <span className="shrink-0 border border-white/10 px-2.5 py-1 text-[11px] tracking-wider text-white/40">
                      {(PORTFOLIO_CATS[locale] ?? PORTFOLIO_CATS.ko)[pf.cat]}
                    </span>
                  </div>
                </div>
              </Reveal>
            ))}
          </div>
        </div>
      </section>

      {/* Process */}
      <section id="process" className="border-t border-white/5 py-28">
        <div className="mx-auto max-w-[1000px] px-6">
          <Reveal><p className="text-[11px] font-bold tracking-wide text-[#2979FF]">{c.processKicker}</p></Reveal>
          <Reveal delay={100}><h2 className="mt-3 text-[32px] font-bold tracking-tight">{c.processTitle}</h2></Reveal>
          <div className="mt-12 grid gap-4 md:grid-cols-4">
            {[
              { step: '01', title: 'Discovery', color: '#ef4444', items: c.step1Items },
              { step: '02', title: 'Design', color: '#f59e0b', items: c.step2Items },
              { step: '03', title: 'Build', color: '#2979FF', items: c.step3Items },
              { step: '04', title: 'Launch & Grow', color: '#22c55e', items: c.step4Items },
            ].map((r, i) => (
              <Reveal key={i} delay={i * 120}>
                <div className="group border border-white/8 p-6 transition-all hover:border-white/15 h-full">
                  <div className="mb-4 flex items-center gap-2">
                    <div className="h-3 w-3 transition-transform group-hover:scale-125" style={{ background: r.color }} />
                    <span className="text-[11px] font-bold tracking-wider text-white/30">{r.step}</span>
                  </div>
                  <p className="text-[16px] font-bold">{r.title}</p>
                  <ul className="mt-3 space-y-1.5">{r.items.map((item, j) => (<li key={j} className="text-[13px] text-white/40 transition-colors group-hover:text-white/60">• {item}</li>))}</ul>
                </div>
              </Reveal>
            ))}
          </div>
        </div>
      </section>

      {/* Vision */}
      <section id="vision" className="border-t border-white/5 py-28 bg-white/[0.01]">
        <div className="mx-auto max-w-[1000px] px-6">
          <Reveal><p className="text-[11px] font-bold tracking-wide text-[#2979FF]">{c.visionKicker}</p></Reveal>
          <Reveal delay={100}>
            <h2 className="mt-3 text-[32px] font-bold tracking-tight">{c.visionTitle1}<br />{c.visionTitle2}</h2>
          </Reveal>
          <div className="mt-12 grid gap-4 md:grid-cols-2">
            {c.visionPairs.map((p, i) => (
              <Reveal key={i} delay={i * 80}>
                <div className="flex border border-white/8 overflow-hidden">
                  <div className="flex-1 bg-red-500/5 p-4 border-r border-white/5">
                    <p className="text-[11px] font-bold text-red-400/60 mb-1">BEFORE</p>
                    <p className="text-[13px] text-white/40">{p.before}</p>
                  </div>
                  <div className="flex-1 bg-[#2979FF]/5 p-4">
                    <p className="text-[11px] font-bold text-[#2979FF]/60 mb-1">AFTER</p>
                    <p className="text-[13px] text-white/60">{p.after}</p>
                  </div>
                </div>
              </Reveal>
            ))}
          </div>
        </div>
      </section>

      {/* Resources */}
      <section id="resources" className="border-t border-white/5 py-28">
        <div className="mx-auto max-w-[1000px] px-6">
          <Reveal><p className="text-[11px] font-bold tracking-wide text-[#2979FF]">{c.resourcesKicker}</p></Reveal>
          <Reveal delay={100}><h2 className="mt-3 text-[32px] font-bold">{c.resourcesTitle}</h2></Reveal>
          <div className="mt-12 grid gap-3 md:grid-cols-2">
            {[
              { icon: <FileText className="h-5 w-5" />, title: c.resCompanyIntro, desc: 'PDF', action: () => toast(c.resPreparing) },
              { icon: <FileText className="h-5 w-5" />, title: c.resPortfolio, desc: 'PDF', action: () => toast(c.resPreparing) },
              { icon: <Shield className="h-5 w-5" />, title: c.resPrivacy, desc: '', action: () => setShowPrivacy(true) },
              { icon: <FileText className="h-5 w-5" />, title: c.resTerms, desc: '', action: () => setShowTerms(true) },
            ].map((item, i) => (
              <Reveal key={i} delay={i * 80}>
                <button onClick={item.action} className="group flex w-full items-center gap-4 border border-white/8 p-5 text-left transition-all hover:border-[#2979FF]/30 hover:bg-[#2979FF]/[0.02]">
                  <div className="flex h-11 w-11 shrink-0 items-center justify-center bg-[#2979FF]/10 text-[#2979FF] transition-transform group-hover:scale-110">{item.icon}</div>
                  <div className="flex-1"><p className="text-[15px] font-bold">{item.title}</p></div>
                  {item.desc && <span className="text-[11px] text-white/15">{item.desc}</span>}
                  <ChevronRight className="h-4 w-4 text-white/10 transition-transform group-hover:translate-x-1" />
                </button>
              </Reveal>
            ))}
          </div>
        </div>
      </section>

      {/* Contact */}
      <section id="contact" className="border-t border-white/5 py-28 bg-white/[0.01]">
        <div className="mx-auto grid max-w-[1000px] gap-12 px-6 md:grid-cols-[1fr_1.2fr]">
          <div>
            <Reveal><p className="text-[11px] font-bold tracking-wide text-[#2979FF]">{c.contactKicker}</p></Reveal>
            <Reveal delay={100}><h2 className="mt-3 text-[32px] font-bold">{c.contactTitle}</h2></Reveal>
            <Reveal delay={200}>
              <p className="mt-4 text-[14px] leading-relaxed text-white/40">
                {c.contactDesc1}<br />{c.contactDesc2}
              </p>
            </Reveal>
            <Reveal delay={300}>
              <div className="mt-8 space-y-3 text-[13px] text-white/50">
                <p className="flex items-center gap-2"><Mail className="h-4 w-4 text-[#2979FF]" /> jaicylab2009@gmail.com</p>
                <p className="flex items-center gap-2"><Phone className="h-4 w-4 text-[#2979FF]" /> +82-10-9433-5674</p>
                <p className="flex items-center gap-2"><MapPin className="h-4 w-4 text-[#2979FF]" /> {c.contactAddress}</p>
              </div>
            </Reveal>
          </div>
          <Reveal delay={200}>
            <form onSubmit={handleInquiry} className="space-y-3">
              {[
                { ph: c.formCompany, k: 'company', req: false },
                { ph: c.formName, k: 'name', req: true },
                { ph: c.formPhone, k: 'phone', req: true },
                { ph: c.formEmail, k: 'email', req: false },
              ].map(f => (
                <input key={f.k} className="h-12 w-full border border-white/8 bg-white/[0.03] px-4 text-[14px] text-white outline-none transition-all placeholder-white/20 focus:border-[#2979FF] focus:bg-[#2979FF]/[0.02]" placeholder={f.ph} value={(inquiry as Record<string, string>)[f.k]} onChange={e => setInquiry({ ...inquiry, [f.k]: e.target.value })} required={f.req} />
              ))}
              <textarea className="h-40 w-full resize-none border border-white/8 bg-white/[0.03] px-4 py-3 text-[14px] text-white outline-none transition-all placeholder-white/20 focus:border-[#2979FF]" placeholder={c.formMessage} value={inquiry.message} onChange={e => setInquiry({ ...inquiry, message: e.target.value })} required />
              <FileDropzone theme="dark" files={files} onChange={setFiles} />
              <button type="submit" disabled={sending} className="flex w-full items-center justify-center gap-2 bg-white py-3.5 text-[15px] font-bold text-black transition-all hover:bg-white/90 active:scale-[0.98] disabled:opacity-50">
                <Send className="h-4 w-4" /> {sending ? c.formSending : c.formSubmit}
              </button>
            </form>
          </Reveal>
        </div>
      </section>

      {/* Footer */}
      <footer className="border-t border-white/5 py-12">
        <div className="mx-auto max-w-[1000px] px-6">
          <div className="flex flex-col gap-6 md:flex-row md:items-center md:justify-between">
            <div>
              <div className="flex items-center gap-3">
                <Logo height={20} className="text-white" />
                <span className="text-[13px] text-white/30">{c.footerBrandSub}</span>
              </div>
              <p className="mt-2 text-[11px] text-white/15">{c.footerTag} | T +82-10-9433-5674 | E jaicylab2009@gmail.com</p>
              <p className="text-[10px] text-white/10">{c.footerCopy}</p>
            </div>
            <div className="flex gap-4 text-[12px] text-white/25">
              <button onClick={() => setShowPrivacy(true)} className="transition-colors hover:text-white/50">{c.footerPrivacy}</button>
              <button onClick={() => setShowTerms(true)} className="transition-colors hover:text-white/50">{c.footerTerms}</button>
              <Link href="/" className="transition-colors hover:text-white/50">{c.footerHome}</Link>
            </div>
          </div>
        </div>
      </footer>

      {/* Privacy */}
      {showPrivacy && (
        <div className="fixed inset-0 z-[100] flex items-center justify-center bg-black/80 backdrop-blur-sm p-4" onClick={() => setShowPrivacy(false)}>
          <div className="relative w-full max-w-[700px] max-h-[80vh] overflow-auto bg-[#111] border border-white/10 p-8 animate-[scaleIn_0.2s_ease-out]" onClick={e => e.stopPropagation()}>
            <button onClick={() => setShowPrivacy(false)} className="absolute top-4 right-4 text-white/20 hover:text-white transition-colors"><X className="h-5 w-5" /></button>
            <h2 className="text-[22px] font-bold mb-6">{c.privacyTitle}</h2>
            <div className="space-y-4 text-[13px] leading-[1.8] text-white/45">
              {c.privacyArticles.map((a, i) => (
                <p key={i}><strong className="text-white/80">{a.h}</strong><br />{a.b}</p>
              ))}
              <p className="text-white/15">{c.privacyEffective}</p>
            </div>
          </div>
        </div>
      )}

      {/* Terms */}
      {showTerms && (
        <div className="fixed inset-0 z-[100] flex items-center justify-center bg-black/80 backdrop-blur-sm p-4" onClick={() => setShowTerms(false)}>
          <div className="relative w-full max-w-[700px] max-h-[80vh] overflow-auto bg-[#111] border border-white/10 p-8 animate-[scaleIn_0.2s_ease-out]" onClick={e => e.stopPropagation()}>
            <button onClick={() => setShowTerms(false)} className="absolute top-4 right-4 text-white/20 hover:text-white transition-colors"><X className="h-5 w-5" /></button>
            <h2 className="text-[22px] font-bold mb-6">{c.termsTitle}</h2>
            <div className="space-y-4 text-[13px] leading-[1.8] text-white/45">
              {c.termsArticles.map((a, i) => (
                <p key={i}><strong className="text-white/80">{a.h}</strong><br />{a.b}</p>
              ))}
              <p className="text-white/15">{c.termsEffective}</p>
            </div>
          </div>
        </div>
      )}

      <style>{`@keyframes scaleIn { from { opacity: 0; transform: scale(0.95); } to { opacity: 1; transform: scale(1); } }`}</style>
    </div>
  )
}
