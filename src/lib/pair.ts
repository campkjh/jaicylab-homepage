import { sql } from './db'

// 계정 폴더(clients) ↔ 프로젝트 짝. 한쪽을 만들면 같은 이름의 다른 쪽도 생기고, 이미 같은 이름이 있으면 새로 만들지 않고 잇는다.
// 아이콘(이모지 한 글자 · 올린 사진 주소)은 짝이 같이 쓴다 — 폴더에 적고, 프로젝트는 자기 것이 없으면 폴더 것을 보여 준다.

const PHOTO = /^https:\/\/[a-z0-9-]+\.public\.blob\.vercel-storage\.com\/[^\s"'<>]+$/i
const EMOJI = /\p{Extended_Pictographic}|\p{Regional_Indicator}{2}|[0-9#*]\uFE0F?\u20E3/u

/** 받은 값 → 저장할 아이콘. 빈 값 = 지우기(null), 쓸 수 없는 값 = undefined */
export function readIcon(value: unknown): string | null | undefined {
  const v = typeof value === 'string' ? value.trim() : ''
  if (!v) return null
  if (v.length <= 500 && PHOTO.test(v)) return v
  const [first] = new Intl.Segmenter('ko', { granularity: 'grapheme' }).segment(v)
  return first && EMOJI.test(first.segment) && first.segment.length <= 32 ? first.segment : undefined
}

/** 새 계정 폴더 + 같은 이름 프로젝트 */
export async function addClient(name: string, more: { color?: string | null; icon?: string | null } = {}): Promise<number> {
  const [row] = (await sql`INSERT INTO clients (name, color, icon) VALUES (${name || '이름 없는 클라이언트'}, ${more.color ?? null}, ${more.icon ?? null}) RETURNING id`) as { id: number }[]
  if (name) await pairProject(row.id, name)
  return row.id
}

async function pairProject(clientId: number, name: string) {
  const linked = await sql`UPDATE projects SET client_id = ${clientId} WHERE client_id IS NULL AND lower(btrim(name)) = lower(btrim(${name})) RETURNING id`
  if (!linked.length) await sql`INSERT INTO projects (name, client_id) VALUES (${name}, ${clientId})`
}

/** 새 프로젝트가 들어갈 계정 폴더 — 같은 이름이 있으면 그것, 없으면 새로 */
export async function clientFor(name: string): Promise<number | null> {
  if (!name) return null
  const [same] = (await sql`SELECT id FROM clients WHERE lower(btrim(name)) = lower(btrim(${name})) ORDER BY id LIMIT 1`) as { id: number }[]
  if (same) return same.id
  const [row] = (await sql`INSERT INTO clients (name, color) VALUES (${name}, 'blue') RETURNING id`) as { id: number }[]
  return row.id
}

export async function setClientIcon(id: number, icon: string | null) {
  await sql`UPDATE clients SET icon = ${icon}, updated_at = now() WHERE id = ${id}`
}

/** 폴더에 프로젝트가 이것 하나면 폴더 아이콘을 바꾼다(짝이 같이 바뀌게). 여럿이거나 폴더가 없으면 이 프로젝트만. */
export async function setProjectIcon(id: number, icon: string | null) {
  const [p] = (await sql`
    SELECT client_id, (SELECT count(*)::int FROM projects x WHERE x.client_id = p.client_id) AS n FROM projects p WHERE id = ${id}
  `) as { client_id: number | null; n: number }[]
  if (!p) return
  const shared = p.client_id !== null && p.n === 1
  if (shared) await setClientIcon(p.client_id!, icon)
  await sql`UPDATE projects SET icon = ${shared ? null : icon}, updated_at = now() WHERE id = ${id}`
}

/** 폴더를 지운다 — 프로젝트는 남고, 같이 쓰던 아이콘은 프로젝트로 옮긴다 */
export async function removeClient(id: number) {
  await sql`UPDATE projects p SET icon = c.icon FROM clients c WHERE c.id = ${id} AND p.client_id = c.id AND p.icon IS NULL`
  await sql`DELETE FROM clients WHERE id = ${id}`
}
