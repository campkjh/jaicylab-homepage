'use client'

import { useState } from 'react'
import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { EmptyState } from './ui'
import PageHead from './PageHead'
import { Grp, Rows, Search, Split } from './desk'
import { computeAmounts, formatWon, TYPE_LABEL, normType } from '@/lib/contract-template'

export type ContractRow = {
  id: number
  title: string
  gap_company: string | null
  dev_amount: number
  status: string
  kind: string
  contract_type: string | null
  payment_type: string
  contract_date: string | null
  created_at: string
}

const TABS = [
  { id: 'all', label: '전체' },
  { id: 'draft', label: '작성 중' },
  { id: 'signed', label: '체결' },
]
const kindOf = (c: ContractRow) => (c.kind === 'app' ? 'app' : 'homepage')

export default function ContractsList({ rows }: { rows: ContractRow[] }) {
  const router = useRouter()
  const [tab, setTab] = useState('all')
  const [kind, setKind] = useState('all')
  const [q, setQ] = useState('')
  const word = q.trim().toLowerCase()
  const inTab = rows.filter(c => tab === 'all' || (tab === 'signed') === (c.status === 'signed'))
  const shown = inTab.filter(c => (kind === 'all' || kindOf(c) === kind) && (!word || [c.gap_company, c.title].some(t => t?.toLowerCase().includes(word))))

  return (
    <>
      <PageHead title="계약서" tabs={TABS} now={tab} onTab={setTab}>
        <Link href="/admin/contracts/new" className="glass-btn">새 계약서</Link>
      </PageHead>
      <Split
        ctl={
          <>
            <Grp title="찾기"><Search value={q} onChange={setQ} placeholder="고객 · 제목" /></Grp>
            <Grp title="분야">
              <Rows
                now={kind}
                onPick={setKind}
                items={[
                  { id: 'all', label: '전체', count: inTab.length },
                  { id: 'homepage', label: '홈페이지', count: inTab.filter(c => kindOf(c) === 'homepage').length },
                  { id: 'app', label: '앱', count: inTab.filter(c => kindOf(c) === 'app').length },
                ]}
              />
            </Grp>
          </>
        }
      >
        <div className="ad-count"><b>{shown.length}</b>건</div>
        {shown.length === 0 ? (
          <EmptyState>계약서가 없어요</EmptyState>
        ) : (
          <table className="ad-table">
            <thead>
              <tr><th>고객</th><th style={{ width: 84 }}>상태</th><th data-p="3" style={{ width: 160 }}>종류</th><th className="r" style={{ width: 130 }}>금액</th><th data-p="2" className="r" style={{ width: 112 }}>계약일</th></tr>
            </thead>
            <tbody>
              {shown.map((c, i) => (
                <tr key={c.id} onClick={() => router.push(`/admin/contracts/${c.id}`)} style={{ '--r': Math.min(i, 14) } as React.CSSProperties}>
                  <td>
                    <Link href={`/admin/contracts/${c.id}`} onClick={e => e.stopPropagation()} className="ad-c1 b">{c.gap_company || '고객 미지정'}</Link>
                    <span className="ad-c2">{c.title}</span>
                  </td>
                  <td>{c.status === 'signed' ? <span className="ad-tag bg-blue-500/15 text-blue-200">체결</span> : <span className="ad-tag">작성 중</span>}</td>
                  <td data-p="3"><span className="ad-c1">{kindOf(c) === 'app' ? '앱' : '홈페이지'} · {TYPE_LABEL[normType(c.contract_type)]}</span>{c.payment_type === 'installment' && <span className="ad-c2">분할</span>}</td>
                  <td className="r"><span className="ad-c1 b tabular-nums">{formatWon(computeAmounts(c.dev_amount).total)}</span></td>
                  <td data-p="2" className="r whitespace-nowrap tabular-nums">{c.contract_date || c.created_at}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </Split>
    </>
  )
}
