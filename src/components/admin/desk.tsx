'use client'

// 화면 뼈대 — 조절 칸 | 표 | 옆에서 나오는 상세(프리티풀 PC 어드민과 같은 꼴). 모양은 admin.css 의 .ad-*

import { useCallback, useEffect, useRef, useState } from 'react'
import { toast } from 'sonner'
import Icon from './Icon'
import Mark from './Mark'

export function Split({ ctl, wide, detail, children }: { ctl?: React.ReactNode; wide?: boolean; detail?: React.ReactNode; children: React.ReactNode }) {
  // 닫힐 때 내용이 먼저 사라지지 않게 마지막 상세를 들고 있는다
  const [kept, setKept] = useState<React.ReactNode>(null)
  const open = Boolean(detail)
  useEffect(() => {
    if (open) return
    const t = window.setTimeout(() => setKept(null), 420)
    return () => window.clearTimeout(t)
  }, [open])
  useEffect(() => {
    if (detail) setKept(detail)
  }, [detail])

  return (
    <div className="ad-body" data-detail={open ? '' : undefined}>
      {ctl && <div className={`ad-ctl ${wide ? 'wide' : ''}`}>{ctl}</div>}
      <div className="ad-right">
        <div className="ad-view">{children}</div>
      </div>
      <aside className={`ad-detail ${open ? 'on' : ''}`} aria-hidden={!open}>
        {detail ?? kept}
      </aside>
    </div>
  )
}

export function Detail({ title, onClose, onDelete, note, foot, children }: { title: string; onClose: () => void; onDelete?: () => void; note?: React.ReactNode; foot?: React.ReactNode; children: React.ReactNode }) {
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => e.key === 'Escape' && onClose()
    document.addEventListener('keydown', onKey)
    return () => document.removeEventListener('keydown', onKey)
  }, [onClose])
  return (
    <>
      <header className="ad-detail-head">
        <h2>{title}</h2>
        {note && <span className="mr-1 text-[12px] text-ink-muted">{note}</span>}
        {onDelete && (
          <button type="button" onClick={onDelete} aria-label="지우기" title="지우기" className="ad-ib">
            <Icon name="bin" className="size-4" />
          </button>
        )}
        <button type="button" onClick={onClose} aria-label="닫기" className="ad-ib">
          <Icon name="x" className="size-4" />
        </button>
      </header>
      <div className="ad-detail-body">{children}</div>
      {foot && <div className="ad-detail-foot"><div className="ad-foot">{foot}</div></div>}
    </>
  )
}

export function Grp({ title, more, children }: { title: string; more?: React.ReactNode; children: React.ReactNode }) {
  return (
    <section className="ad-grp">
      <h3 className="ad-grp-t">{title}{more}</h3>
      {children}
    </section>
  )
}

export function Rows<T extends string>({ items, now, onPick }: { items: { id: T; label: string; count?: number; icon?: string | null }[]; now: T; onPick: (id: T) => void }) {
  return (
    <div className="ad-rows">
      {items.map(i => (
        <button key={i.id} type="button" onClick={() => onPick(i.id)} aria-pressed={now === i.id} className={`ad-row ${now === i.id ? 'on' : ''}`}>
          <svg viewBox="0 0 16 16" width="14" height="14" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
            <path d="m3.2 8.4 3 3 6.6-6.8" />
          </svg>
          {i.icon !== undefined && <Mark name={i.label} icon={i.icon} className="sm" />}
          <span>{i.label}</span>
          {i.count !== undefined && <em>{i.count}</em>}
        </button>
      ))}
    </div>
  )
}

export function Search({ value, onChange, placeholder }: { value: string; onChange: (v: string) => void; placeholder: string }) {
  return (
    <div className="ad-search">
      <svg viewBox="0 0 16 16" width="16" height="16" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" aria-hidden>
        <circle cx="7" cy="7" r="4.6" />
        <path d="m10.6 10.6 3 3" />
      </svg>
      <input type="search" value={value} onChange={e => onChange(e.target.value)} placeholder={placeholder} aria-label={placeholder} autoComplete="off" className="glass-input" />
    </div>
  )
}

export function Info({ rows }: { rows: [string, React.ReactNode][] }) {
  return (
    <dl className="ad-info">
      {rows.filter(([, v]) => v !== null && v !== undefined && v !== '').map(([k, v]) => (
        <div key={k}><dt>{k}</dt><dd>{v}</dd></div>
      ))}
    </dl>
  )
}

export function F({ label, children }: { label: string; children: React.ReactNode }) {
  return <label className="ad-f"><span>{label}</span>{children}</label>
}

export async function copyText(text: string) {
  try {
    await navigator.clipboard.writeText(text)
  } catch {
    // 클립보드 권한이 없는 환경 폴백
    const ta = document.createElement('textarea')
    ta.value = text
    document.body.appendChild(ta)
    ta.select()
    document.execCommand('copy')
    ta.remove()
  }
  toast.success('복사했어요')
}

/** 누르면 복사되는 값 — 표 안에서는 줄이 같이 눌리지 않게 막는다 */
export function Copy({ children, className = '' }: { children: string | null; className?: string }) {
  if (!children) return <span className="text-ink-muted">—</span>
  return (
    <button type="button" title="복사" onClick={e => { e.stopPropagation(); void copyText(children) }} className={`ad-copy ${className}`}>
      <span>{children}</span>
      <Icon name="copy" />
    </button>
  )
}

/** 멈추면 저장. 닫거나 다른 줄로 옮길 때 남은 것도 저장한다. */
export function useAutosave(save: () => Promise<unknown>, ms = 700) {
  const [state, setState] = useState<'idle' | 'saving' | 'saved'>('idle')
  const saveRef = useRef(save)
  saveRef.current = save
  const timer = useRef<number | null>(null)
  const run = useCallback(async () => {
    if (timer.current === null) return
    window.clearTimeout(timer.current)
    timer.current = null
    setState('saving')
    try {
      await saveRef.current()
      setState('saved')
    } catch (e) {
      setState('idle')
      toast.error((e as Error).message || '저장하지 못했어요.')
    }
  }, [])
  const touch = useCallback(() => {
    if (timer.current !== null) window.clearTimeout(timer.current)
    timer.current = window.setTimeout(() => void run(), ms)
  }, [run, ms])
  useEffect(() => () => void run(), [run])
  return { touch, note: state === 'saving' ? '저장 중…' : state === 'saved' ? '저장됨' : null }
}

/** 어드민 API(/api/admin/app/…) */
export async function api<T = unknown>(method: string, path: string, body?: unknown): Promise<T> {
  const res = await fetch(`/api/admin/app/${path}`, { method, headers: { 'content-type': 'application/json' }, body: body === undefined ? undefined : JSON.stringify(body) })
  const data = (await res.json().catch(() => ({}))) as T & { error?: string }
  if (!res.ok) throw new Error(data.error ?? '잠시 후 다시 시도해 주세요.')
  return data
}
