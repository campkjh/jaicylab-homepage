import 'server-only'
import crypto from 'node:crypto'
import { after } from 'next/server'
import { ApiError } from './admin-app'
import { adminLoginIds, staffNames } from './auth'
import { ensureCollab } from './collab-schema'
import { decrypt } from './crypto'
import { sql } from './db'
import { isDay } from './event-span'
import { canOf, type Can, type PartnerRow } from './partner-auth'
import { notifyTeam } from './push'
import { LOGIN_ID_RULE, ensureTeamMemberSchema, hashPassword } from './team-members'

/**
 * 협업 API 본체. 사내(/api/admin/collab)와 전달용 계정(/api/partner)이 같은 길을 쓰고, 보이는 범위만 다르다.
 * 폴더(client)를 받는 길은 반드시 folder() 를, 번호로 찾는 길은 찾은 줄의 client_id 로 다시 folder() 를 거친다.
 */
export type Actor = { kind: 'admin'; name: string; owner: boolean } | { kind: 'partner'; name: string; row: PartnerRow; can: Can }

type Body = Record<string, unknown>
type Folder = { id: number; name: string; icon: string | null; color: string | null }
type Req = { actor: Actor; method: string; path: string[]; body: Body; query: URLSearchParams }

const ALL: Can = { accounts: true, secrets: true, calendar: true, reports: true, handover: true }
const gone = () => new ApiError(404, '찾을 수 없어요.')

const text = (b: Body, k: string, max: number): string | null => {
  const v = typeof b[k] === 'string' ? (b[k] as string).trim() : ''
  if (v.length > max) throw new ApiError(400, '글이 너무 길어요.')
  return v || null
}
const need = (v: string | null, what: string): string => {
  if (!v) throw new ApiError(400, `${what} 적어 주세요.`)
  return v
}
const day = (b: Body, k: string): string | null => {
  const v = text(b, k, 10)
  if (v && !isDay(v)) throw new ApiError(400, '날짜가 올바르지 않아요.')
  return v
}
const num = (v: unknown): number => {
  const x = Number(v)
  if (!Number.isInteger(x) || x <= 0 || x > 2_000_000_000) throw new ApiError(400, '잘못된 번호예요.')
  return x
}
/** 그 날이 든 주의 월요일 */
const monday = (iso: string): string => {
  const t = new Date(`${iso}T00:00:00Z`)
  t.setUTCDate(t.getUTCDate() - ((t.getUTCDay() + 6) % 7))
  return t.toISOString().slice(0, 10)
}
const today = () => new Date(Date.now() + 9 * 3_600_000).toISOString().slice(0, 10)
const weekTitle = (iso: string) => `${Number(iso.slice(5, 7))}월 ${Number(iso.slice(8))}일 주 진행 보고`

const canFor = (a: Actor): Can => (a.kind === 'admin' ? ALL : a.can)
function allow(a: Actor, section: keyof Can) {
  if (!canFor(a)[section]) throw new ApiError(403, '볼 수 없는 화면이에요.')
}

async function folders(a: Actor): Promise<Folder[]> {
  return (a.kind === 'admin'
    ? await sql`SELECT id, name, icon, color FROM clients ORDER BY position NULLS FIRST, id DESC`
    : await sql`SELECT id, name, icon, color FROM clients WHERE id = ANY(${a.row.client_ids}::int[]) ORDER BY position NULLS FIRST, id DESC`) as Folder[]
}

/** 이 사람이 볼 수 있는 폴더인가 — 아니면 있는지 없는지도 알리지 않는다 */
async function folder(a: Actor, raw: unknown): Promise<number> {
  const id = num(raw)
  if (a.kind === 'partner' && !a.row.client_ids.includes(id)) throw gone()
  const rows = await sql`SELECT 1 FROM clients WHERE id = ${id}`
  if (!rows.length) throw gone()
  return id
}

// ─────────── 전달용 계정

const partnerView = (p: PartnerRow) => ({
  id: p.id,
  loginId: p.login_id,
  name: p.name,
  active: p.active,
  clientIds: p.client_ids,
  can: canOf(p.can),
  lastLoginAt: p.last_login_at ? new Date(p.last_login_at).toISOString() : null,
})

// 헷갈리는 글자(0·O·1·l·I)를 뺀 12자 — 만들 때 한 번만 보여 주고 저장은 해시로만
const LETTERS = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789'
const newPassword = () => Array.from({ length: 12 }, () => LETTERS[crypto.randomInt(LETTERS.length)]).join('')

