'use client'

import { useRouter } from 'next/navigation'
import { toast } from 'sonner'
import AiDock from './AiDock'
import { api } from './desk'

type Put = { id: number; client_id: number; folder: string }
export type Sorted = { added: Put[]; contacts: Put[]; filled: Put[]; made: number[]; say: string }

/** 계정 화면 AI 칸 — 대충 적은 글·캡처를 넣으면 폴더와 종류를 나눠 바로 넣는다 */
export default function AccountSorter({ clientId, onSorted }: { clientId: number | null; onSorted: (r: Sorted | null) => void }) {
  const router = useRouter()
  const undo = async (r: Sorted) => {
    try {
      await api('POST', 'accounts/unsort', { ids: r.added.map(x => x.id), contacts: r.contacts.map(x => x.id), filled: r.filled.map(x => x.id), made: r.made })
      onSorted(null)
      router.refresh()
    } catch (e) {
      toast.error((e as Error).message)
    }
  }
  return (
    <AiDock
      label="AI로 계정 넣기"
      placeholder="계정·연락처를 대충 붙여 넣으세요"
      docs
      onSend={async ({ text, images, doc }) => {
        const r = await api<Sorted>('POST', 'accounts/sort', { ...(doc ? { text: doc.text, file: doc.name, note: text } : { text }), images, client_id: clientId })
        onSorted(r)
        router.refresh()
        if (!r.added.length && !r.contacts.length && !r.filled.length) return void toast(r.say)
        toast.success(r.say, { duration: 9000, action: { label: '되돌리기', onClick: () => void undo(r) } })
      }}
    />
  )
}
