/* eslint-disable @next/next/no-img-element */
'use client'

import { useEffect, useRef, useState } from 'react'
import { toast } from 'sonner'
import { EMOJIS } from '@/lib/emoji'
import { Button, Input } from './ui'

/** 계정 폴더 · 프로젝트의 동그라미 — 사진 · 이모지 · 없으면 이름 첫 글자 */
export default function Mark({ name, icon, className = '' }: { name: string; icon: string | null | undefined; className?: string }) {
  const photo = icon?.startsWith('http')
  return (
    <span className={`ad-ava ${icon && !photo ? 'emoji' : ''} ${className}`} aria-hidden>
      {photo ? <img src={icon!} alt="" /> : icon || name.trim().slice(0, 1)}
    </span>
  )
}

/** 사진을 256 정사각으로 줄여 올리고 주소를 받는다 */
async function upload(file: File): Promise<string> {
  const img = await createImageBitmap(file).catch(() => { throw new Error('이 사진은 열 수 없어요.') })
  const side = Math.min(img.width, img.height), out = Math.min(256, side)
  const canvas = Object.assign(document.createElement('canvas'), { width: out, height: out })
  const ctx = canvas.getContext('2d')!
  ctx.imageSmoothingQuality = 'high'
  ctx.drawImage(img, (img.width - side) / 2, (img.height - side) / 2, side, side, 0, 0, out, out)
  const blob = await new Promise<Blob | null>(done => canvas.toBlob(done, 'image/png'))
  if (!blob) throw new Error('이 사진은 열 수 없어요.')
  const fd = new FormData()
  fd.append('file', new File([blob], 'icon.png', { type: 'image/png' }))
  fd.append('folder', 'avatar')
  const res = await fetch('/api/admin/upload', { method: 'POST', body: fd })
  const json = (await res.json().catch(() => ({}))) as { url?: string; error?: string }
  if (!res.ok || !json.url) throw new Error(json.error ?? '올리지 못했어요.')
  return json.url
}

/** 동그라미를 누르면 고르는 판이 열린다. children = 오른쪽 이름 칸 */
export function MarkPicker({ name, icon, onPick, children }: { name: string; icon: string | null; onPick: (icon: string | null) => void; children: React.ReactNode }) {
  const [open, setOpen] = useState(false)
  const [busy, setBusy] = useState(false)
  const box = useRef<HTMLDivElement>(null)
  const file = useRef<HTMLInputElement>(null)
  useEffect(() => {
    if (!open) return
    const away = (e: PointerEvent) => !box.current?.contains(e.target as Node) && setOpen(false)
    // 판만 닫고 상세는 남긴다
    const key = (e: KeyboardEvent) => {
      if (e.key !== 'Escape') return
      e.stopPropagation()
      setOpen(false)
    }
    document.addEventListener('pointerdown', away)
    window.addEventListener('keydown', key, true)
    return () => {
      document.removeEventListener('pointerdown', away)
      window.removeEventListener('keydown', key, true)
    }
  }, [open])

  const pick = (v: string | null) => {
    onPick(v)
    setOpen(false)
  }
  const photo = async (f: File) => {
    setBusy(true)
    try {
      pick(await upload(f))
    } catch (e) {
      toast.error((e as Error).message)
    } finally {
      setBusy(false)
    }
  }

  return (
    <div ref={box} className="ad-mark">
      <div className="ad-mark-row">
        <button type="button" onClick={() => setOpen(!open)} aria-label="아이콘 바꾸기" aria-expanded={open} className="ad-mark-now"><Mark name={name || '?'} icon={icon} className="lg" /></button>
        <div className="min-w-0 flex-1">{children}</div>
      </div>
      {open && (
        <div className="ad-mark-pop" role="dialog" aria-label="아이콘 고르기">
          <div className="flex gap-2">
            {/* 키보드의 이모지 창(⌃⌘스페이스 · 윈도우키+.)으로 친 것도 받는다 */}
            <Input value="" onChange={e => e.target.value.trim() && pick(e.target.value.trim())} placeholder="이모지" aria-label="이모지" className="!w-auto min-w-0 flex-1" />
            <Button type="button" disabled={busy} onClick={() => file.current?.click()} className="!h-11">{busy ? '올리는 중' : '사진'}</Button>
            {icon && <Button type="button" variant="danger" onClick={() => pick(null)} className="!h-11">지우기</Button>}
          </div>
          <div className="ad-emojis">
            {EMOJIS.map(e => <button key={e} type="button" onClick={() => pick(e)} aria-pressed={e === icon}>{e}</button>)}
          </div>
          <input ref={file} type="file" accept="image/*" hidden onChange={e => { const f = e.target.files?.[0]; if (f) void photo(f); e.target.value = '' }} />
        </div>
      )}
    </div>
  )
}