async function partnerInput(b: Body) {
  const name = need(text(b, 'name', 20), '이름을')
  const raw = Array.isArray(b.clientIds) ? [...new Set(b.clientIds.map(num))] : []
  const rows = (await sql`SELECT id FROM clients WHERE id = ANY(${raw}::int[])`) as { id: number }[]
  if (!rows.length) throw new ApiError(400, '볼 수 있는 폴더를 골라 주세요.')
  return { name, ids: rows.map(r => r.id), can: JSON.stringify(canOf((b.can ?? {}) as Partial<Can>)) }
}

/** 보고·일정에 이름으로 적히므로 우리 쪽 이름과 겹치면 안 된다 */
async function freeName(name: string, self = 0) {
  await ensureTeamMemberSchema()
  const rows = await sql`SELECT 1 FROM partners WHERE name = ${name} AND id <> ${self} UNION ALL SELECT 1 FROM admin_members WHERE name = ${name}`
  if (rows.length || staffNames().includes(name)) throw new ApiError(409, '이미 쓰고 있는 이름이에요.')
}

async function partners({ actor, method, path, body }: Req) {
  if (actor.kind !== 'admin' || !actor.owner) throw new ApiError(403, '정훈 계정에서만 할 수 있어요.')
  if (method === 'POST' && path.length === 1) {
    const loginId = need(text(body, 'loginId', 20), '아이디를')
    if (!LOGIN_ID_RULE.test(loginId)) throw new ApiError(400, '아이디는 영문·숫자 4~20자로 적어 주세요.')
    const v = await partnerInput(body)
    await freeName(v.name)
    const taken = await sql`SELECT 1 FROM partners WHERE lower(login_id) = ${loginId.toLowerCase()} UNION ALL SELECT 1 FROM admin_members WHERE lower(login_id) = ${loginId.toLowerCase()}`
    if (taken.length || adminLoginIds().includes(loginId.toLowerCase())) throw new ApiError(409, '이미 쓰고 있는 아이디예요.')
    const password = newPassword()
    const rows = (await sql`
      INSERT INTO partners (login_id, name, password_hash, client_ids, can, created_by)
      VALUES (${loginId}, ${v.name}, ${await hashPassword(password)}, ${v.ids}::int[], ${v.can}::jsonb, ${actor.name}) RETURNING *`) as PartnerRow[]
    return { partner: partnerView(rows[0]), password }
  }
  const id = num(path[1])
  if (method === 'POST' && path[2] === 'password') {
    const password = newPassword()
    const rows = await sql`UPDATE partners SET password_hash = ${await hashPassword(password)}, token_version = token_version + 1 WHERE id = ${id} RETURNING id`
    if (!rows.length) throw gone()
    return { password }
  }
  if (method === 'PATCH' && path.length === 2) {
    const v = await partnerInput(body)
    await freeName(v.name, id)
    const rows = (await sql`
      UPDATE partners SET name = ${v.name}, client_ids = ${v.ids}::int[], can = ${v.can}::jsonb, active = ${body.active !== false}
      WHERE id = ${id} RETURNING *`) as PartnerRow[]
    if (!rows.length) throw gone()
    return { partner: partnerView(rows[0]) }
  }
  if (method === 'DELETE' && path.length === 2) {
    await sql`DELETE FROM partners WHERE id = ${id}`
    return { ok: true }
  }
  throw gone()
}

// ─────────── 계정 목록(보기만)

async function accounts({ actor, method, query }: Req) {
  if (method !== 'GET') throw gone()
  allow(actor, 'accounts')
  const client = await folder(actor, query.get('client'))
  const open = canFor(actor).secrets
  const rows = (await sql`
    SELECT a.id, a.category, coalesce(c.label, a.category) AS "categoryLabel", a.label, a.url, a.username, a.password_enc, a.memo
    FROM client_accounts a LEFT JOIN account_categories c ON c.key = a.category
    WHERE a.client_id = ${client} AND a.category <> 'card'
    ORDER BY c.position NULLS LAST, a.id`) as { password_enc: string | null; memo: string | null }[]
  return { accounts: rows.map(({ password_enc, memo, ...r }) => ({ ...r, password: open && password_enc ? decrypt(password_enc) : null, memo: open ? memo : null })) }
}

// ─────────── 폴더 캘린더

type EventRow = { id: number; client_id: number; partner_id: number | null; title: string; date: string; endDate: string | null; time: string | null; memo: string | null; by: string }
const mayEdit = (a: Actor, partnerId: number | null) => a.kind === 'admin' || partnerId === a.row.id
const eventView = (a: Actor, { client_id, partner_id, ...e }: EventRow) => ({ ...e, client: client_id, editable: mayEdit(a, partner_id) })

