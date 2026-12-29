'use client'

/* eslint-disable @next/next/no-img-element */

import { useEffect, useRef, useState } from 'react'
import { useRouter } from 'next/navigation'
import { toast } from 'sonner'
import Icon from './Icon'

type Shot = { key: string; url: string; data: string }
export type Sorted = { added: { id: number; client_id: number; folder: string }[]; made: number[] }

const MAX = 6

/** 긴 쪽 1600 으로 줄여 JPEG 로 — 캡처 글자가 읽히는 크기 */
async function shrink(file: File): Promise<Shot> {
  const bitmap = await createImageBitmap(file)
  const scale = Math.min(1, 1600 / Math.max(bitmap.width, bitmap.height))
  const canvas = document.createElement('canvas')
  canvas.width = Math.round(bitmap.width * scale)
  canvas.height = Math.round(bitmap.height * scale)
  canvas.getContext('2d')!.drawImage(bitmap, 0, 0, canvas.width, canvas.height)
  const url = canvas.toDataURL('image/jpeg', 0.86)
  return { key: crypto.randomUUID(), url, data: url.slice(url.indexOf(',') + 1) }
}

async function call<T>(path: string, body: unknown): Promise<T> {
  const res = await fetch(`/api/admin/app/accounts/${path}`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) })
  const data = (await res.json().catch(() => ({}))) as T & { error?: string }
  if (!res.ok) throw new Error(data.error ?? '잠시 후 다시 시도해 주세요.')
  return data
}

/** 계정 화면 아래에 떠 있는 AI 칸 — 대충 적은 글·캡처를 넣으면 폴더와 종류를 나눠 바로 넣는다 */
export default function AccountSorter({ clientId, onSorted }: { clientId: number | null; onSorted: (r: Sorted | null) => void }) {
  const router = useRouter()
  const [text, setText] = useState('')
  const [shots, setShots] = useState<Shot[]>([])
  const [busy, setBusy] = useState(false)
  const [over, setOver] = useState(false)
  const area = useRef<HTMLTextAreaElement>(null)
  const picker = useRef<HTMLInputElement>(null)
  const ready = !busy && Boolean(text.trim() || shots.length)

  useEffect(() => {
    const el = area.current
    if (!el) return
    el.style.height = 'auto'
    el.style.height = `${Math.min(180, el.scrollHeight)}px`
  }, [text])

  const attach = async (files: Iterable<File>) => {
    const images = [...files].filter(f => f.type.startsWith('image/')).slice(0, MAX - shots.length)
    try {
      const next = await Promise.all(images.map(shrink))
      setShots(v => [...v, ...next].slice(0, MAX))
    } catch {
      toast.error('이 사진은 열 수 없어요.')
    }
  }

  const undo = async (r: Sorted) => {
    try {
      await call('unsort', { ids: r.added.map(x => x.id), made: r.made })
      onSorted(null)
      router.refresh()
    } catch (e) {
      toast.error((e as Error).message)
    }
  }

  const send = async () => {
    if (!ready) return
    setBusy(true)
    try {
      const r = await call<Sorted>('sort', { text, images: shots.map(s => ({ media_type: 'image/jpeg', data: s.data })), client_id: clientId })
      setText('')
      setShots([])
      onSorted(r)
      router.refresh()
      const folders = [...new Set(r.added.map(x => x.folder))]
      toast.success(`${folders.join(' · ')}에 ${r.added.length}개 넣었어요`, { duration: 9000, action: { label: '되돌리기', onClick: () => void undo(r) } })
    } catch (e) {
      toast.error((e as Error).message)
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="ai-dock">
      <div
        onDragOver={e => { e.preventDefault(); setOver(true) }}
        onDragLeave={() => setOver(false)}
        onDrop={e => { e.preventDefault(); setOver(false); void attach(e.dataTransfer.files) }}
        className={`glass-input ai-bar ${over ? 'over' : ''} ${busy ? 'busy' : ''}`}
      >
        {shots.length > 0 && (
          <ul className="flex gap-2 overflow-x-auto px-1.5 pt-1.5 pb-2">
            {shots.map(s => (
              <li key={s.key} className="relative shrink-0">
                <img src={s.url} alt="" className="h-16 rounded-xl object-cover" />
                <button type="button" onClick={() => setShots(v => v.filter(x => x.key !== s.key))} aria-label="사진 빼기" className="absolute top-1 right-1 flex size-5 items-center justify-center rounded-full bg-black/50 text-white">
                  <Icon name="x" className="size-3" />
                </button>
              </li>
            ))}
          </ul>
        )}
        <div className="flex items-end gap-1.5">
          <button type="button" onClick={() => picker.current?.click()} aria-label="사진 넣기" className="my-[5px] flex size-8 shrink-0 items-center justify-center rounded-[9px] text-ink transition hover:bg-hover">
            <Icon name="plus" className="size-5" />
          </button>
          <textarea
            ref={area}
            rows={1}
            value={text}
            disabled={busy}
            onChange={e => setText(e.target.value)}
            onPaste={e => { if (e.clipboardData.files.length) { e.preventDefault(); void attach(e.clipboardData.files) } }}
            onKeyDown={e => { if (e.key === 'Enter' && !e.shiftKey && !e.nativeEvent.isComposing) { e.preventDefault(); void send() } }}
            placeholder="아이디·비밀번호를 대충 붙여 넣으세요"
            aria-label="AI로 계정 넣기"
            autoComplete="off"
            className="min-h-[42px] min-w-0 flex-1 resize-none bg-transparent py-[11px] text-[15px] leading-5 text-ink outline-none placeholder:text-ink-muted"
          />
          <button type="button" onClick={() => void send()} disabled={!ready} aria-label="넣기" className="ai-send">
            {busy ? (
              <Icon name="refresh" className="size-5 animate-spin" />
            ) : (
              <svg viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" className="size-5" aria-hidden>
                <path d="M10 16V4.5M5 9.2 10 4.2l5 5" />
              </svg>
            )}
          </button>
        </div>
        <input ref={picker} type="file" accept="image/*" multiple hidden onChange={e => { if (e.target.files) void attach(e.target.files); e.target.value = '' }} />
      </div>
    </div>
  )
}
