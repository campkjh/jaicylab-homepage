'use client'

import { useEffect, useLayoutEffect, useRef, useState } from 'react'

export type HeadTab = { id: string; label: string; count?: number }

/** 판 머리 — 제목 20/700 + 글자만 있는 칸 + 고른 칸 밑줄 2 */
export default function PageHead({
  title,
  tabs,
  now,
  onTab,
  children,
}: {
  title: React.ReactNode
  tabs?: HeadTab[]
  now?: string
  onTab?: (id: string) => void
  /** 오른쪽 단추 */
  children?: React.ReactNode
}) {
  const row = useRef<HTMLDivElement>(null)
  const [line, setLine] = useState<{ x: number; w: number } | null>(null)

  const place = () => {
    const el = row.current?.querySelector<HTMLElement>('[aria-current="true"]')
    setLine(el ? { x: el.offsetLeft, w: el.offsetWidth } : null)
    return el
  }
  useLayoutEffect(() => {
    const el = place()
    const box = row.current
    if (el && box) box.scrollTo({ left: el.offsetLeft - (box.clientWidth - el.offsetWidth) / 2, behavior: 'smooth' })
  }, [now, tabs?.length])
  useEffect(() => {
    if (!row.current) return
    const ro = new ResizeObserver(() => place())
    ro.observe(row.current)
    return () => ro.disconnect()
  }, [])

  return (
    <header className="ad-head">
      <h1 className="ad-title">{title}</h1>
      {tabs && (
        <div ref={row} className="ad-tabs">
          {tabs.map(t => (
            <button key={t.id} type="button" onClick={() => onTab?.(t.id)} aria-current={t.id === now} data-label={t.label} className="ad-tab">
              {t.label}
            </button>
          ))}
          {line && <span className="ad-tab-line" style={{ width: line.w, transform: `translateX(${line.x}px)` }} />}
        </div>
      )}
      {children && <div className="ad-acts">{children}</div>}
    </header>
  )
}
