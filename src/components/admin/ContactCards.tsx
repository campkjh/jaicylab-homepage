'use client'

import { useRef, useState } from 'react'
import { useRouter } from 'next/navigation'
import { toast } from 'sonner'
import Mark from './Mark'
import { api, Copy, copyText, Detail, F, useAutosave } from './desk'
import { Input, Select, Textarea } from './ui'
import type { ClientContact } from '@/lib/types'

export type Person = ClientContact & { folder: string; icon: string | null }
type Folder = { id: number; name: string }

export const personName = (c: ClientContact) => c.name || c.phone || c.email || '이름 없음'
const call = (phone: string) => `tel:${phone.replace(/[^\d+]/g, '')}`

/** 연락처 카드 — 계정 표와 달리 사람 한 명이 카드 한 장. 전화·메일은 그 자리에서 */
export function ContactCards({ people, now, fresh, onOpen }: { people: Person[]; now: number | null; fresh: Set<number>; onOpen: (id: number) => void }) {
  return (
    <ul className="ad-people">
      {people.map((c, i) => (
        <li key={c.id} onClick={() => onOpen(c.id)} data-on={c.id === now ? '' : undefined} data-new={fresh.has(c.id) ? '' : undefined} style={{ '--r': Math.min(i, 14) } as React.CSSProperties}>
          <div className="ad-person">
            <span className="ad-face" aria-hidden>{personName(c).slice(0, 1)}</span>
            <div className="min-w-0 flex-1">
              <button type="button" onClick={e => { e.stopPropagation(); onOpen(c.id) }} className="ad-person-n"><b>{personName(c)}</b>{c.role && <span>{c.role}</span>}</button>
              <span className="ad-person-f"><Mark name={c.folder} icon={c.icon} className="xs" />{c.folder}</span>
            </div>
            {c.phone && (
              <a href={call(c.phone)} onClick={e => e.stopPropagation()} aria-label={`${personName(c)} 전화 걸기`} title="전화 걸기" className="glass-btn ad-round">
                <svg viewBox="0 0 20 20" width="16" height="16" fill="currentColor" aria-hidden><path d="M6.6 2.6c.5-.2 1.1 0 1.4.5l1.3 2.3c.3.5.2 1.1-.2 1.5L8 8c.8 1.7 2.2 3.1 4 4l1-1.1c.4-.4 1-.5 1.5-.2l2.4 1.3c.5.3.7.9.5 1.4l-.7 2c-.3.9-1.2 1.4-2.1 1.3C8 15.9 4 12 3.3 5.4c-.1-.9.4-1.8 1.3-2.1z" /></svg>
              </a>
            )}
            {c.email && (
              <a href={`mailto:${c.email}`} onClick={e => e.stopPropagation()} aria-label={`${personName(c)} 메일 쓰기`} title="메일 쓰기" className="glass-btn ad-round">
                <svg viewBox="0 0 20 20" width="16" height="16" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinejoin="round" aria-hidden><rect x="2.8" y="4.4" width="14.4" height="11.2" rx="2.6" /><path d="m3.6 6 6.4 5 6.4-5" /></svg>
              </a>
            )}
          </div>
          {c.phone && <Copy className="ad-num">{c.phone}</Copy>}
          {c.email && <Copy className="ad-mail">{c.email}</Copy>}
          {c.memo && <p className="ad-c2 two">{c.memo}</p>}
        </li>
      ))}
    </ul>
  )
}

/** 연락처 상세 — 고치는 대로 저장된다. contact 가 없으면 새 연락처. */
export function ContactDetail({ contact, folder, folders, onClose }: { contact: Person | null; folder: number | null; folders: Folder[]; onClose: () => void }) {
  const router = useRouter()
  const [v, setV] = useState({
    client_id: String(contact?.client_id ?? folder ?? folders[0]?.id ?? ''),
    name: contact?.name ?? '',
    role: contact?.role ?? '',
    phone: contact?.phone ?? '',
    email: contact?.email ?? '',
    memo: contact?.memo ?? '',
  })
  const changed = useRef<Partial<typeof v>>({})
  const { touch, note } = useAutosave(async () => {
    const body = changed.current
    changed.current = {}
    await api('PATCH', `contacts/${contact!.id}`, body)
    router.refresh()
  })
  const set = (patch: Partial<typeof v>) => {
    setV(x => ({ ...x, ...patch }))
    if (!contact) return
    Object.assign(changed.current, patch)
    touch()
  }
  const ready = Boolean(v.client_id && (v.name.trim() || v.phone.trim() || v.email.trim()))
  const make = async () => {
    try {
      await api('POST', `clients/${v.client_id}/contacts`, v)
      onClose()
      router.refresh()
    } catch (e) {
      toast.error((e as Error).message)
    }
  }
  const remove = async () => {
    if (!window.confirm(`${personName(contact!)} 연락처를 지울까요? 되돌릴 수 없어요.`)) return
    try {
      await api('DELETE', `contacts/${contact!.id}`)
      onClose()
      router.refresh()
    } catch (e) {
      toast.error((e as Error).message)
    }
  }
  return (
    <Detail
      title={contact ? '연락처' : '새 연락처'}
      note={note}
      onClose={onClose}
      onDelete={contact ? () => void remove() : undefined}
      foot={
        contact ? (
          <>
            <button type="button" onClick={() => void copyText(v.phone)} disabled={!v.phone}>번호 복사</button>
            <button type="button" onClick={() => { window.location.href = call(v.phone) }} disabled={!v.phone}>전화 걸기</button>
          </>
        ) : (
          <button type="button" onClick={() => void make()} disabled={!ready}>추가</button>
        )
      }
    >
      <form className="ad-form" onSubmit={e => { e.preventDefault(); if (!contact && ready) void make() }}>
        <F label="폴더">
          <Select value={v.client_id} onChange={e => set({ client_id: e.target.value })}>
            {folders.map(c => <option key={c.id} value={c.id}>{c.name}</option>)}
          </Select>
        </F>
        <div className="ad-form two">
          <F label="이름"><Input value={v.name} onChange={e => set({ name: e.target.value })} autoFocus={!contact} autoComplete="off" /></F>
          <F label="직함"><Input value={v.role} onChange={e => set({ role: e.target.value })} autoComplete="off" /></F>
        </div>
        <F label="전화번호"><Input type="tel" value={v.phone} onChange={e => set({ phone: e.target.value })} autoComplete="off" /></F>
        <F label="이메일"><Input type="email" value={v.email} onChange={e => set({ email: e.target.value })} autoComplete="off" /></F>
        <F label="메모"><Textarea rows={4} value={v.memo} onChange={e => set({ memo: e.target.value })} /></F>
        <button type="submit" hidden />
      </form>
    </Detail>
  )
}
