import 'server-only'
import { revalidatePath } from 'next/cache'
import { after } from 'next/server'
import { sql, ensureSchema } from './db'
import { adminNames } from './auth'
import { isOwnerAdmin, isRestrictedAdmin } from './session'
import { encrypt, decrypt } from './crypto'
import { sanitizeHtml } from './sanitize'
import { buildMonth, parseYm, todayIso } from './calendar'
import { computeAmounts, normType, TYPE_LABEL } from './contract-template'
import { notifyNewEvent, notifyNewMeal } from './push'
import { livePulse } from './admin-live'
import {
  CATEGORY_LABEL,
  type AccountCategory,
  type AccountView,
  type Client,
  type ClientAccount,
  type EventCategory,
  type EventColor,
  type MealSlot,
  type MedinityQuote,
  type ProjectNote,
  type ProjectTask,
  type QuickPhrase,
  type ScheduleEvent,
  type Timeline,
  type TimelineStatusDef,
} from './types'

/**
 * iOS 앱의 네이티브 팀 어드민(캘린더·계정·메모·견적함·대시보드·프로젝트·계약서·설정)이 쓰는 JSON API 본체.
 * 라우트 = src/app/api/admin/app/[...path]/route.ts (jl_admin 쿠키 → currentAdmin()).
 * 규칙은 서버 액션(src/app/admin/actions.ts)과 똑같이 맞춘다 — 같은 검증 · 같은 SQL · 같은 revalidatePath 라서
 * 앱에서 바꾼 게 웹 어드민에 바로 보이고, 웹에서 바꾼 건 앱이 다시 불러올 때(진입·당겨서 새로고침·주기 갱신) 보인다.
 */

export class ApiError extends Error {
  constructor(public status: number, message: string) {
    super(message)
  }
}

type Body = Record<string, unknown>

const s = (b: Body, k: string): string => (typeof b[k] === 'string' ? (b[k] as string).trim() : typeof b[k] === 'number' ? String(b[k]) : '')
const ns = (b: Body, k: string): string | null => s(b, k) || null
const n = (b: Body, k: string, fallback = 0): number => {
  const v = typeof b[k] === 'number' ? (b[k] as number) : Number.parseInt(s(b, k), 10)
  return Number.isFinite(v) ? Math.trunc(v) : fallback
}
const isDate = (v: string) => /^\d{4}-\d{2}-\d{2}$/.test(v)
const id = (seg: string | undefined): number => {
  const v = Number.parseInt(seg ?? '', 10)
  if (!Number.isFinite(v) || v <= 0) throw new ApiError(400, '잘못된 번호예요.')
  return v
}

const EVENT_COLORS: EventColor[] = ['blue', 'green', 'red', 'amber', 'purple', 'gray']
const color = (v: string, fallback: EventColor): EventColor => (EVENT_COLORS.includes(v as EventColor) ? (v as EventColor) : fallback)

// ─────────────────────────── 스케줄

const SILLY_TAILS = [
  '방방구띠', '몽글몽글', '반짝반짝', '두근두근', '쫀득쫀득', '살랑살랑',
  '꼬물꼬물', '폭신폭신', '우당탕탕', '아자아자', '호로록', '슝슝',
  '팔랑팔랑', '도리도리', '냠냠타임', '총총총',
]

async function eventById(eventId: number): Promise<ScheduleEvent | null> {
  const rows = (await sql`
    SELECT e.id, e.category_id, e.title, e.memo, e.body_html, e.updated_by,
           to_char(e.event_date, 'YYYY-MM-DD') AS event_date,
           to_char(e.event_time, 'HH24:MI')    AS event_time,
           to_char(e.updated_at, 'YYYY-MM-DD"T"HH24:MI:SS.MS') AS updated_at,
           c.name AS category_name, coalesce(c.color, 'gray') AS color
    FROM schedule_events e LEFT JOIN event_categories c ON c.id = e.category_id
    WHERE e.id = ${eventId}
  `) as ScheduleEvent[]
  return rows[0] ?? null
}

async function timelineList(): Promise<Timeline[]> {
  return (await sql`
    SELECT t.id, t.title, t.assignee, t.status, t.color, t.done, t.created_by,
           to_char(t.done_at AT TIME ZONE 'Asia/Seoul', 'YYYY-MM-DD') AS done_at,
           s.label AS status_label, s.color AS status_color,
           coalesce(s.is_done, false) AS status_is_done
    FROM schedule_timelines t
    LEFT JOIN timeline_statuses s ON s.key = t.status
    WHERE NOT (
      coalesce(s.is_done, false) AND t.done_at IS NOT NULL
      AND (t.done_at AT TIME ZONE 'Asia/Seoul')::date < (now() AT TIME ZONE 'Asia/Seoul')::date
    )
    ORDER BY coalesce(s.position, 999999) ASC, t.id DESC
  `) as Timeline[]
}

async function archivedTimelines(): Promise<Timeline[]> {
  return (await sql`
    SELECT t.id, t.title, t.assignee, t.status, t.color, t.done, t.created_by,
           to_char(t.done_at AT TIME ZONE 'Asia/Seoul', 'YYYY-MM-DD') AS done_at,
           s.label AS status_label, s.color AS status_color,
           coalesce(s.is_done, false) AS status_is_done
    FROM schedule_timelines t
    LEFT JOIN timeline_statuses s ON s.key = t.status
    WHERE coalesce(s.is_done, false) AND t.done_at IS NOT NULL
    ORDER BY t.done_at DESC, t.id DESC
  `) as Timeline[]
}

