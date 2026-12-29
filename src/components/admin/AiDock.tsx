'use client'

/* eslint-disable @next/next/no-img-element */

import { useEffect, useRef, useState } from 'react'
import { toast } from 'sonner'
import Icon from './Icon'

type Shot = { key: string; url: string; data: string }
/** 글 파일 하나. cut = 너무 길어 앞쪽을 덜어 냄 */
export type Doc = { name: string; text: string; cut: boolean }
export type Sent = { text: string; images: { media_type: string; data: string }[]; doc: Doc | null }

const MAX = 6
/** 서버가 한 번에 받는 크기(4.5MB) 안쪽 */
const ROOM = 4_100_000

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

async function readDoc(file: File): Promise<Doc> {
  const bytes = await file.arrayBuffer()
  let text: string
  try {
    text = new TextDecoder('utf-8', { fatal: true }).decode(bytes)
  } catch {
    text = new TextDecoder('euc-kr').decode(bytes)
  }
  // 보낼 때 크기 = 따옴표·줄바꿈 앞에 \ 가 붙은 JSON
  const size = new Blob([JSON.stringify(text)]).size
  const cut = size > ROOM
  return { name: file.name, text: cut ? `${text.slice(0, 3000)}\n${text.slice(3000 - Math.floor((text.length * ROOM * 0.95) / size))}` : text, cut }
}

/** 화면 아래에 떠 있는 AI 칸 — 글·캡처(docs 면 .txt·.csv 도)를 받아 넘긴다. 잘 끝나면 비운다 */
export default function AiDock({ label, placeholder, docs = false, onSend }: { label: string; placeholder: string; docs?: boolean; onSend: (sent: Sent) => Promise<void> }) {
  const [text, setText] = useState('')
  const [shots, setShots] = useState<Shot[]>([])
  const [doc, setDoc] = useState<Doc | null>(null)
  const [busy, setBusy] = useState(false)
  const [over, setOver] = useState(false)
  const area = useRef<HTMLTextAreaElement>(null)
  const picker = useRef<HTMLInputElement>(null)
  const ready = !busy && Boolean(text.trim() || shots.length || doc)

  useEffect(() => {
    const el = area.current
    if (!el) return
    el.style.height = 'auto'
    el.style.height = `${Math.min(180, el.scrollHeight)}px`
  }, [text])

  const attach = async (files: Iterable<File>) => {
    const all = [...files]
    const images = all.filter(f => f.type.startsWith('image/')).slice(0, MAX - shots.length)
    const paper = docs ? all.find(f => /\.(txt|csv)$/i.test(f.name)) : undefined
    if (!images.length && !paper && all.length) return void toast.error(docs ? '카톡에서 내보낸 .txt · .csv 파일이나 캡처를 넣어 주세요.' : '사진만 넣을 수 있어요.')
    try {
      if (paper) setDoc(await readDoc(paper))
      const next = await Promise.all(images.map(shrink))
      setShots(v => [...v, ...next].slice(0, MAX))
    } catch {
      toast.error('이 파일은 열 수 없어요.')
    }
  }

  const send = async () => {
    if (!ready) return
    setBusy(true)
    try {
      await onSend({ text, images: shots.map(s => ({ media_type: 'image/jpeg', data: s.data })), doc })
      setText('')
      setShots([])
      setDoc(null)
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
        {doc && (
          <div className="ai-doc">
            <Icon name="document" className="size-4" />
            <span>{doc.name}</span>
            <button type="button" onClick={() => setDoc(null)} aria-label="파일 빼기"><Icon name="x" className="size-3" /></button>
          </div>
        )}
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
          <button type="button" onClick={() => picker.current?.click()} aria-label={docs ? '파일 넣기' : '사진 넣기'} className="my-[5px] flex size-8 shrink-0 items-center justify-center rounded-[9px] text-ink transition hover:bg-hover">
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
            placeholder={placeholder}
            aria-label={label}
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
        <input ref={picker} type="file" accept={docs ? 'image/*,.txt,.csv,text/plain,text/csv' : 'image/*'} multiple hidden onChange={e => { if (e.target.files) void attach(e.target.files); e.target.value = '' }} />
      </div>
    </div>
  )
}
