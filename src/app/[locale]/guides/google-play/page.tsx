'use client'

import { useLocale } from 'next-intl'
import { GuideTemplate } from '@/components/GuideTemplate'
import { GOOGLE_PLAY as DATA } from '@/content/guides/google-play'
import { Play, User, Shield, CreditCard, FileText, Building2, Mail, Key, ExternalLink } from 'lucide-react'

type Locale = 'ko' | 'en' | 'ja' | 'zh'

const ICONS = {
  user: <User className="h-5 w-5" />,
  shield: <Shield className="h-5 w-5" />,
  card: <CreditCard className="h-5 w-5" />,
  file: <FileText className="h-5 w-5" />,
  building: <Building2 className="h-5 w-5" />,
  mail: <Mail className="h-5 w-5" />,
  key: <Key className="h-5 w-5" />,
  external: <ExternalLink className="h-5 w-5" />,
  settings: <Play className="h-5 w-5" />,
}

export default function Page() {
  const locale = useLocale() as Locale
  const d = DATA[locale] ?? DATA.ko
  const icon = (name: string) => ICONS[name as keyof typeof ICONS]
  return (
    <GuideTemplate
      {...d}
      overviewItems={d.overviewItems.map(i => ({ ...i, icon: icon(i.icon) }))}
      steps={d.steps.map(s => ({ ...s, icon: icon(s.icon) }))}
      badge={{ icon: <Play className="h-3.5 w-3.5 text-white/80" />, text: d.badge.text }}
    />
  )
}