const TIMELINE_COLORS: EventColor[] = ['purple', 'blue', 'green', 'amber', 'red']

async function validStatusKey(key: string | null): Promise<string | null> {
  if (!key) return null
  const rows = (await sql`SELECT 1 FROM timeline_statuses WHERE key = ${key}`) as unknown[]
  return rows.length ? key : null
}

function assigneeOf(v: string | null): { who: string | null; color: EventColor } {
  const names = adminNames()
  const who = v && names.includes(v) ? v : null
  return { who, color: who ? TIMELINE_COLORS[names.indexOf(who) % TIMELINE_COLORS.length] : 'gray' }
}

const MEAL_SLOTS: MealSlot[] = ['breakfast', 'lunch', 'dinner', 'snack']
const slotOf = (v: string): MealSlot => (MEAL_SLOTS.includes(v as MealSlot) ? (v as MealSlot) : 'lunch')

// ─────────────────────────── 라우터

/** pushToken = 요청을 보낸 기기의 푸시 토큰(X-Push-Token) — 그 기기만 알림에서 뺀다 */
type Ctx = { admin: string; method: string; path: string[]; body: Body; query: URLSearchParams; pushToken?: string }

export async function handleAdminApp(ctx: Ctx): Promise<unknown> {
  await ensureSchema()
  const { method, path } = ctx
  const [head, a, b] = path

  switch (head) {
    case 'pulse':
      // 실시간 — 표마다 바뀜 번호(src/lib/admin-live.ts)
      if (method === 'GET') return { rev: await livePulse() }
      break
    case 'schedule':
      if (method === 'GET' && a === 'month') return scheduleMonth(ctx)
      if (method === 'GET' && a === 'meta') return scheduleMeta(ctx.admin)
      break
    case 'events':
      return events(ctx, a, b)
    case 'meals':
      return meals(ctx, a, b)
    case 'timelines':
      return timelines(ctx, a, b)
    case 'clients':
      return clients(ctx, a, b)
    case 'accounts':
      return accounts(ctx, a)
    case 'phrases':
      return phrases(ctx, a)
    case 'quotes':
      return quotes(ctx, a)
    case 'dashboard':
      if (method === 'GET') return dashboard()
      break
    case 'projects':
      return projects(ctx, a, b)
    case 'tasks':
      return tasks(ctx, a, b)
    case 'notes':
      if (method === 'DELETE' && a) {
        await sql`DELETE FROM project_notes WHERE id = ${id(a)}`
        revalidatePath('/admin/projects')
        return { ok: true }
      }
      break
    case 'contracts':
      if (method === 'GET') return contracts()
      break
    case 'settings':
      return settings(ctx, a, b, path[3])
  }
  throw new ApiError(404, '없는 주소예요.')
}

// ─────────────────────────── 스케줄 · 일정

async function scheduleMonth({ query }: Ctx) {
  const { year, month } = parseYm(query.get('ym') ?? undefined)
  return { month: await buildMonth(year, month), today: todayIso() }
}

async function scheduleMeta(admin: string) {
  const [categories, statuses, list] = await Promise.all([
    sql`SELECT id, name, color, position FROM event_categories ORDER BY position, id`,
    sql`SELECT id, key, label, color, is_done, position FROM timeline_statuses ORDER BY position, id`,
    timelineList(),
  ])
  return {
    categories: categories as EventCategory[],
    statuses: statuses as TimelineStatusDef[],
    timelines: list,
    admins: adminNames(),
    me: admin,
    today: todayIso(),
  }
}

