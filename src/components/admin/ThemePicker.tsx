'use client'

/* eslint-disable @next/next/no-img-element */

import { useState } from 'react'
import { useRouter } from 'next/navigation'
import Icon from './Icon'
import { ADMIN_THEMES, THEME_COOKIE, type AdminTheme } from '@/lib/admin-theme'

export default function ThemePicker({ initial }: { initial: string }) {
  const router = useRouter()
  const [now, setNow] = useState(initial)

  const pick = (t: AdminTheme) => {
    setNow(t.id)
    document.cookie = `${THEME_COOKIE}=${t.id}; path=/; max-age=31536000; samesite=lax`
    Object.assign(document.documentElement.dataset, { theme: t.id, tone: t.tone, kind: t.kind })
    // 아래 장면(산·바다)은 서버가 다시 그려 준다
    router.refresh()
  }

  return (
    <>
      {(['season', 'picture'] as const).map(kind => (
        <div key={kind} className="mb-8">
          <h3 className="ad-h">{kind === 'season' ? '기본 · 계절 장면' : '그림'}</h3>
          <ul className={`grid gap-3 ${kind === 'season' ? 'grid-cols-2 sm:grid-cols-4' : 'grid-cols-3 sm:grid-cols-5'}`}>
            {ADMIN_THEMES.filter(t => t.kind === kind || (kind === 'season' && t.kind === 'plain')).map(t => (
              <li key={t.id}>
                <button
                  type="button"
                  onClick={() => pick(t)}
                  aria-pressed={now === t.id}
                  className={`group relative block w-full overflow-hidden rounded-[18px] text-left transition ${now === t.id ? 'ring-3 ring-brand' : 'ring-1 ring-line hover:ring-ink-muted'}`}
                >
                  {t.kind === 'plain' ? (
                    <span className="flex aspect-[16/10] w-full items-end bg-[#f1f1f4] pt-11 pl-4" aria-hidden>
                      <span className="block h-full w-full rounded-tl-xl bg-white shadow-[0_4px_18px_rgba(30,30,60,.08)]" />
                    </span>
                  ) : (
                    <img
                      src={`/images/admin-theme/${t.id}${kind === 'picture' ? '-s' : ''}.jpg`}
                      alt=""
                      className={`w-full object-cover transition duration-300 group-hover:scale-[1.03] ${kind === 'season' ? 'aspect-[16/10]' : 'aspect-[4/5]'}`}
                    />
                  )}
                  <span className={`absolute left-2 ${kind === 'season' ? 'top-2' : 'right-2 bottom-2'} flex h-8 gap-1.5 items-center justify-between rounded-full bg-white/60 pr-2.5 pl-3 text-[13px] font-semibold text-[#191f28] shadow-[inset_0_1px_0_rgba(255,255,255,.9)] backdrop-blur-xl`}>
                    {t.name}
                    {now === t.id && <Icon name="checkCircle" className="size-4 text-brand" />}
                  </span>
                </button>
              </li>
            ))}
          </ul>
        </div>
      ))}
    </>
  )
}
