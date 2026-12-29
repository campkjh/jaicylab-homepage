'use client'

import { useState } from 'react'
import { useRouter } from 'next/navigation'
import { toast } from 'sonner'
import PageHead from './PageHead'
import { api, Copy, Detail, Grp, Info, Rows, Search, Split } from './desk'
import { EmptyState } from './ui'
import { type MedinityQuote } from '@/lib/types'

const STATUS: Record<string, { label: string; chip: string }> = {
  new: { label: '신규', chip: 'bg-sky-500/15 text-sky-200' },
  contacted: { label: '연락함', chip: 'bg-amber-500/15 text-amber-200' },
  done: { label: '완료', chip: 'bg-emerald-500/15 text-emerald-200' },
}

// 홈 요청관리 단계(고객이 직접 넘김: 견적문의 → 개발의뢰 → 개발완료)
const REQ_STATUS: Record<string, { label: string; chip: string }> = {
  inquiry: { label: '견적 문의', chip: 'bg-slate-500/20 text-slate-300' },
  requested: { label: '개발 의뢰', chip: 'bg-indigo-500/20 text-indigo-200' },
  done: { label: '개발 완료', chip: 'bg-emerald-500/15 text-emerald-200' },
}

const won = (n: number) => `${n.toLocaleString('ko-KR')}원`
const nameOf = (q: MedinityQuote) => q.title || q.clinic_name || q.contact_name || `견적 요청 ${q.id}`
const statusOf = (q: MedinityQuote) => (STATUS[q.status] ? q.status : 'new')

function QuoteDetail({ quote, canPreview, onClose }: { quote: MedinityQuote; canPreview: boolean; onClose: () => void }) {
  const router = useRouter()
  const run = async (work: () => Promise<unknown>) => {
    try {
      await work()
      router.refresh()
    } catch (e) {
      toast.error((e as Error).message)
    }
  }
  const remove = () => {
    if (!window.confirm(`${nameOf(quote)} 견적을 지울까요? 되돌릴 수 없어요.`)) return
    void run(async () => {
      await api('DELETE', `quotes/${quote.id}`)
      onClose()
    })
  }
  const dev = quote.dev
  const copy = (v?: string | null) => (v ? <Copy>{v}</Copy> : null)

  return (
    <Detail
      title={`접수 ${quote.id}`}
      onClose={onClose}
      onDelete={remove}
      foot={canPreview && <a href={`/medinity/site/${quote.id}`} target="_blank" rel="noreferrer">홈페이지 미리보기</a>}
    >
      <div className="ad-hero">
        <div className="ad-hero-t">{nameOf(quote)}</div>
        <div className="ad-hero-s">{quote.created_at?.slice(0, 16).replace('T', ' ')}</div>
      </div>
      <section className="ad-sec">
        <Rows now={statusOf(quote)} onPick={status => void run(() => api('PATCH', `quotes/${quote.id}`, { status }))} items={Object.entries(STATUS).map(([id, v]) => ({ id, label: v.label }))} />
      </section>
      <section className="ad-sec">
        <Info
          rows={[
            ['담당자', quote.contact_name],
            ['전화', copy(quote.phone)],
            ['이메일', copy(quote.email)],
            ['레퍼런스', quote.reference_url && <a href={quote.reference_url} target="_blank" rel="noreferrer" className="text-brand hover:underline">{quote.reference_url}</a>],
            ['공급가', won(quote.subtotal)],
            ['합계', won(quote.total)],
          ]}
        />
      </section>
      {quote.memo && <section className="ad-sec"><div className="ad-note">{quote.memo}</div></section>}
      <section className="ad-sec">
        <h3 className="ad-sec-t">고른 항목 <em>{quote.selections.length}</em></h3>
        {quote.selections.map((s, i) => (
          <div key={i} className="flex items-center gap-3 py-1.5">
            <span className="min-w-0 flex-1 truncate">{s.label}</span>
            <span className="shrink-0 text-ink-muted tabular-nums">{s.price === 0 ? '포함' : won(s.price)}</span>
          </div>
        ))}
      </section>
      {dev && Object.values(dev).some(Boolean) && (
        <section className="ad-sec">
          <h3 className="ad-sec-t">개발 의뢰</h3>
          <Info
            rows={[
              ['구글 아이디', copy(dev.googleId)],
              ['구글 비번', copy(dev.googlePw)],
              ['네이버 아이디', copy(dev.naverId)],
              ['네이버 비번', copy(dev.naverPw)],
              ['카드번호', copy(dev.cardNumber)],
              ['유효기간', copy(dev.cardExpiry)],
              ['CVC', copy(dev.cardCvc)],
              ['사업자번호', copy(dev.bizNumber)],
              ['주소', copy(dev.address)],
              ['대표자', copy(dev.ceo)],
            ]}
          />
        </section>
      )}
    </Detail>
  )
}