async function events({ admin, method, body, pushToken }: Ctx, a?: string, b?: string) {
  if (method === 'POST' && !a) {
    const date = s(body, 'event_date')
    if (!isDate(date)) throw new ApiError(400, '날짜를 골라 주세요.')
    const tail = SILLY_TAILS[Math.floor(Math.random() * SILLY_TAILS.length)]
    const title = s(body, 'title') || `${admin}${tail}`
    const time = s(body, 'event_time')
    const categoryId = n(body, 'category_id', 0)
    const rows = (await sql`
      INSERT INTO schedule_events (title, event_date, event_time, category_id, updated_by)
      VALUES (${title}, ${date}, ${time || null}, ${categoryId || null}, ${admin})
      RETURNING id
    `) as { id: number }[]
    revalidatePath('/admin/schedule')
    // 새 일정 푸시(보낸 기기만 빼고 팀 모두)
    after(() => notifyNewEvent({ event_date: date, event_time: time || null, title }, admin, pushToken))
    return { event: await eventById(rows[0].id) }
  }
  if (!a) throw new ApiError(404, '없는 주소예요.')
  const eventId = id(a)

  if (method === 'GET' && !b) {
    const event = await eventById(eventId)
    if (!event) throw new ApiError(404, '지워진 일정이에요.')
    return { event }
  }
  if (method === 'PATCH' && !b) {
    // 웹 autosaveEventMeta 와 같다(제목 비면 '제목 없는 일정')
    const date = s(body, 'event_date')
    if (!isDate(date)) throw new ApiError(400, '날짜를 골라 주세요.')
    const categoryId = n(body, 'category_id', 0)
    await sql`
      UPDATE schedule_events SET
        title = ${s(body, 'title') || '제목 없는 일정'},
        event_date = ${date},
        event_time = ${s(body, 'event_time') || null},
        category_id = ${categoryId || null},
        updated_at = now(),
        updated_by = ${admin}
      WHERE id = ${eventId}
    `
    revalidatePath('/admin/schedule')
    return { event: await eventById(eventId) }
  }
  if (method === 'PUT' && b === 'body') {
    // 웹 autosaveEventBody 와 같다(sanitize). 앱은 서식 없는 본문만 이 길로 저장한다.
    const html = typeof body.html === 'string' ? body.html : ''
    const clean = sanitizeHtml(html)
    const rows = (await sql`
      UPDATE schedule_events
      SET body_html = ${clean || null}, updated_at = now(), updated_by = ${admin}
      WHERE id = ${eventId}
      RETURNING to_char(updated_at, 'YYYY-MM-DD"T"HH24:MI:SS.MS') AS updated_at
    `) as { updated_at: string }[]
    return { updated_at: rows[0]?.updated_at ?? '' }
  }
  if (method === 'POST' && b === 'move') {
    const date = s(body, 'date')
    if (!isDate(date)) throw new ApiError(400, '날짜가 올바르지 않아요.')
    await sql`UPDATE schedule_events SET event_date = ${date}, updated_at = now(), updated_by = ${admin} WHERE id = ${eventId}`
    revalidatePath('/admin/schedule')
    return { ok: true }
  }
  if (method === 'DELETE' && !b) {
    await sql`DELETE FROM schedule_events WHERE id = ${eventId}`
    revalidatePath('/admin/schedule')
    return { ok: true }
  }
  throw new ApiError(404, '없는 주소예요.')
}

// ─────────────────────────── 식단

async function meals({ admin, method, body, pushToken }: Ctx, a?: string, b?: string) {
  if (method === 'POST' && !a) {
    // 웹 createMeal 과 같다
    const title = s(body, 'title')
    const date = s(body, 'meal_date')
    if (!title) throw new ApiError(400, '메뉴 이름을 적어 주세요.')
    if (!isDate(date)) throw new ApiError(400, '날짜를 골라 주세요.')
    const kcal = n(body, 'kcal', 0)
    const slot = slotOf(s(body, 'slot'))
    const rows = (await sql`
      INSERT INTO meal_entries (meal_date, slot, title, memo, image_url, kcal, created_by)
      VALUES (${date}, ${slot}, ${title}, ${ns(body, 'memo')},
              ${ns(body, 'image_url')}, ${kcal || null}, ${admin})
      RETURNING id
    `) as { id: number }[]
    revalidatePath('/admin/schedule')
    // 새 식단 푸시(웹 createMeal 과 같은 알림 — src/lib/push.ts)
    after(() => notifyNewMeal({ meal_date: date, slot, title }, admin, pushToken))
    return { id: rows[0]?.id }
  }
  if (!a) throw new ApiError(404, '없는 주소예요.')
  const mealId = id(a)

  if (method === 'PATCH' && !b) {
    const date = s(body, 'meal_date')
    if (!isDate(date)) throw new ApiError(400, '날짜를 골라 주세요.')
    const kcal = n(body, 'kcal', 0)
    await sql`
      UPDATE meal_entries SET
        meal_date = ${date},
        slot = ${slotOf(s(body, 'slot'))},
        title = ${s(body, 'title') || '이름 없는 식단'},
        memo = ${ns(body, 'memo')},
        image_url = ${ns(body, 'image_url')},
        kcal = ${kcal || null}
      WHERE id = ${mealId}
    `
    revalidatePath('/admin/schedule')
    return { ok: true }
  }
  if (method === 'POST' && b === 'move') {
    // 웹 moveMeal 과 같다 — 옮겨간 날 같은 때 식단이 있으면 맞바꾼다
    const date = s(body, 'date')
    if (!isDate(date)) throw new ApiError(400, '날짜가 올바르지 않아요.')
    const [meal] = (await sql`
      SELECT id, slot, to_char(meal_date, 'YYYY-MM-DD') AS meal_date FROM meal_entries WHERE id = ${mealId}
    `) as { id: number; slot: string; meal_date: string }[]
    if (!meal || meal.meal_date === date) return { ok: true }
    const [partner] = (await sql`
      SELECT id FROM meal_entries WHERE meal_date = ${date} AND slot = ${meal.slot} AND id <> ${mealId} ORDER BY id LIMIT 1
    `) as { id: number }[]
    if (partner) await sql`UPDATE meal_entries SET meal_date = ${meal.meal_date} WHERE id = ${partner.id}`
    await sql`UPDATE meal_entries SET meal_date = ${date} WHERE id = ${mealId}`
    revalidatePath('/admin/schedule')
    return { ok: true, swapped: !!partner }
  }
  if (method === 'DELETE' && !b) {
    await sql`DELETE FROM meal_entries WHERE id = ${mealId}`
    revalidatePath('/admin/schedule')
    return { ok: true }
  }
  void admin
  throw new ApiError(404, '없는 주소예요.')
}

// ─────────────────────────── 타임라인