async function calendar({ actor, method, path, body, query }: Req) {
  allow(actor, 'calendar')
  if (method === 'GET' && path.length === 1) {
    const client = await folder(actor, query.get('client'))
    const ym = query.get('ym') ?? ''
    if (!isDay(`${ym}-01`)) throw new ApiError(400, '날짜가 올바르지 않아요.')
    const rows = (await sql`
      SELECT id, client_id, partner_id, title, to_char(event_date, 'YYYY-MM-DD') AS date, to_char(end_date, 'YYYY-MM-DD') AS "endDate",
             to_char(event_time, 'HH24:MI') AS time, memo, created_by AS by
      FROM collab_events
      WHERE client_id = ${client} AND event_date < ${`${ym}-01`}::date + interval '1 month 7 days'
        AND coalesce(end_date, event_date) >= ${`${ym}-01`}::date - 7
      ORDER BY event_date, event_time NULLS FIRST, id`) as EventRow[]
    return { events: rows.map(e => eventView(actor, e)) }
  }
  const write = () => {
    const title = need(text(body, 'title', 200), '제목을')
    const date = need(day(body, 'date'), '날짜를')
    let end = day(body, 'endDate')
    if (end && end < date) throw new ApiError(400, '끝나는 날이 시작하는 날보다 빨라요.')
    if (end === date) end = null
    const time = text(body, 'time', 5)
    if (time && !/^([01]\d|2[0-3]):[0-5]\d$/.test(time)) throw new ApiError(400, '시간이 올바르지 않아요.')
    return { title, date, end, time, memo: text(body, 'memo', 5000) }
  }
  if (method === 'POST' && path.length === 1) {
    const client = await folder(actor, body.client)
    const v = write()
    const rows = await sql`
      INSERT INTO collab_events (client_id, partner_id, title, event_date, end_date, event_time, memo, created_by)
      VALUES (${client}, ${actor.kind === 'partner' ? actor.row.id : null}, ${v.title}, ${v.date}, ${v.end}, ${v.time}, ${v.memo}, ${actor.name}) RETURNING id`
    return { id: rows[0].id }
  }
  if (path.length !== 2 || (method !== 'PATCH' && method !== 'DELETE')) throw gone()
  const id = num(path[1])
  const row = ((await sql`SELECT client_id, partner_id FROM collab_events WHERE id = ${id}`) as { client_id: number; partner_id: number | null }[])[0]
  if (!row) throw gone()
  await folder(actor, row.client_id)
  if (!mayEdit(actor, row.partner_id)) throw new ApiError(403, '내가 쓴 일정만 고칠 수 있어요.')
  if (method === 'DELETE') await sql`DELETE FROM collab_events WHERE id = ${id}`
  else {
    const v = write()
    await sql`UPDATE collab_events SET title = ${v.title}, event_date = ${v.date}, end_date = ${v.end}, event_time = ${v.time}, memo = ${v.memo} WHERE id = ${id}`
  }
  return { ok: true }
}

// ─────────── 진행 보고

