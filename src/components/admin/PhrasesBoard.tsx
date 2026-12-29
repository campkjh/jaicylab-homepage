'use client'

import { useState } from 'react'
import { useRouter } from 'next/navigation'
import { toast } from 'sonner'
import PageHead from './PageHead'
import { TalkCards, TalkDetail, TalkDock } from './TalkCards'
import { api, copyText, Detail, F, Search, Split, useAutosave } from './desk'
import { Button, EmptyState, Input, Textarea } from './ui'
import type { QuickPhrase, TalkNote } from '@/lib/types'

function PhraseDetail({ phrase, onClose, onMade }: { phrase: QuickPhrase | null; onClose: () => void; onMade: (id: number) => void }) {
  const router = useRouter()
  const [v, setV] = useState({ label: phrase?.label ?? '', body: phrase?.body ?? '' })
  const { touch, note } = useAutosave(async () => {
    if (!v.body.trim()) return
    await api('PATCH', `phrases/${phrase!.id}`, v)
    router.refresh()
  })
  const set = (patch: Partial<typeof v>) => {
    setV(x => ({ ...x, ...patch }))
    if (phrase) touch()
  }
  const make = async () => {
    try {
      onMade((await api<{ id: number }>('POST', 'phrases', v)).id)
      router.refresh()
    } catch (e) {
      toast.error((e as Error).message)
    }
  }
  const remove = async () => {
    if (!window.confirm('이 문구를 지울까요? 되돌릴 수 없어요.')) return
    await api('DELETE', `phrases/${phrase!.id}`)
    onClose()
    router.refresh()
  }
  return (
    <Detail
      title={phrase ? '문구' : '새 문구'}
      note={note}
      onClose={onClose}
      onDelete={phrase ? () => void remove() : undefined}
      foot={
        phrase ? (
          <button type="button" onClick={() => void copyText(v.body)}>복사</button>
        ) : (
          <button type="button" onClick={() => void make()} disabled={!v.body.trim()} >추가</button>
        )
      }
    >
      <div className="ad-form">
        <F label="제목"><Input value={v.label} autoFocus={!phrase} onChange={e => set({ label: e.target.value })} /></F>
        <F label="내용"><Textarea rows={14} value={v.body} onChange={e => set({ body: e.target.value })} /></F>
      </div>
    </Detail>
  )
}

export default function PhrasesBoard({ phrases, talks }: { phrases: QuickPhrase[]; talks: TalkNote[] }) {
  const [tab, setTab] = useState('phrases')
  const [open, setOpen] = useState<number | 'new' | null>(null)
  const [talkId, setTalkId] = useState<number | null>(null)
  const [q, setQ] = useState('')
  const word = q.trim().toLowerCase()
  const shown = phrases.filter(p => !word || [p.label, p.body].some(t => t?.toLowerCase().includes(word)))
  const picked = phrases.find(p => p.id === open)
  const met = talks.filter(t => !word || [t.name, t.who, t.summary, t.todo].some(x => x?.toLowerCase().includes(word)))
  const talk = talks.find(t => t.id === talkId)
  const goto = (id: string) => { setTab(id); setOpen(null); setTalkId(null) }

  return (
    <>
      <PageHead title="자주쓰는말" tabs={[{ id: 'phrases', label: '문구' }, { id: 'talks', label: '카톡' }]} now={tab} onTab={goto}>
        <Button onClick={() => { goto('phrases'); setOpen('new') }}>새 문구</Button>
      </PageHead>
      <Split detail={talk ? <TalkDetail key={`t${talk.id}`} talk={talk} onClose={() => setTalkId(null)} /> : picked || open === 'new' ? <PhraseDetail key={picked?.id ?? 'new'} phrase={picked ?? null} onClose={() => setOpen(null)} onMade={setOpen} /> : null}>
        <div className="ad-count">
          <b>{tab === 'talks' ? met.length : shown.length}</b>개
          <div className="w-[260px] max-w-[60%]"><Search value={q} onChange={setQ} placeholder="찾기" /></div>
        </div>
        {tab === 'talks' ? (
          met.length ? <TalkCards talks={met} now={talkId} onOpen={setTalkId} /> : <EmptyState>정리한 대화가 없어요</EmptyState>
        ) : shown.length === 0 ? (
          <EmptyState>문구가 없어요</EmptyState>
        ) : (
          <table className="ad-table">
            <thead><tr><th style={{ width: '24%' }}>제목</th><th>내용</th><th style={{ width: 84 }} aria-label="복사" /></tr></thead>
            <tbody>
              {shown.map((p, i) => (
                <tr key={p.id} onClick={() => setOpen(p.id)} data-on={p.id === open ? '' : undefined} style={{ '--r': Math.min(i, 14) } as React.CSSProperties}>
                  <td><span className="ad-c1 b">{p.label || '제목 없음'}</span></td>
                  <td><span className="ad-c2 two !text-[13.5px]">{p.body}</span></td>
                  <td className="r"><button type="button" onClick={e => { e.stopPropagation(); void copyText(p.body) }} className="glass-btn">복사</button></td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
        <TalkDock onMade={id => { goto('talks'); setQ(''); setTalkId(id) }} />
      </Split>
    </>
  )
}