async function timelines({ admin, method, body, query }: Ctx, a?: string, b?: string) {
  if (method === 'GET' && !a) {
    return { timelines: query.get('archived') === '1' ? await archivedTimelines() : await timelineList() }
  }
  if (method === 'POST' && !a) {
    const title = s(body, 'title')
    if (!title) throw new ApiError(400, '할 일을 적어 주세요.')
    const { who, color: c } = assigneeOf(ns(body, 'assignee'))
    const st = await validStatusKey(ns(body, 'status'))
    await sql`
      INSERT INTO schedule_timelines (title, assignee, status, color, created_by, done, done_at)
      VALUES (${title}, ${who}, ${st}, ${c}, ${admin},
              coalesce((SELECT is_done FROM timeline_statuses WHERE key = ${st}), false),
              CASE WHEN (SELECT is_done FROM timeline_statuses WHERE key = ${st}) THEN now() ELSE NULL END)
    `
    revalidatePath('/admin/schedule')
    return { timelines: await timelineList() }
  }
  if (!a) throw new ApiError(404, '없는 주소예요.')
  const tid = id(a)

  if (method === 'PATCH' && !b) {
    if ('title' in body) {
      const title = s(body, 'title')
      if (title) await sql`UPDATE schedule_timelines SET title = ${title} WHERE id = ${tid}`
    }
    if ('status' in body) {
      const st = await validStatusKey(ns(body, 'status'))
      await sql`
        UPDATE schedule_timelines
        SET status  = ${st},
            done    = coalesce((SELECT is_done FROM timeline_statuses WHERE key = ${st}), false),
            done_at = CASE WHEN (SELECT is_done FROM timeline_statuses WHERE key = ${st})
                           THEN coalesce(done_at, now()) ELSE NULL END
        WHERE id = ${tid}
      `
    }
    if ('assignee' in body) {
      const { who, color: c } = assigneeOf(ns(body, 'assignee'))
      await sql`UPDATE schedule_timelines SET assignee = ${who}, color = ${c} WHERE id = ${tid}`
    }
    revalidatePath('/admin/schedule')
    return { timelines: await timelineList() }
  }
  if (method === 'POST' && b === 'toggle') {
    await sql`
      UPDATE schedule_timelines t
      SET status  = CASE
            WHEN (SELECT coalesce(is_done, false) FROM timeline_statuses WHERE key = t.status) THEN NULL
            ELSE (SELECT key FROM timeline_statuses WHERE is_done ORDER BY position, id LIMIT 1) END,
          done    = CASE
            WHEN (SELECT coalesce(is_done, false) FROM timeline_statuses WHERE key = t.status) THEN false
            ELSE EXISTS (SELECT 1 FROM timeline_statuses WHERE is_done) END,
          done_at = CASE
            WHEN (SELECT coalesce(is_done, false) FROM timeline_statuses WHERE key = t.status) THEN NULL
            WHEN EXISTS (SELECT 1 FROM timeline_statuses WHERE is_done) THEN coalesce(t.done_at, now())
            ELSE t.done_at END
      WHERE t.id = ${tid}
    `
    revalidatePath('/admin/schedule')
    return { timelines: await timelineList() }
  }
  if (method === 'DELETE' && !b) {
    await sql`DELETE FROM schedule_timelines WHERE id = ${tid}`
    revalidatePath('/admin/schedule')
    return { timelines: await timelineList() }
  }
  throw new ApiError(404, '없는 주소예요.')
}

// ─────────────────────────── 계정(클라이언트 + 계정 줄)

async function accountCategories(): Promise<AccountCategory[]> {
  return (await sql`SELECT id, key, label, position FROM account_categories ORDER BY position, id`) as AccountCategory[]
}

async function clients({ method, body }: Ctx, a?: string, b?: string) {
  if (method === 'GET' && !a) {
    const [clientRows, accountRows, categories] = await Promise.all([
      sql`SELECT * FROM clients ORDER BY created_at DESC`,
      sql`SELECT id, client_id, category, label, url, username, password_enc, memo FROM client_accounts ORDER BY created_at`,
      accountCategories(),
    ])
    // 웹 /admin/clients 와 같다 — 비밀번호는 원문으로 보이도록 복호화해 내려준다(관리자 인증 화면 전용)
    const accounts: AccountView[] = (accountRows as ClientAccount[]).map(x => ({
      id: x.id,
      client_id: x.client_id,
      category: x.category,
      label: x.label,
      username: x.username,
      password: x.password_enc ? decrypt(x.password_enc) : '',
    }))
    return {
      clients: (clientRows as Client[]).map(c => ({ ...c, accounts: accounts.filter(x => x.client_id === c.id) })),
      categories,
    }
  }
  if (method === 'POST' && !a) {
    const rows = (await sql`
      INSERT INTO clients (name) VALUES (${s(body, 'name') || '이름 없는 클라이언트'}) RETURNING id
    `) as { id: number }[]
    revalidatePath('/admin/clients')
    return { id: rows[0]?.id }
  }
  if (!a) throw new ApiError(404, '없는 주소예요.')
  const cid = id(a)

  if (method === 'PATCH' && !b) {
    const name = s(body, 'name')
    if (!name) throw new ApiError(400, '이름을 적어 주세요.')
    await sql`UPDATE clients SET name = ${name}, updated_at = now() WHERE id = ${cid}`
    revalidatePath('/admin/clients')
    return { ok: true }
  }
  if (method === 'DELETE' && !b) {
    await sql`DELETE FROM clients WHERE id = ${cid}`
    revalidatePath('/admin/clients')
    return { ok: true }
  }
  if (method === 'POST' && b === 'accounts') {
    const category = s(body, 'category') || 'etc'
    const fallback = CATEGORY_LABEL[category] ?? category
    const password = s(body, 'password')
    const rows = (await sql`
      INSERT INTO client_accounts (client_id, category, label, url, username, password_enc, memo)
      VALUES (${cid}, ${category},
              coalesce((SELECT label FROM account_categories WHERE key = ${category}), ${fallback}),
              ${ns(body, 'url')}, ${ns(body, 'username')},
              ${password ? encrypt(password) : null}, ${ns(body, 'memo')})
      RETURNING id
    `) as { id: number }[]
    revalidatePath('/admin/clients')
    return { id: rows[0]?.id }
  }
  throw new ApiError(404, '없는 주소예요.')
}

