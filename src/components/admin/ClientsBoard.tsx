'use client'

import { useEffect, useRef, useState } from 'react'
import { useRouter } from 'next/navigation'
import { toast } from 'sonner'
import PageHead from './PageHead'
import Mark, { MarkPicker } from './Mark'
import { ContactCards, ContactDetail } from './ContactCards'
import AccountSorter, { type Sorted } from './AccountSorter'
import { api, Copy, copyText, Detail, F, Grp, Rows, Search, Split, useAutosave } from './desk'
import { Button, EmptyState, Input, Select, Textarea } from './ui'
import { CATEGORY_LABEL, type AccountCategory, type AccountView, type Client, type ClientContact } from '@/lib/types'

export type Account = AccountView & { url: string | null; memo: string | null }
export type ClientWithAccounts = Client & { accounts: Account[]; contacts: ClientContact[] }

type Open = { kind: 'account'; id: number } | { kind: 'folder'; id: number } | { kind: 'new' } | { kind: 'contact'; id: number } | { kind: 'new-contact' } | { kind: 'new-folder' } | null

/** 설정에서 지운 종류라도 이미 쓰고 있으면 선택지에 남긴다 */
function kindOptions(categories: AccountCategory[], current: string) {
  const opts = categories.map(c => ({ key: c.key, label: c.label }))
  if (current && !opts.some(o => o.key === current)) opts.unshift({ key: current, label: CATEGORY_LABEL[current] ?? current })
  return opts
}

/** 계정 상세 — 고치는 대로 저장된다. account 가 없으면 새 계정. */
function AccountDetail({ account, folder, clients, categories, onClose, onMade }: {
  account: Account | null
  folder: number | null
  clients: ClientWithAccounts[]
  categories: AccountCategory[]
  onClose: () => void
  onMade: () => void
}) {
  const router = useRouter()
  const [v, setV] = useState({
    client_id: String(account?.client_id ?? folder ?? clients[0]?.id ?? ''),
    category: account?.category ?? categories[0]?.key ?? 'etc',
    username: account?.username ?? '',
    password: account?.password ?? '',
    url: account?.url ?? '',
    memo: account?.memo ?? '',
  })
  const changed = useRef<Partial<typeof v>>({})
  const { touch, note } = useAutosave(async () => {
    const body = changed.current
    changed.current = {}
    await api('PATCH', `accounts/${account!.id}`, body)
    router.refresh()
  })
  const set = (patch: Partial<typeof v>) => {
    setV(x => ({ ...x, ...patch }))
    if (!account) return
    Object.assign(changed.current, patch)
    touch()
  }
  const make = async () => {
    try {
      await api('POST', `clients/${v.client_id}/accounts`, v)
      onMade()
      router.refresh()
    } catch (e) {
      toast.error((e as Error).message)
    }
  }
  const remove = async () => {
    if (!window.confirm('이 계정을 지울까요? 되돌릴 수 없어요.')) return
    await api('DELETE', `accounts/${account!.id}`)
    onClose()
    router.refresh()
  }

  return (
    <Detail
      title={account ? '계정' : '새 계정'}
      note={note}
      onClose={onClose}
      onDelete={account ? () => void remove() : undefined}
      foot={
        account ? (
          <>
            <button type="button" onClick={() => void copyText(v.username)} disabled={!v.username} className="disabled:opacity-40">아이디 복사</button>
            <button type="button" onClick={() => void copyText(v.password)} disabled={!v.password} >비밀번호 복사</button>
          </>
        ) : (
          <button type="button" onClick={() => void make()} disabled={!v.client_id || !(v.username || v.password)} >추가</button>
        )
      }
    >
      <div className="ad-form">
        <div className="ad-form two">
          <F label="폴더">
            <Select value={v.client_id} onChange={e => set({ client_id: e.target.value })}>
              {clients.map(c => <option key={c.id} value={c.id}>{c.name}</option>)}
            </Select>
          </F>
          <F label="종류">
            <Select value={v.category} onChange={e => set({ category: e.target.value })}>
              {kindOptions(categories, v.category).map(o => <option key={o.key} value={o.key}>{o.label}</option>)}
            </Select>
          </F>
        </div>
        <F label="아이디"><Input value={v.username} onChange={e => set({ username: e.target.value })} autoFocus={!account} autoComplete="off" /></F>
        <F label="비밀번호"><Input value={v.password} onChange={e => set({ password: e.target.value })} autoComplete="off" className="ad-pw" /></F>
        <F label="주소"><Input value={v.url} onChange={e => set({ url: e.target.value })} autoComplete="off" /></F>
        <F label="메모"><Textarea rows={4} value={v.memo} onChange={e => set({ memo: e.target.value })} /></F>
      </div>
    </Detail>
  )
}

