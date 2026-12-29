import type { Metadata } from 'next'
import { setRequestLocale } from 'next-intl/server'
import { Link } from '@/i18n/navigation'
import { PRIVACY_DOCS as DOCS, type Locale } from '@/content/privacy'

// 앱스토어 심사용 개인정보처리방침 고정 주소(/privacy). 홈 푸터 팝업과 같은 내용 + 앱 안내.
export async function generateMetadata({ params }: { params: Promise<{ locale: string }> }): Promise<Metadata> {
  const { locale } = await params
  return { title: (DOCS[locale as Locale] ?? DOCS.ko).title }
}

export default async function PrivacyPage({ params }: { params: Promise<{ locale: string }> }) {
  const { locale } = await params
  setRequestLocale(locale)
  const d = DOCS[locale as Locale] ?? DOCS.ko
  return (
    <main className="min-h-screen bg-[#050505] px-6 pb-24 pt-20 text-white app:pt-[calc(20px+var(--jl-sat,0px))] app:pb-[calc(96px+var(--jl-sab,0px))]">
      <div className="mx-auto max-w-[720px]">
        <Link href="/" className="text-[13px] text-white/40 transition-colors hover:text-white/70">← {d.home}</Link>
        <h1 className="mt-6 text-[28px] font-bold tracking-tight">{d.title}</h1>
        <p className="mt-4 text-[14px] leading-[1.8] text-white/55">{d.intro}</p>
        <div className="mt-10 space-y-8">
          {d.articles.map(a => (
            <section key={a.h}>
              <h2 className="text-[16px] font-semibold text-white/90">{a.h}</h2>
              <ul className="mt-2 space-y-1.5 text-[14px] leading-[1.8] text-white/55">
                {a.b.map(line => <li key={line}>{line}</li>)}
              </ul>
            </section>
          ))}
        </div>
        <p className="mt-12 text-[13px] text-white/30">{d.effective}</p>
      </div>
    </main>
  )
}
