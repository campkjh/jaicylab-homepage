// 카카오톡 '대화 내보내기' 글을 읽는다 — 아이폰·안드로이드·윈도우(.txt)와 맥(.csv) 모양이 다 다르다.

type Line = { day: string; who: string; text: string }
export type Talk = { room: string | null; from: string | null; to: string | null; total: number; read: number; text: string }

const p2 = (n: string) => n.padStart(2, '0')
const DAY = /^-*\s*(\d{4})년 (\d{1,2})월 (\d{1,2})일 .요일\s*-*$/
const STAMP = /^(\d{4})(?:년|\.)\s*(\d{1,2})(?:월|\.)\s*(\d{1,2})(?:일|\.)?,?\s*(?:오전|오후|AM|PM)?\s*\d{1,2}:\d{2}(?::\d{2})?(?:,\s*([\s\S]*))?$/
const PC = /^\[(.+?)\] \[(?:오전|오후)?\s*\d{1,2}:\d{2}\] ?([\s\S]*)$/
const TITLE = /^\uFEFF?\s*(.+?) ?님과 카카오톡 대화\s*$/
const NOISE = /^(?:사진(?: \d+장)?|동영상|이모티콘|음성메시지|삭제된 메시지입니다\.?|보이스톡.*|페이스톡.*|<(?:사진|동영상).*)$/

const CARD = /(?<!\d)(?:\d{4}[ -]?){3}\d{4}(?!\d)/g
const RRN = /(?<!\d)\d{6}[ -]?[1-4]\d{6}(?!\d)/g

/** 카드번호와 바로 뒤에 이어 적은 유효기간·CVC·앞자리, 주민번호는 AI 로 보내지 않는다 */
function hide(texts: string[]): string[] {
  let near = 0
  return texts.map(t => {
    const next = t.replace(RRN, '[주민번호]').replace(CARD, '[카드번호]')
    if (next.includes('[카드번호]')) near = 20
    if (near-- <= 0) return next
    return next.replace(/(?<!\d)(?:0[1-9]|1[0-2]) ?\/ ?\d{2}(?!\d)/g, '[가림]').replace(/^\s*\d{3,4}\s*$/gm, '[가림]').replace(/((?:앞\s?자리|cvc|cvv)\D{0,6})\d[\d ]*(?:\s*(?:아니면|또는|이나|or)\s*\d+)?/gi, '$1[가림]')
  })
}

/** 한 사람이 같은 날 줄줄이 올린 파일은 첫 이름 하나로 묶는다(이름만 수백 줄이면 정작 대화가 잘린다) */
function foldFiles(said: Line[]) {
  for (let i = 0; i < said.length; i++) {
    let j = i
    while (j < said.length && said[j].text.startsWith('파일: ') && said[j].who === said[i].who && said[j].day === said[i].day) j++
    if (j - i < 5) continue
    said[i].text += ` 외 ${j - i - 1}개`
    for (let k = i + 1; k < j; k++) said[k].text = ''
    i = j - 1
  }
}

function csvRows(raw: string): string[][] {
  const rows: string[][] = []
  let row: string[] = [], cell = '', quoted = false
  for (let i = 0; i < raw.length; i++) {
    const c = raw[i]
    if (quoted) {
      if (c !== '"') cell += c
      else if (raw[i + 1] === '"') { cell += '"'; i++ } else quoted = false
    } else if (c === '"') quoted = true
    else if (c === ',') { row.push(cell); cell = '' }
    else if (c === '\n') { row.push(cell); rows.push(row); row = []; cell = '' }
    else if (c !== '\r') cell += c
  }
  if (cell || row.length) { row.push(cell); rows.push(row) }
  return rows
}

function linesOf(raw: string): { room: string | null; lines: Line[] } {
  if (/^\uFEFF?"?Date"?,"?User"?,"?Message"?/i.test(raw)) {
    return { room: null, lines: csvRows(raw).slice(1).filter(r => r.length >= 3).map(r => ({ day: r[0].slice(0, 10), who: r[1].trim(), text: r.slice(2).join(',').trim() })) }
  }
  const lines: Line[] = []
  let room: string | null = null, day = ''
  raw.split(/\r?\n/).forEach((line, i) => {
    const title = i < 5 && !room ? line.match(TITLE) : null
    if (title) { room = title[1].trim(); return }
    const d = line.match(DAY)
    if (d) { day = `${d[1]}-${p2(d[2])}-${p2(d[3])}`; return }
    const pc = line.match(PC)
    if (pc) { lines.push({ day, who: pc[1], text: pc[2] }); return }
    const m = line.match(STAMP)
    if (m) {
      day = `${m[1]}-${p2(m[2])}-${p2(m[3])}`
      const said = m[4]?.match(/^(.+?) : ([\s\S]*)$/)   // ' : ' 가 없으면 들어오고 나간 알림
      if (said) lines.push({ day, who: said[1], text: said[2] })
      return
    }
    const last = lines[lines.length - 1]
    if (last && line.trim()) last.text += `\n${line}`
  })
  return { room, lines }
}

