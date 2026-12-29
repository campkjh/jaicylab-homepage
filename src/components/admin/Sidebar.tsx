'use client'

/* eslint-disable @next/next/no-img-element */

import { useEffect, useLayoutEffect, useRef, useState } from 'react'
import Link from 'next/link'
import { usePathname } from 'next/navigation'
import { logout } from '@/app/admin/actions'
import { usePresence } from './PresenceProvider'
import Wordmark from './Wordmark'
import Avatar from './Avatar'
import Icon from './Icon'

/** 마지막 접속 후 지난 초 → '방금 전 / N분 전 / N시간 전 / N일 전'. */
function lastSeenLabel(sec: number): string {
  if (sec < 60) return '방금 전'
  const min = Math.floor(sec / 60)
  if (min < 60) return `${min}분 전`
  const hour = Math.floor(min / 60)
  if (hour < 24) return `${hour}시간 전`
  return `${Math.floor(hour / 24)}일 전`
}

/** 정확한 시각(툴팁용). 서버가 준 '지난 초'로 역산한다. */
function lastSeenTitle(sec: number): string {
  const d = new Date(Date.now() - sec * 1000)
  return `마지막 접속 ${d.getMonth() + 1}월 ${d.getDate()}일 ${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`
}

/** 메뉴 한 줄 = 컬러 아이콘(public/images/admin-menu) + 옅은 바탕. 맥 프로그램도 같은 묶음을 쓴다. */
const NAV: { label: string; items: { href: string; label: string; icon: string; tint: string }[] }[] = [
  { label: '', items: [{ href: '/admin', label: '대시보드', icon: 'home', tint: '#E8F1FF' }] },
  {
    label: '일정 · 작업',
    items: [
      { href: '/admin/schedule', label: '스케줄', icon: 'schedule', tint: '#E3F2FF' },
      { href: '/admin/projects', label: '프로젝트', icon: 'projects', tint: '#FFF4D9' },
      { href: '/admin/collab', label: '협업', icon: 'collab', tint: '#E6F7EC' },
    ],
  },
  {
    label: '고객 · 계약',
    items: [
      { href: '/admin/clients', label: '계정', icon: 'accounts', tint: '#FFF0DC' },
      { href: '/admin/quotes', label: '견적함', icon: 'quotes', tint: '#E1F6F5' },
      { href: '/admin/contracts', label: '계약서', icon: 'contracts', tint: '#F0EBFF' },
    ],
  },
  {
    label: '도구',
    items: [
      { href: '/admin/phrases', label: '자주쓰는말', icon: 'phrases', tint: '#E4F5FF' },
      { href: '/admin/settings', label: '설정', icon: 'settings', tint: '#EFF1F5' },
    ],
  },
]

function Nav({ pathname, collab }: { pathname: string; collab: boolean }) {
  const wrap = useRef<HTMLElement>(null)
  const active = NAV.flatMap(s => s.items).find(i => (i.href === '/admin' ? pathname === i.href : pathname.startsWith(i.href)))?.href
  const [pill, setPill] = useState<number | null>(null)
  // 고른 줄 바탕 — 줄 사이를 스르르
  useLayoutEffect(() => {
    const nav = wrap.current
    if (!nav) return
    const put = () => setPill(nav.querySelector<HTMLElement>('.on')?.offsetTop ?? null)
    put()
    const ro = new ResizeObserver(put)
    ro.observe(nav)
    return () => ro.disconnect()
  }, [active])

  return (
    <nav ref={wrap} className="ad-nav" aria-label="메뉴">
      {pill !== null && <span className="ad-nav-pill" aria-hidden style={{ transform: `translateY(${pill}px)` }} />}
      {NAV.map(section => (
        <div key={section.label} className="ad-nav-sec">
          {section.label && <p className="ad-nav-label">{section.label}</p>}
          {section.items.filter(i => collab || i.icon !== 'collab').map(i => (
            <Link key={i.href} href={i.href} className={`ad-nav-item ${i.href === active ? 'on' : ''}`} aria-current={i.href === active ? 'page' : undefined}>
              <i style={{ background: i.tint }}>
                <img src={`/images/admin-menu/${i.icon}.svg`} alt="" width={18} height={18} />
              </i>
              {i.label}
            </Link>
          ))}
        </div>
      ))}
    </nav>
  )
}

export default function Sidebar({ admin, collab, myAvatar, myPosition }: { admin: string; collab: boolean; myAvatar: string | null; myPosition: string | null }) {
  const pathname = usePathname()
  const { users } = usePresence()
  const others = users.filter(u => u.name !== admin)

  // 모바일 서랍. 화면을 옮기면 닫는다.
  const [open, setOpen] = useState(false)
  useEffect(() => setOpen(false), [pathname])

  return (
    <>
      <header className="admin-mobile-bar fixed inset-x-0 top-0 z-30 flex h-14 items-center gap-2 bg-canvas px-3 min-[1000px]:hidden">
        <button onClick={() => setOpen(true)} aria-label="메뉴 열기" aria-expanded={open} className="ad-ib">
          <svg viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" className="size-5" aria-hidden>
            <path d="M3 5.5h14M3 10h14M3 14.5h14" />
          </svg>
        </button>
        <Link href="/admin" className="py-1">
          <Wordmark className="h-4 w-auto text-ink" />
        </Link>
        <Link href="/admin/settings#profile" className="ml-auto">
          <Avatar name={admin} url={myAvatar} size="md" />
        </Link>
      </header>

      {open && <div onClick={() => setOpen(false)} aria-hidden="true" className="fixed inset-0 z-40 bg-black/25 min-[1000px]:hidden" />}

      <aside className={`admin-sidebar ad-side ${open ? 'on' : ''}`}>
        <div className="ad-side-top">
          <Link href="/admin" aria-label="대시보드">
            <Wordmark className="h-[18px] w-auto text-ink" />
          </Link>
          <button onClick={() => setOpen(false)} aria-label="메뉴 닫기" className="ad-ib min-[1000px]:!hidden">
            <Icon name="x" className="size-4" />
          </button>
        </div>

        <div className="ad-side-scroll">
          <Nav pathname={pathname} collab={collab} />
        </div>

        <div className="ad-side-foot">
          {others.map(u => (
            <div key={u.name} className="ad-foot-item" title={u.online ? undefined : lastSeenTitle(u.seconds_ago)}>
              <Avatar name={u.name} url={u.avatar_url} size="sm" online={u.online} />
              <span className="min-w-0 flex-1 truncate text-[13px]">{u.name}</span>
              <span className={`shrink-0 text-[11.5px] ${u.typing ? 'text-brand' : 'text-ink-muted'}`}>
                {u.typing ? '입력 중…' : u.online ? '접속 중' : lastSeenLabel(u.seconds_ago)}
              </span>
            </div>
          ))}
          <div className="flex items-center gap-1">
            <Link href="/admin/settings#profile" className="ad-foot-item min-w-0 flex-1">
              <Avatar name={admin} url={myAvatar} size="sm" />
              <span className="min-w-0 flex-1 truncate">
                {admin}
                {myPosition && <span className="ml-1.5 text-[12px] font-normal text-ink-muted">{myPosition}</span>}
              </span>
            </Link>
            <form action={logout}>
              <button type="submit" aria-label="로그아웃" title="로그아웃" className="ad-ib">
                <Icon name="exit" className="size-4" />
              </button>
            </form>
          </div>
        </div>
      </aside>
    </>
  )
}