const TABS = [{ id: 'all', label: '전체' }, ...Object.entries(STATUS).map(([id, v]) => ({ id, label: v.label }))]

export default function MedinityQuotesBoard({ quotes, canPreview = true }: { quotes: MedinityQuote[]; canPreview?: boolean }) {
  const [tab, setTab] = useState('all')
  const [step, setStep] = useState('all')
  const [q, setQ] = useState('')
  const [open, setOpen] = useState<number | null>(null)
  const word = q.trim().toLowerCase()
  const fresh = quotes.filter(x => statusOf(x) === 'new').length
  const inTab = quotes.filter(x => tab === 'all' || statusOf(x) === tab)
  const shown = inTab.filter(x => (step === 'all' || x.req_status === step) && (!word || [nameOf(x), x.contact_name, x.phone, x.email, x.memo].some(t => t?.toLowerCase().includes(word))))
  const picked = quotes.find(x => x.id === open)

  return (
    <>
      <PageHead title="견적함" tabs={TABS.map(t => (t.id === 'new' && fresh ? { ...t, label: `${t.label} ${fresh}` } : t))} now={tab} onTab={setTab} />
      <Split
        detail={picked ? <QuoteDetail key={picked.id} quote={picked} canPreview={canPreview} onClose={() => setOpen(null)} /> : null}
        ctl={
          <>
            <Grp title="찾기"><Search value={q} onChange={setQ} placeholder="이름 · 전화 · 메모" /></Grp>
            <Grp title="단계">
              <Rows now={step} onPick={setStep} items={[{ id: 'all', label: '전체', count: inTab.length }, ...Object.entries(REQ_STATUS).map(([id, v]) => ({ id, label: v.label, count: inTab.filter(x => x.req_status === id).length }))]} />
            </Grp>
          </>
        }
      >
        <div className="ad-count"><b>{shown.length}</b>건</div>
        {shown.length === 0 ? (
          <EmptyState>견적 요청이 없어요</EmptyState>
        ) : (
          <table className="ad-table">
            <thead>
              <tr><th>이름</th><th style={{ width: 84 }}>상태</th><th data-p="3" style={{ width: 100 }}>단계</th><th className="r" style={{ width: 130 }}>합계</th><th data-p="2" className="r" style={{ width: 104 }}>접수</th></tr>
            </thead>
            <tbody>
              {shown.map((x, i) => (
                <tr key={x.id} onClick={() => setOpen(x.id)} data-on={x.id === open ? '' : undefined} style={{ '--r': Math.min(i, 14) } as React.CSSProperties}>
                  <td><span className="ad-c1 b">{nameOf(x)}</span><span className="ad-c2">{[x.contact_name, x.phone, x.email].filter(Boolean).join(' · ')}</span></td>
                  <td><span className={`ad-tag ${STATUS[statusOf(x)].chip}`}>{STATUS[statusOf(x)].label}</span></td>
                  <td data-p="3">{x.req_status && REQ_STATUS[x.req_status] && <span className={`ad-tag ${REQ_STATUS[x.req_status].chip}`}>{REQ_STATUS[x.req_status].label}</span>}</td>
                  <td className="r"><span className="ad-c1 b tabular-nums">{won(x.total)}</span></td>
                  <td data-p="2" className="r whitespace-nowrap">{x.created_at && `${Number(x.created_at.slice(5, 7))}월 ${Number(x.created_at.slice(8, 10))}일`}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </Split>
    </>
  )
}