async function accounts({ method, body }: Ctx, a?: string) {
  if (!a) throw new ApiError(404, '없는 주소예요.')
  const aid = id(a)
  if (method === 'PATCH') {
    // 웹 updateAccount 와 같다 — 비밀번호를 비우면 지워진다
    const category = s(body, 'category') || 'etc'
    const fallback = CATEGORY_LABEL[category] ?? category
    const password = s(body, 'password')
    await sql`
      UPDATE client_accounts SET
        category = ${category},
        label = coalesce((SELECT label FROM account_categories WHERE key = ${category}), ${fallback}),
        username = ${ns(body, 'username')},
        password_enc = ${password ? encrypt(password) : null}
      WHERE id = ${aid}
    `
    revalidatePath('/admin/clients')
    return { ok: true }
  }
  if (method === 'DELETE') {
    await sql`DELETE FROM client_accounts WHERE id = ${aid}`
    revalidatePath('/admin/clients')
    return { ok: true }
  }
  throw new ApiError(404, '없는 주소예요.')
}

// ─────────────────────────── 자주 쓰는 말

async function phrases({ admin, method, body }: Ctx, a?: string) {
  if (method === 'GET' && !a) {
    const rows = (await sql`
      SELECT id, label, body, created_by, to_char(created_at, 'YYYY-MM-DD') AS created_at,
             to_char(created_at AT TIME ZONE 'Asia/Seoul', 'YYYY-MM-DD"T"HH24:MI:SS') AS created_iso
      FROM quick_phrases ORDER BY id DESC
    `) as QuickPhrase[]
    return { phrases: rows }
  }
  if (method === 'POST' && !a) {
    const text = s(body, 'body')
    if (!text) throw new ApiError(400, '내용을 적어 주세요.')
    const rows = (await sql`
      INSERT INTO quick_phrases (label, body, created_by) VALUES (${ns(body, 'label')}, ${text}, ${admin}) RETURNING id
    `) as { id: number }[]
    revalidatePath('/admin/phrases')
    return { id: rows[0]?.id }
  }
  if (!a) throw new ApiError(404, '없는 주소예요.')
  const pid = id(a)
  if (method === 'PATCH') {
    const text = s(body, 'body')
    if (!text) throw new ApiError(400, '내용을 적어 주세요.')
    await sql`UPDATE quick_phrases SET label = ${ns(body, 'label')}, body = ${text} WHERE id = ${pid}`
    revalidatePath('/admin/phrases')
    return { ok: true }
  }
  if (method === 'DELETE') {
    await sql`DELETE FROM quick_phrases WHERE id = ${pid}`
    revalidatePath('/admin/phrases')
    return { ok: true }
  }
  throw new ApiError(404, '없는 주소예요.')
}

// ─────────────────────────── 견적함(메디니티)

const MEDINITY_STATUSES = ['new', 'contacted', 'done']

async function quotes({ admin, method, body }: Ctx, a?: string) {
  if (method === 'GET' && !a) {
    const rows = (await sql`
      SELECT id, title, clinic_name, contact_name, phone, email, memo, reference_url, selections, subtotal, total, status,
             req_status, dev,
             to_char(created_at AT TIME ZONE 'Asia/Seoul', 'YYYY-MM-DD"T"HH24:MI') AS created_at
      FROM medinity_quotes
      ORDER BY created_at DESC, id DESC
    `) as MedinityQuote[]
    return { quotes: rows, canPreview: !isRestrictedAdmin(admin) }
  }
  if (!a) throw new ApiError(404, '없는 주소예요.')
  const qid = id(a)
  if (method === 'PATCH') {
    const status = s(body, 'status')
    if (!MEDINITY_STATUSES.includes(status)) throw new ApiError(400, '상태가 올바르지 않아요.')
    await sql`UPDATE medinity_quotes SET status = ${status} WHERE id = ${qid}`
    revalidatePath('/admin/quotes')
    return { ok: true }
  }
  if (method === 'DELETE') {
    await sql`DELETE FROM medinity_quotes WHERE id = ${qid}`
    revalidatePath('/admin/quotes')
    return { ok: true }
  }
  throw new ApiError(404, '없는 주소예요.')
}

// ─────────────────────────── 대시보드