function FolderDetail({ client, onClose, onMade }: { client: ClientWithAccounts | null; onClose: () => void; onMade: (id: number) => void }) {
  const router = useRouter()
  const [name, setName] = useState(client?.name ?? '')
  const [icon, setIcon] = useState(client?.icon ?? null)
  const { touch, note } = useAutosave(async () => {
    if (!name.trim()) return
    await api('PATCH', `clients/${client!.id}`, { name })
    router.refresh()
  })
  const make = async () => {
    try {
      const r = await api<{ id: number }>('POST', 'clients', { name, icon })
      onMade(r.id)
      router.refresh()
    } catch (e) {
      toast.error((e as Error).message)
    }
  }
  const paint = async (v: string | null) => {
    const before = icon
    setIcon(v)
    if (!client) return
    try {
      await api('PATCH', `clients/${client.id}`, { icon: v ?? '' })
      router.refresh()
    } catch (e) {
      setIcon(before)
      toast.error((e as Error).message)
    }
  }
  const remove = async () => {
    if (!window.confirm(`${client!.name} 폴더와 안에 든 계정 ${client!.accounts.length}개${client!.contacts.length ? ` · 연락처 ${client!.contacts.length}개` : ''}를 지울까요? 되돌릴 수 없어요.`)) return
    await api('DELETE', `clients/${client!.id}`)
    onClose()
    router.refresh()
  }
  return (
    <Detail
      title={client ? '폴더' : '새 폴더'}
      note={note}
      onClose={onClose}
      onDelete={client ? () => void remove() : undefined}
      foot={!client && <button type="button" onClick={() => void make()} disabled={!name.trim()} >추가</button>}
    >
      <form className="ad-form" onSubmit={e => { e.preventDefault(); if (!client && name.trim()) void make() }}>
        <MarkPicker name={name} icon={icon} onPick={v => void paint(v)}>
          <F label="이름"><Input value={name} autoFocus onChange={e => { setName(e.target.value); if (client) touch() }} /></F>
        </MarkPicker>
      </form>
    </Detail>
  )
}