/** 파일 이름에 든 방 이름(맥·윈도우) */
const roomOfFile = (file: string) => file.normalize('NFC').match(/^KakaoTalk_Chat_(.+)_\d{4}-\d{2}-\d{2}[^/]*$/)?.[1] ?? null

/** AI 에 보낼 만큼 추린다. 너무 길면 처음 조금 + 최근 대부분 */
export function readTalk(raw: string, file = '', limit = 150_000): Talk {
  const { room, lines } = linesOf(raw)
  const said = lines.map(x => ({ ...x, text: x.text.trim() })).filter(x => x.text && !NOISE.test(x.text))
  if (!said.length) {
    const text = hide(raw.trim().split('\n')).join('\n')
    return { room: room ?? roomOfFile(file), from: null, to: null, total: 0, read: 0, text: text.length > limit ? `(앞부분 생략)\n${text.slice(-limit)}` : text }
  }
  hide(said.map(x => x.text)).forEach((t, i) => { said[i].text = t })
  foldFiles(said)
  // 다 들어가면 그대로, 넘치면 긴 말부터 600자에서 끊는다
  const cap = said.reduce((a, x) => a + x.text.length + x.who.length + 3, 0) > limit ? 600 : Infinity
  const size = said.map(x => (x.text ? Math.min(x.text.length, cap) + x.who.length + 3 : 0))
  let head = 0, tail = said.length, left = limit
  if (size.reduce((a, b) => a + b, 0) > limit) {
    for (let room = limit * 0.12; head < said.length && room - size[head] > 0; head++) { room -= size[head]; left -= size[head] }
    while (tail > head && left - size[tail - 1] > 0) left -= size[--tail]
  } else head = said.length
  const out: string[] = []
  let day = ''
  said.forEach((x, i) => {
    if ((i >= head && i < tail) || !x.text) return
    if (i === tail && tail > head) out.push('(중간 생략)')
    if (x.day !== day) { day = x.day; out.push(`## ${day}`) }
    out.push(`${x.who}: ${x.text.slice(0, cap)}`)
  })
  const days = said.map(x => x.day).filter(d => /^\d{4}-\d{2}-\d{2}$/.test(d)).sort()
  return { room: room ?? roomOfFile(file), from: days[0] ?? null, to: days[days.length - 1] ?? null, total: said.length, read: said.length - Math.max(0, tail - head), text: out.join('\n') }
}

/**
 * 이 아이디들이 나온 자리의 앞뒤 말만 뽑는다(비밀번호는 보통 바로 다음 말로 온다).
 * 아이디마다 처음 둘 + 최근 열넷 — 비밀번호는 바뀌므로 최근 것이 먼저다.
 */
export function talkAround(raw: string, names: string[], limit = 70_000): string {
  const { lines } = linesOf(raw)
  const said = (lines.length ? lines : raw.split(/\r?\n/).map(text => ({ day: '', who: '', text }))).filter(x => x.text.trim() && !NOISE.test(x.text.trim()))
  const texts = hide(said.map(x => x.text.trim()))
  const lower = texts.map(t => t.toLowerCase())
  const keep = new Map<number, number>()   // 줄 → 긴 말이면 가운데로 둘 글자 자리
  for (const name of new Set(names.map(x => x.toLowerCase()).filter(Boolean))) {
    const re = new RegExp(`(?<![a-z0-9._-])${name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}(?![a-z0-9])`)
    const hits = lower.flatMap((t, i) => { const at = t.includes(name) ? t.search(re) : -1; return at < 0 ? [] : [[i, at]] })
    for (const [i, at] of hits.length > 16 ? [...hits.slice(0, 2), ...hits.slice(-14)] : hits) {
      for (let j = Math.max(0, i - 2); j <= Math.min(said.length - 1, i + 5); j++) if (said[j].day === said[i].day && !keep.has(j)) keep.set(j, 0)
      keep.set(i, at)
    }
  }
  const out: string[] = []
  let left = limit, day = '', last = -1
  for (const i of [...keep.keys()].sort((a, b) => b - a)) {
    const from = Math.max(0, Math.min(keep.get(i)! - 300, texts[i].length - 900))
    const line = `${said[i].who}: ${texts[i].slice(from, from + 900)}`
    if ((left -= line.length + 14) < 0) break
    if (last >= 0 && said[i].day !== day) out.push(`## ${day}`)
    else if (last >= 0 && last - i > 1) out.push('…')
    out.push(line)
    day = said[i].day
    last = i
  }
  if (last >= 0) out.push(`## ${day}`)
  return out.reverse().join('\n')
}