async function dashboard() {
  const [stats] = (await sql`
    SELECT
      (SELECT count(*) FROM projects WHERE status <> 'done')::int                AS active_projects,
      (SELECT count(*) FROM clients)::int                                        AS total_clients,
      (SELECT count(*) FROM project_tasks WHERE done = false)::int               AS open_tasks,
      (SELECT count(*) FROM project_tasks WHERE done = false AND due_date <= current_date)::int AS due_tasks
  `) as { active_projects: number; total_clients: number; open_tasks: number; due_tasks: number }[]
  const [projectRows, taskRows] = await Promise.all([
    sql`
      SELECT p.id, p.name, p.status, p.progress, c.name AS client_name
      FROM projects p LEFT JOIN clients c ON c.id = p.client_id
      WHERE p.status <> 'done'
      ORDER BY p.updated_at DESC
      LIMIT 6
    `,
    sql`
      SELECT t.id, t.title, to_char(t.due_date, 'YYYY-MM-DD') AS due_date, t.project_id, p.name AS project_name
      FROM project_tasks t JOIN projects p ON p.id = t.project_id
      WHERE t.done = false
      ORDER BY t.due_date ASC NULLS LAST, t.created_at ASC
      LIMIT 8
    `,
  ])
  return { stats, projects: projectRows, tasks: taskRows, today: todayIso() }
}

// ─────────────────────────── 프로젝트 · 할 일 · 메모

const PROJECT_STATUSES = ['planning', 'in_progress', 'review', 'done', 'paused']
const projectStatus = (v: string) => (PROJECT_STATUSES.includes(v) ? v : 'planning')
const dateOrNull = (b: Body, k: string) => {
  const v = s(b, k)
  return isDate(v) ? v : null
}

function revalidateProjects() {
  revalidatePath('/admin')
  revalidatePath('/admin/projects')
}

async function projects({ method, body }: Ctx, a?: string, b?: string) {
  if (method === 'GET' && !a) {
    const [projectRows, taskRows, noteRows, clientRows] = await Promise.all([
      sql`
        SELECT p.id, p.client_id, p.name, p.status, p.progress, p.description, p.created_at, p.updated_at,
               to_char(p.start_date, 'YYYY-MM-DD') AS start_date,
               to_char(p.due_date, 'YYYY-MM-DD')   AS due_date,
               c.name AS client_name
        FROM projects p LEFT JOIN clients c ON c.id = p.client_id
        ORDER BY (p.status = 'done'), p.updated_at DESC
      `,
      sql`
        SELECT id, project_id, title, done, position, to_char(due_date, 'YYYY-MM-DD') AS due_date
        FROM project_tasks ORDER BY done ASC, due_date ASC NULLS LAST, created_at ASC
      `,
      sql`SELECT id, project_id, body, to_char(created_at AT TIME ZONE 'Asia/Seoul', 'YYYY-MM-DD HH24:MI') AS created_at FROM project_notes ORDER BY created_at DESC`,
      sql`SELECT id, name FROM clients ORDER BY name`,
    ])
    const taskList = taskRows as ProjectTask[]
    const noteList = noteRows as ProjectNote[]
    return {
      projects: (projectRows as { id: number }[]).map(p => ({
        ...p,
        tasks: taskList.filter(t => t.project_id === p.id),
        notes: noteList.filter(x => x.project_id === p.id),
      })),
      clients: clientRows,
    }
  }
  if (method === 'POST' && !a) {
    const clientId = n(body, 'client_id', 0)
    const rows = (await sql`
      INSERT INTO projects (name, client_id, status, description, start_date, due_date)
      VALUES (${s(body, 'name') || '제목 없는 프로젝트'}, ${clientId || null}, ${projectStatus(s(body, 'status'))},
              ${ns(body, 'description')}, ${dateOrNull(body, 'start_date')}, ${dateOrNull(body, 'due_date')})
      RETURNING id
    `) as { id: number }[]
    revalidateProjects()
    return { id: rows[0]?.id }
  }
  if (!a) throw new ApiError(404, '없는 주소예요.')
  const pid = id(a)

  if (method === 'PATCH' && !b) {
    const progress = Math.min(100, Math.max(0, n(body, 'progress')))
    const clientId = n(body, 'client_id', 0)
    await sql`
      UPDATE projects SET
        name = ${s(body, 'name') || '제목 없는 프로젝트'},
        client_id = ${clientId || null},
        status = ${projectStatus(s(body, 'status'))},
        progress = ${progress},
        description = ${ns(body, 'description')},
        start_date = ${dateOrNull(body, 'start_date')},
        due_date = ${dateOrNull(body, 'due_date')},
        updated_at = now()
      WHERE id = ${pid}
    `
    revalidateProjects()
    return { ok: true }
  }
  if (method === 'DELETE' && !b) {
    await sql`DELETE FROM projects WHERE id = ${pid}`
    revalidateProjects()
    return { ok: true }
  }
  if (method === 'POST' && b === 'tasks') {
    const title = s(body, 'title')
    if (!title) throw new ApiError(400, '할 일을 적어 주세요.')
    await sql`INSERT INTO project_tasks (project_id, title, due_date) VALUES (${pid}, ${title}, ${dateOrNull(body, 'due_date')})`
    revalidateProjects()
    return { ok: true }
  }
  if (method === 'POST' && b === 'notes') {
    const text = s(body, 'body')
    if (!text) throw new ApiError(400, '메모를 적어 주세요.')
    await sql`INSERT INTO project_notes (project_id, body) VALUES (${pid}, ${text})`
    revalidatePath('/admin/projects')
    return { ok: true }
  }
  throw new ApiError(404, '없는 주소예요.')
}

