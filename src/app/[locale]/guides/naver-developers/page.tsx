'use client'

import { useLocale } from 'next-intl'
import { GuideTemplate } from '@/components/GuideTemplate'
import { NAVER_DEVELOPERS as DATA } from '@/content/guides/naver-developers'
import { Globe, User, Shield, FileText, Key, Settings, MapPin, Search } from 'lucide-react'

type Locale = 'ko' | 'en' | 'ja' | 'zh'

const ICONS = {
  user: <User className="h-5 w-5" />,
  settings: <Settings className="h-5 w-5" />,
  key: <Key className="h-5 w-5" />,
  globe: <Globe className="h-5 w-5" />,
  shield: <Shield className="h-5 w-5" />,
  file: <FileText className="h-5 w-5" />,
  map: <MapPin className="h-5 w-5" />,
  search: <Search className="h-5 w-5" />,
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
      badge={{ icon: <Globe className="h-3.5 w-3.5 text-white/80" />, text: d.badge.text }}
      heroImage="/네이버 개발자 히어로섹션.jpg"
    />
  )
}
