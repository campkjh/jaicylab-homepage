'use client'

import { useRef, useState } from 'react'
import { useRouter } from 'next/navigation'
import { toast } from 'sonner'
import AiDock from './AiDock'
import { api, copyText, Detail, F, useAutosave } from './desk'
import { Input, Textarea } from './ui'
import type { TalkNote } from '@/lib/types'

type Text = { name: string; who: string; summary: string; todo: string }

/** 카톡 칸 — 내보낸 파일·붙여 넣은 대화·캡처를 AI 가 읽어 카드로 만든다 */
export function TalkDock({ onMade }: { onMade: (id: number) => void }) {
  const router = useRouter()
  return (
    <AiDock
      label="카톡 대화 정리하기"
      placeholder="카톡 대화를 붙여 넣거나 내보낸 파일을 넣으세요"
      docs
      onSend={async ({ text, images, doc }) => {
        const body = doc ? { text: doc.text, note: text, file: doc.name, cut: doc.cut, images } : { text, images }
        const r = await api<{ id: number; name: string; before: Text | null }>('POST', 'talks', body)
        router.refresh()
        onMade(r.id)
        const undo = async () => {
          try {
            await (r.before ? api('PATCH', `talks/${r.id}`, r.before) : api('DELETE', `talks/${r.id}`))
            router.refresh()
          } catch (e) {
            toast.error((e as Error).message)
          }
        }
        toast.success(r.before ? `${r.name} 카드에 이어 썼어요` : `${r.name} 대화를 정리했어요`, { duration: 9000, action: { label: '되돌리기', onClick: () => void undo() } })
      }}
    />
  )
}

export function TalkCards({ talks, now, onOpen }: { talks: TalkNote[]; now: number | null; onOpen: (id: number) => void }) {
  return (
    <ul className="ad-people talks">
      {talks.map((t, i) => (
        <li key={t.id} onClick={() => onOpen(t.id)} data-on={t.id === now ? '' : undefined} style={{ '--r': Math.min(i, 14) } as React.CSSProperties}>
          <div className="ad-person">
            <span className="ad-face" aria-hidden>{t.name.slice(0, 1)}</span>
            <div className="min-w-0 flex-1">
              <button type="button" onClick={e => { e.stopPropagation(); onOpen(t.id) }} className="ad-person-n"><b>{t.name}</b></button>
              <span className="ad-person-f">{t.span || t.updated}</span>
            </div>
          </div>
          {t.who && <p className="ad-talk-who">{t.who}</p>}
          {t.summary && <p className="ad-talk-sum">{t.summary}</p>}
        </li>
      ))}
    </ul>
  )
}

/** 카드 상세 — AI 가 잘못 짚은 곳은 그 자리에서 고친다(누르는 대로 저장) */
export function TalkDetail({ talk, onClose }: { talk: TalkNote; onClose: () => void }) {
  const router = useRouter()
  const [v, setV] = useState<Text>({ name: talk.name, who: talk.who ?? '', summary: talk.summary ?? '', todo: talk.todo ?? '' })
  const changed = useRef<Partial<Text>>({})
  const { touch, note } = useAutosave(async () => {
    const body = changed.current
    changed.current = {}
    await api('PATCH', `talks/${talk.id}`, body)
    router.refresh()
  })
  const set = (patch: Partial<Text>) => {
    setV(x => ({ ...x, ...patch }))
    Object.assign(changed.current, patch)
    touch()
  }
  const remove = async () => {
    if (!window.confirm(`${talk.name} 카드를 지울까요? 되돌릴 수 없어요.`)) return
    try {
      await api('DELETE', `talks/${talk.id}`)
      onClose()
      router.refresh()
    } catch (e) {
      toast.error((e as Error).message)
    }
  }
  const all = [v.name, v.who, v.summary, v.todo && `남은 일\n${v.todo}`].filter(Boolean).join('\n\n')
  return (
    <Detail title="카톡" note={note} onClose={onClose} onDelete={() => void remove()} foot={<button type="button" onClick={() => void copyText(all)}>복사</button>}>
      <div className="ad-form">
        <F label="이름"><Input value={v.name} onChange={e => set({ name: e.target.value })} autoComplete="off" /></F>
        {talk.span && <p className="ad-talk-span">{talk.span}</p>}
        <F label="어떤 사람"><Textarea rows={4} className="[field-sizing:content]" value={v.who} onChange={e => set({ who: e.target.value })} /></F>
        <F label="오간 이야기"><Textarea rows={6} className="[field-sizing:content]" value={v.summary} onChange={e => set({ summary: e.target.value })} /></F>
        <F label="남은 일"><Textarea rows={2} className="[field-sizing:content]" value={v.todo} onChange={e => set({ todo: e.target.value })} /></F>
      </div>
    </Detail>
  )
}
