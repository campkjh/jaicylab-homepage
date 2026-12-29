'use client'

import { useLocale } from 'next-intl'
import { GuideTemplate } from '@/components/GuideTemplate'
import { PORTONE as DATA } from '@/content/guides/portone'
import { CreditCard, User, FileText, Settings, Key, Shield, Store, Zap } from 'lucide-react'

type Locale = 'ko' | 'en' | 'ja' | 'zh'

const badgeIcon = <CreditCard className="h-3.5 w-3.5 text-white/80" />
const iconFileText = <FileText className="h-5 w-5" />
const iconStore = <Store className="h-5 w-5" />
const iconSettings = <Settings className="h-5 w-5" />
const iconShield = <Shield className="h-5 w-5" />
const iconUser = <User className="h-5 w-5" />
const iconKey = <Key className="h-5 w-5" />
const iconZap = <Zap className="h-5 w-5" />

const OVERVIEW_ICONS = [iconFileText, iconStore, iconSettings, iconShield]
const STEP_ICONS = [iconUser, iconStore, iconSettings, iconKey, iconSettings, iconZap, iconShield, iconSettings]

export default function PortoneGuidePage() {
  const locale = useLocale() as Locale
  const d = DATA[locale] ?? DATA.ko
  return (
    <GuideTemplate
      badge={{ icon: badgeIcon, text: d.badgeText }}
      titleTop={d.titleTop}
      titleBottom={d.titleBottom}
      description={d.description}
      primaryCta={{ label: d.primaryCtaLabel, href: 'https://admin.portone.io' }}
      heroImage="/cb.png"
      stats={d.stats}
      overviewTitle={d.overviewTitle}
      overviewDesc={d.overviewDesc}
      overviewItems={d.overviewItems.map((it, i) => ({ ...it, icon: OVERVIEW_ICONS[i] }))}
      steps={d.steps.map((s, i) => ({ ...s, icon: STEP_ICONS[i] }))}
      pitfalls={d.pitfalls}
      resources={d.resources}
    />
  )
}