async function reports({ actor, method, path, body, query }: Req) {
  allow(actor, 'reports')
  if (method === 'GET' && path.length === 1) {
    const client = await folder(actor, query.get('client'))
    const mine = actor.kind === 'partner' ? actor.row.id : null
    const rows = (await sql`
      SELECT id, client_id AS client, kind, title, message, to_char(week_start, 'YYYY-MM-DD') AS "weekStart", to_char(due_date, 'YYYY-MM-DD') AS "dueDate",
             status, progress, done, next, issue, partner_name AS "partnerName", requested_by AS "requestedBy", requested_at AS "requestedAt", submitted_at AS "submittedAt"
      FROM collab_reports WHERE client_id = ${client} AND (${mine}::int IS NULL OR partner_id = ${mine}::int)
      ORDER BY (status = 'requested') DESC, coalesce(week_start, created_at::date) DESC, id DESC LIMIT 200`) as Record<string, unknown>[]
    return { reports: rows.map(r => ({ ...r, editable: actor.kind === 'partner' })) }
  }
  // 주간 보고는 진행도가 꼭 있고, 다른 요청은 답만 적어도 된다
  const answer = (kind = 'weekly') => {
    const blank = body.progress === null || body.progress === undefined || body.progress === ''
    const progress = blank && kind === 'etc' ? null : blank ? NaN : Number(body.progress)
    if (progress !== null && (!Number.isInteger(progress) || progress < 0 || progress > 100)) throw new ApiError(400, '진행도는 0~100으로 적어 주세요.')
    return { progress, done: need(text(body, 'done', 10_000), kind === 'etc' ? '답을' : '한 일을'), next: text(body, 'next', 10_000), issue: text(body, 'issue', 10_000) }
  }
  const tell = (client: number, title: string, progress: number | null) =>
    after(async () => {
      const c = (await sql`SELECT name FROM clients WHERE id = ${client}`) as { name: string }[]
      await notifyTeam({ title: '진행 보고가 왔어요', body: `${actor.name}님 · ${c[0]?.name ?? ''} · ${title}${progress === null ? '' : ` · ${progress}%`}`, path: '/admin/collab', names: staffNames() })
    })

  if (method === 'POST' && path.length === 1) {
    const client = await folder(actor, body.client)
    const week = monday(day(body, 'weekStart') ?? today())
    if (actor.kind === 'partner') {
      const v = answer()
      const title = weekTitle(week)
      const rows = await sql`
        INSERT INTO collab_reports (client_id, partner_id, partner_name, title, week_start, status, progress, done, next, issue, submitted_at)
        VALUES (${client}, ${actor.row.id}, ${actor.name}, ${title}, ${week}, 'submitted', ${v.progress}, ${v.done}, ${v.next}, ${v.issue}, now()) RETURNING id`
      tell(client, title, v.progress)
      return { id: rows[0].id }
    }
    const p = ((await sql`SELECT * FROM partners WHERE id = ${num(body.partnerId)} AND active`) as PartnerRow[])[0]
    if (!p || !p.client_ids.includes(client) || !canOf(p.can).reports) throw new ApiError(400, '이 폴더의 진행 보고를 볼 수 있는 사람이 아니에요.')
    const weekly = body.kind !== 'etc'
    const title = weekly ? (text(body, 'title', 200) ?? weekTitle(week)) : need(text(body, 'title', 200), '요청할 내용을')
    const rows = await sql`
      INSERT INTO collab_reports (client_id, partner_id, partner_name, kind, title, message, week_start, due_date, requested_by, requested_at)
      VALUES (${client}, ${p.id}, ${p.name}, ${weekly ? 'weekly' : 'etc'}, ${title}, ${text(body, 'message', 5000)}, ${weekly ? week : null}, ${day(body, 'dueDate')}, ${actor.name}, now()) RETURNING id`
    return { id: rows[0].id }
  }
  if (path.length !== 2) throw gone()
  const id = num(path[1])
  const row = ((await sql`SELECT client_id, partner_id, kind, title, status FROM collab_reports WHERE id = ${id}`) as { client_id: number; partner_id: number | null; kind: string; title: string; status: string }[])[0]
  if (!row) throw gone()
  await folder(actor, row.client_id)
  if (method === 'DELETE' && actor.kind === 'admin') {
    await sql`DELETE FROM collab_reports WHERE id = ${id}`
    return { ok: true }
  }
  if (method === 'POST' && actor.kind === 'partner' && row.partner_id === actor.row.id) {
    const v = answer(row.kind)
    await sql`UPDATE collab_reports SET status = 'submitted', progress = ${v.progress}, done = ${v.done}, next = ${v.next}, issue = ${v.issue}, submitted_at = coalesce(submitted_at, now()) WHERE id = ${id}`
    if (row.status === 'requested') tell(row.client_id, row.title, v.progress)
    return { ok: true }
  }
  throw gone()
}

// ─────────── 인수인계

async function handover({ actor, method, body, query }: Req) {
  allow(actor, 'handover')
  if (method === 'GET') {
    const client = await folder(actor, query.get('client'))
    const rows = await sql`SELECT body, updated_at AS "updatedAt", updated_by AS "updatedBy" FROM collab_handover WHERE client_id = ${client}`
    return rows[0] ?? { body: '', updatedAt: null, updatedBy: null }
  }
  if (method !== 'PUT' || actor.kind !== 'admin') throw gone()
  const client = await folder(actor, body.client)
  await sql`
    INSERT INTO collab_handover (client_id, body, updated_by) VALUES (${client}, ${text(body, 'body', 200_000) ?? ''}, ${actor.name})
    ON CONFLICT (client_id) DO UPDATE SET body = EXCLUDED.body, updated_by = EXCLUDED.updated_by, updated_at = now()`
  return { ok: true }
}

export async function handleCollab(req: Req): Promise<unknown> {
  await ensureCollab()
  const { actor, method, path } = req
  switch (path[0]) {
    case 'home': {
      if (method !== 'GET') throw gone()
      const admin = actor.kind === 'admin'
      return {
        me: { name: actor.name, owner: admin && actor.owner, can: canFor(actor) },
        clients: await folders(actor),
        ...(admin && { partners: ((await sql`SELECT * FROM partners ORDER BY id`) as PartnerRow[]).map(partnerView) }),
      }
    }
    case 'partners': return partners(req)
    case 'accounts': return accounts(req)
    case 'calendar': return calendar(req)
    case 'reports': return reports(req)
    case 'handover': return handover(req)
  }
  throw gone()
}