async function tasks({ method }: Ctx, a?: string, b?: string) {
  if (!a) throw new ApiError(404, '없는 주소예요.')
  const tid = id(a)
  if (method === 'POST' && b === 'toggle') {
    await sql`UPDATE project_tasks SET done = NOT done WHERE id = ${tid}`
    revalidateProjects()
    return { ok: true }
  }
  if (method === 'DELETE' && !b) {
    await sql`DELETE FROM project_tasks WHERE id = ${tid}`
    revalidateProjects()
    return { ok: true }
  }
  throw new ApiError(404, '없는 주소예요.')
}

// ─────────────────────────── 계약서(목록만 — 문서 편집·PDF 는 웹 화면)

async function contracts() {
  const rows = (await sql`
    SELECT id, title, gap_company, dev_amount, status, kind, contract_type, payment_type,
           to_char(contract_date, 'YYYY-MM-DD') AS contract_date,
           to_char(created_at AT TIME ZONE 'Asia/Seoul', 'YYYY-MM-DD') AS created_at
    FROM contracts ORDER BY created_at DESC, id DESC
  `) as {
    id: number; title: string; gap_company: string | null; dev_amount: number; status: string; kind: string
    contract_type: string | null; payment_type: string; contract_date: string | null; created_at: string
  }[]
  return {
    contracts: rows.map(c => ({
      ...c,
      total: computeAmounts(c.dev_amount).total,
      kind_label: c.kind === 'app' ? '앱' : '홈페이지',
      type_label: TYPE_LABEL[normType(c.contract_type)],
    })),
  }
}

// ─────────────────────────── 설정