export default function ClientsBoard({ clients, categories }: { clients: ClientWithAccounts[]; categories: AccountCategory[] }) {
  const [folder, setFolder] = useState('all')
  const [kind, setKind] = useState('all') // 'contacts' = 연락처만
  const [q, setQ] = useState('')
  const [open, setOpen] = useState<Open>(null)
  /** AI 가 방금 넣은 줄 */
  const [fresh, setFresh] = useState<Set<number>>(new Set())
  const [met, setMet] = useState<Set<number>>(new Set())
  const firstFresh = useRef<HTMLTableRowElement>(null)
  const picked = clients.some(c => String(c.id) === folder) ? folder : 'all'

  const all = clients.flatMap(c => c.accounts.map(a => ({ ...a, folder: c.name, icon: c.icon })))
  const used = categories.filter(c => all.some(a => a.category === c.key))
  const word = q.trim().toLowerCase()
  const shown = all.filter(
    a =>
      (picked === 'all' || String(a.client_id) === picked) &&
      (kind === 'all' || a.category === kind) &&
      (!word || [a.folder, a.label, a.username, a.memo, a.url].some(t => t?.toLowerCase().includes(word))),
  )
  const people = clients
    .flatMap(c => c.contacts.map(x => ({ ...x, folder: c.name, icon: c.icon })))
    .filter(x => (picked === 'all' || String(x.client_id) === picked) && (!word || [x.folder, x.name, x.role, x.phone, x.phone?.replace(/\D/g, ''), x.email, x.memo].some(t => t?.toLowerCase().includes(word))))
  const contact = open?.kind === 'contact' ? people.find(x => x.id === open.id) : undefined
  const account = open?.kind === 'account' ? all.find(a => a.id === open.id) : undefined
  const folderOpen = open?.kind === 'folder' ? clients.find(c => c.id === open.id) : undefined

  const newest = shown.find(a => fresh.has(a.id))?.id
  useEffect(() => {
    if (newest) firstFresh.current?.scrollIntoView({ block: 'center', behavior: 'smooth' })
  }, [newest])

  const onSorted = (r: Sorted | null) => {
    setFresh(new Set([...(r?.added ?? []), ...(r?.filled ?? [])].map(x => x.id)))
    setMet(new Set(r?.contacts.map(x => x.id)))
    if (!r) return
    // 새 줄이 보이게
    const folders = [...new Set([...r.added, ...r.contacts, ...r.filled].map(x => String(x.client_id)))]
    setKind('all')
    setQ('')
    if (picked !== 'all' && !folders.includes(picked)) setFolder(folders.length === 1 ? folders[0] : 'all')
  }

  const close = () => setOpen(null)
  const detail =
    account || open?.kind === 'new' ? (
      <AccountDetail key={account?.id ?? 'new'} account={account ?? null} folder={picked === 'all' ? null : Number(picked)} clients={clients} categories={categories} onClose={close} onMade={close} />
    ) : contact || open?.kind === 'new-contact' ? (
      <ContactDetail key={contact ? `c${contact.id}` : 'new-contact'} contact={contact ?? null} folder={picked === 'all' ? null : Number(picked)} folders={clients} onClose={close} />
    ) : folderOpen || open?.kind === 'new-folder' ? (
      <FolderDetail key={folderOpen?.id ?? 'new-folder'} client={folderOpen ?? null} onClose={close} onMade={id => { setFolder(String(id)); close() }} />
    ) : null

  return (
    <>
      <PageHead title="계정" tabs={[{ id: 'all', label: '전체' }, { id: 'contacts', label: '연락처' }, ...used.map(c => ({ id: c.key, label: c.label }))]} now={kind} onTab={setKind}>
        <Button onClick={() => setOpen(clients.length ? { kind: 'new-contact' } : { kind: 'new-folder' })}>새 연락처</Button>
        <Button onClick={() => setOpen(clients.length ? { kind: 'new' } : { kind: 'new-folder' })}>새 계정</Button>
      </PageHead>

      <Split
        detail={detail}
        ctl={
          <>
            <Grp title="찾기"><Search value={q} onChange={setQ} placeholder="폴더 · 아이디 · 이름 · 번호" /></Grp>
            <Grp title="폴더" more={<button type="button" onClick={() => setOpen({ kind: 'new-folder' })}>새 폴더</button>}>
              <Rows
                now={picked}
                onPick={setFolder}
                items={[{ id: 'all', label: '전체', count: all.length }, ...clients.map(c => ({ id: String(c.id), label: c.name, count: c.accounts.length, icon: c.icon }))]}
              />
            </Grp>
          </>
        }
      >
        {kind === 'contacts' && people.length === 0 && <EmptyState>연락처가 없어요</EmptyState>}
        {(kind === 'contacts' || kind === 'all') && people.length > 0 && (
          <section className="ad-contacts">
            <div className="ad-count">연락처&nbsp;<b>{people.length}</b></div>
            <ContactCards people={people} now={contact?.id ?? null} fresh={met} onOpen={id => setOpen({ kind: 'contact', id })} />
          </section>
        )}
        {kind !== 'contacts' && <div className="ad-count">
          계정&nbsp;<b>{shown.length}</b>
          {picked !== 'all' && <Button variant="ghost" onClick={() => setOpen({ kind: 'folder', id: Number(picked) })}>폴더 고치기</Button>}
        </div>}
        {kind === 'contacts' ? null : shown.length === 0 ? (
          <EmptyState>계정이 없어요</EmptyState>
        ) : (
          <table className="ad-table">
            <thead>
              <tr><th style={{ width: '30%' }}>폴더</th><th>아이디</th><th>비밀번호</th><th data-p="3" style={{ width: '22%' }}>메모</th></tr>
            </thead>
            <tbody>
              {shown.map((a, i) => (
                <tr
                  key={a.id}
                  ref={a.id === newest ? firstFresh : undefined}
                  onClick={() => setOpen({ kind: 'account', id: a.id })}
                  data-on={account?.id === a.id ? '' : undefined}
                  data-new={fresh.has(a.id) ? '' : undefined}
                  style={{ '--r': Math.min(i, 14) } as React.CSSProperties}
                >
                  <td>
                    <div className="ad-who">
                      <Mark name={a.folder} icon={a.icon} />
                      <div><span className="ad-c1">{a.folder}</span><span className="ad-c2">{a.label}</span></div>
                    </div>
                  </td>
                  <td><Copy>{a.username}</Copy></td>
                  <td><Copy className="ad-pw">{a.password}</Copy></td>
                  <td data-p="3"><span className="ad-c2 two">{a.memo || a.url}</span></td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
        <AccountSorter clientId={picked === 'all' ? null : Number(picked)} onSorted={onSorted} />
      </Split>
    </>
  )
}
