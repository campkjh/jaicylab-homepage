import type { ReactNode } from 'react'

/** 인수인계 글 — HTML 을 넣지 않고 아는 표시만 그린다(제목 · 목록 · 표 · 굵게 · 코드) */
const inline = (s: string): ReactNode[] =>
  s.split(/(\*\*[^*]+\*\*|`[^`]+`)/g).map((t, i) =>
    t.startsWith('**') && t.length > 4 ? <b key={i}>{t.slice(2, -2)}</b> : t.startsWith('`') && t.length > 2 ? <code key={i}>{t.slice(1, -1)}</code> : t,
  )
const cells = (l: string) => l.trim().replace(/^\||\|$/g, '').split('|').map(c => c.trim())

export default function Markdown({ children }: { children: string }) {
  const lines = children.replace(/\r/g, '').split('\n')
  const out: ReactNode[] = []
  let i = 0
  while (i < lines.length) {
    const l = lines[i]
    const key = i
    const h = /^(#{1,4})\s+(.*)$/.exec(l)
    if (!l.trim()) i++
    else if (l.startsWith('```')) {
      const from = ++i
      while (i < lines.length && !lines[i].startsWith('```')) i++
      out.push(<pre key={key}>{lines.slice(from, i++).join('\n')}</pre>)
    } else if (h) {
      const Tag = `h${h[1].length}` as 'h1'
      out.push(<Tag key={key}>{inline(h[2])}</Tag>)
      i++
    } else if (/^-{3,}\s*$/.test(l)) {
      out.push(<hr key={key} />)
      i++
    } else if (l.trim().startsWith('|') && /^\s*\|[\s:|-]+\|\s*$/.test(lines[i + 1] ?? '')) {
      const head = cells(l)
      const rows: string[][] = []
      for (i += 2; i < lines.length && lines[i].trim().startsWith('|'); i++) rows.push(cells(lines[i]))
      out.push(
        <div key={key} className="md-table">
          <table>
            <thead><tr>{head.map((c, n) => <th key={n}>{inline(c)}</th>)}</tr></thead>
            <tbody>{rows.map((r, n) => <tr key={n}>{r.map((c, k) => <td key={k}>{inline(c)}</td>)}</tr>)}</tbody>
          </table>
        </div>,
      )
    } else if (/^\s*([-*]|\d+\.)\s+/.test(l)) {
      const items: ReactNode[] = []
      const Tag = /^\s*\d/.test(l) ? 'ol' : 'ul'
      for (; i < lines.length; i++) {
        const m = /^(\s*)([-*]|\d+\.)\s+(.*)$/.exec(lines[i])
        if (!m || (!m[1] && /\d/.test(m[2]) !== (Tag === 'ol'))) break
        items.push(<li key={i} style={m[1].length > 1 ? { marginLeft: 18 } : undefined}>{inline(m[3])}</li>)
      }
      out.push(<Tag key={key}>{items}</Tag>)
    } else {
      out.push(<p key={key}>{inline(l.replace(/^>\s?/, ''))}</p>)
      i++
    }
  }
  return <article className="md">{out}</article>
}