async function settings({ admin, method, body }: Ctx, a?: string, b?: string, c?: string) {
  if (method === 'GET' && !a) {
    const [categoryRows, usageRows, statusRows, statusUsageRows, acctCats, acctUsageRows, profileRows] = await Promise.all([
      sql`SELECT id, name, color, position FROM event_categories ORDER BY position, id`,
      sql`SELECT category_id, count(*)::int AS count FROM schedule_events WHERE category_id IS NOT NULL GROUP BY category_id`,
      sql`SELECT id, key, label, color, is_done, position FROM timeline_statuses ORDER BY position, id`,
      sql`SELECT status, count(*)::int AS count FROM schedule_timelines WHERE status IS NOT NULL GROUP BY status`,
      accountCategories(),
      sql`SELECT category, count(*)::int AS count FROM client_accounts GROUP BY category`,
      sql`SELECT avatar_url, position FROM admin_profiles WHERE name = ${admin}`,
    ])
    const profile = (profileRows as { avatar_url: string | null; position: string | null }[])[0]
    return {
      profile: { name: admin, avatar_url: profile?.avatar_url ?? null, position: profile?.position ?? null },
      owner: isOwnerAdmin(admin),
      categories: (categoryRows as EventCategory[]).map(x => ({
        ...x,
        usage: (usageRows as { category_id: number; count: number }[]).find(u => u.category_id === x.id)?.count ?? 0,
      })),
      statuses: (statusRows as TimelineStatusDef[]).map(x => ({
        ...x,
        usage: (statusUsageRows as { status: string; count: number }[]).find(u => u.status === x.key)?.count ?? 0,
      })),
      accountCategories: acctCats.map(x => ({
        ...x,
        usage: (acctUsageRows as { category: string; count: number }[]).find(u => u.category === x.key)?.count ?? 0,
      })),
    }
  }

  if (a === 'profile' && method === 'PATCH') {
    if ('position' in body) {
      await sql`
        INSERT INTO admin_profiles (name, position) VALUES (${admin}, ${ns(body, 'position')})
        ON CONFLICT (name) DO UPDATE SET position = EXCLUDED.position, updated_at = now()
      `
    }
    if ('avatar_url' in body) {
      await sql`
        INSERT INTO admin_profiles (name, avatar_url) VALUES (${admin}, ${ns(body, 'avatar_url')})
        ON CONFLICT (name) DO UPDATE SET avatar_url = EXCLUDED.avatar_url, updated_at = now()
      `
    }
    revalidatePath('/admin', 'layout')
    return { ok: true }
  }

  const revalidateSettings = (other: string) => {
    revalidatePath('/admin/settings')
    revalidatePath(other)
  }

  // 일정 카테고리
  if (a === 'categories') {
    if (method === 'POST' && !b) {
      const name = s(body, 'name')
      if (!name) throw new ApiError(400, '이름을 적어 주세요.')
      const rows = (await sql`SELECT coalesce(max(position), -1) + 1 AS next FROM event_categories`) as { next: number }[]
      await sql`INSERT INTO event_categories (name, color, position) VALUES (${name}, ${color(s(body, 'color'), 'blue')}, ${rows[0].next})`
      revalidateSettings('/admin/schedule')
      return { ok: true }
    }
    const cid = id(b)
    if (method === 'PATCH' && !c) {
      const name = s(body, 'name')
      if (!name) throw new ApiError(400, '이름을 적어 주세요.')
      await sql`UPDATE event_categories SET name = ${name}, color = ${color(s(body, 'color'), 'blue')} WHERE id = ${cid}`
      revalidateSettings('/admin/schedule')
      return { ok: true }
    }
    if (method === 'DELETE' && !c) {
      await sql`DELETE FROM event_categories WHERE id = ${cid}`
      revalidateSettings('/admin/schedule')
      return { ok: true }
    }
    if (method === 'POST' && c === 'move') {
      await swapPosition('event_categories', cid, s(body, 'dir') === 'up')
      revalidateSettings('/admin/schedule')
      return { ok: true }
    }
  }

  // 타임라인 상태 태그
  if (a === 'statuses') {
    if (method === 'POST' && !b) {
      const label = s(body, 'label')
      if (!label) throw new ApiError(400, '이름을 적어 주세요.')
      const rows = (await sql`SELECT coalesce(max(position), -1) + 1 AS next FROM timeline_statuses`) as { next: number }[]
      await sql`
        INSERT INTO timeline_statuses (key, label, color, is_done, position)
        VALUES (gen_random_uuid()::text, ${label}, ${color(s(body, 'color'), 'gray')}, ${body.is_done === true}, ${rows[0].next})
      `
      revalidateSettings('/admin/schedule')
      return { ok: true }
    }
    const sid = id(b)
    if (method === 'PATCH' && !c) {
      const label = s(body, 'label')
      if (!label) throw new ApiError(400, '이름을 적어 주세요.')
      await sql`
        UPDATE timeline_statuses SET label = ${label}, color = ${color(s(body, 'color'), 'gray')}, is_done = ${body.is_done === true}
        WHERE id = ${sid}
      `
      revalidateSettings('/admin/schedule')
      return { ok: true }
    }
    if (method === 'DELETE' && !c) {
      await sql`
        UPDATE schedule_timelines SET status = NULL, done = false, done_at = NULL
        WHERE status = (SELECT key FROM timeline_statuses WHERE id = ${sid})
      `
      await sql`DELETE FROM timeline_statuses WHERE id = ${sid}`
      revalidateSettings('/admin/schedule')
      return { ok: true }
    }
    if (method === 'POST' && c === 'move') {
      await swapPosition('timeline_statuses', sid, s(body, 'dir') === 'up')
      revalidateSettings('/admin/schedule')
      return { ok: true }
    }
  }

  // 계정 종류
  if (a === 'account-categories') {
    if (method === 'POST' && !b) {
      const label = s(body, 'label')
      if (!label) throw new ApiError(400, '이름을 적어 주세요.')
      const rows = (await sql`SELECT coalesce(max(position), -1) + 1 AS next FROM account_categories`) as { next: number }[]
      await sql`INSERT INTO account_categories (key, label, position) VALUES (gen_random_uuid()::text, ${label}, ${rows[0].next})`
      revalidateSettings('/admin/clients')
      return { ok: true }
    }
    const kid = id(b)
    if (method === 'PATCH' && !c) {
      const label = s(body, 'label')
      if (!label) throw new ApiError(400, '이름을 적어 주세요.')
      await sql`UPDATE account_categories SET label = ${label} WHERE id = ${kid}`
      await sql`UPDATE client_accounts SET label = ${label} WHERE category = (SELECT key FROM account_categories WHERE id = ${kid})`
      revalidateSettings('/admin/clients')
      return { ok: true }
    }
    if (method === 'DELETE' && !c) {
      await sql`
        UPDATE client_accounts
        SET category = 'etc', label = coalesce((SELECT label FROM account_categories WHERE key = 'etc'), '기타')
        WHERE category = (SELECT key FROM account_categories WHERE id = ${kid})
          AND EXISTS (SELECT 1 FROM account_categories WHERE key = 'etc' AND id <> ${kid})
      `
      await sql`DELETE FROM account_categories WHERE id = ${kid}`
      revalidateSettings('/admin/clients')
      return { ok: true }
    }
    if (method === 'POST' && c === 'move') {
      await swapPosition('account_categories', kid, s(body, 'dir') === 'up')
      revalidateSettings('/admin/clients')
      return { ok: true }
    }
  }
  throw new ApiError(404, '없는 주소예요.')
}

/** 설정 목록 순서 위/아래 — 이웃과 position 을 맞바꾼다(웹 move* 액션과 같음). 표 이름은 고정 목록만. */
async function swapPosition(table: 'event_categories' | 'timeline_statuses' | 'account_categories', rowId: number, up: boolean) {
  const q = (text: string, params: unknown[]) => sql.query(text, params) as unknown as Promise<{ id: number; position: number }[]>
  const [cur] = await q(`SELECT id, position FROM ${table} WHERE id = $1`, [rowId])
  if (!cur) return
  const [neighbor] = up
    ? await q(`SELECT id, position FROM ${table} WHERE position < $1 ORDER BY position DESC LIMIT 1`, [cur.position])
    : await q(`SELECT id, position FROM ${table} WHERE position > $1 ORDER BY position ASC LIMIT 1`, [cur.position])
  if (!neighbor) return
  await q(`UPDATE ${table} SET position = $1 WHERE id = $2`, [neighbor.position, cur.id])
  await q(`UPDATE ${table} SET position = $1 WHERE id = $2`, [cur.position, neighbor.id])
}
