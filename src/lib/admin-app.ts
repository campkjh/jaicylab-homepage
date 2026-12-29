import 'server-only'
import { revalidatePath } from 'next/cache'
import { after } from 'next/server'
import { sql, ensureSchema } from './db'
import { staffNames } from './auth'
import { isOwnerAdmin, isRestrictedAdmin } from './session'
import { encrypt, decrypt } from './crypto'
import { sanitizeHtml } from './sanitize'
import { buildMonth, parseYm, todayIso } from './calendar'
import { leaveOf, leaveReport, leaveYear, paintLeave } from './leave'
import { NOT_LEAVE, leaveTitle } from './leave-who'
import { aiReady, sortAccounts, type SortFolder, type SortImage } from './account-sort'
import { CONTRACT_CHAPTERS, FEE_GUIDE, STATEMENT_PARAGRAPHS, pledge } from './contract-content'
import {
  ALL_DEFAULT_TITLES,
  DEFAULT_MM_RATE,
  DEFAULT_SCHEDULE,
  PROVIDER,
  TYPE_LABEL,
  TYPE_PERIOD,
  TYPE_WARRANTY,
  computeAmounts,
  computeManMonth,
  computeSchedule,
  contractSubject,
  contractTitle,
  emptyDraft,
  formatContractDate,
  interpolate,
  normType,
} from './contract-template'
import { accessLog } from './access-log'
import { endDateOf, isDay } from './event-span'
import { notifyNewEvent, notifyNewMeal } from './push'
import { livePulse } from './admin-live'
import {
  CATEGORY_LABEL,
  type AccountCategory,
  type AccountView,
  type Client,
  type ClientAccount,
  type Contract,
  type ContractFolder,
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
const isDate = isDay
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
           to_char(e.end_date, 'YYYY-MM-DD')   AS end_date,
           to_char(e.event_time, 'HH24:MI')    AS event_time,
           to_char(e.updated_at AT TIME ZONE 'Asia/Seoul', 'YYYY-MM-DD"T"HH24:MI:SS.MS') AS updated_at,
           e.leave_of, c.name AS category_name, coalesce(c.color, 'gray') AS color
    FROM schedule_events e LEFT JOIN event_categories c ON c.id = e.category_id
    WHERE e.id = ${eventId}
  `) as ScheduleEvent[]
  return rows[0] ? paintLeave(rows[0]) : null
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
  const names = staffNames()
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
      if (method === 'GET' && a === 'report') return { report: await leaveReport(Number(ctx.query.get('year')) || Number(todayIso().slice(0, 4)), todayIso()) }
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
    case 'workspace':
      if (method === 'GET') return workspace()
      break
    case 'contracts':
      return contracts(ctx, a, b)
    case 'contract-folders':
      return contractFolders(ctx, a)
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
    admins: staffNames(),
    leave: await leaveYear(Number(todayIso().slice(0, 4))),
    me: admin,
    today: todayIso(),
  }
}

async function events({ admin, method, body, pushToken }: Ctx, a?: string, b?: string) {
  if (method === 'POST' && !a) {
    const date = s(body, 'event_date')
    if (!isDate(date)) throw new ApiError(400, '날짜를 골라 주세요.')
    const tail = SILLY_TAILS[Math.floor(Math.random() * SILLY_TAILS.length)]
    const leave = leaveOf(s(body, 'leave_of'))
    const title = s(body, 'title') || (leave && leave !== NOT_LEAVE ? leaveTitle(leave.split(',')) : `${admin}${tail}`)
    const time = s(body, 'event_time')
    const end = endDateOf(date, s(body, 'end_date'))
    const categoryId = n(body, 'category_id', 0)
    const rows = (await sql`
      INSERT INTO schedule_events (title, event_date, end_date, event_time, category_id, leave_of, updated_by)
      VALUES (${title}, ${date}, ${end}, ${time || null}, ${categoryId || null}, ${leave}, ${admin})
      RETURNING id
    `) as { id: number }[]
    revalidatePath('/admin/schedule')
    // 새 일정 푸시(보낸 기기만 빼고 팀 모두)
    after(() => notifyNewEvent({ event_date: date, end_date: end, event_time: time || null, title }, admin, pushToken))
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
    // 종료일을 모르는 옛 앱(1.1.0 이하)은 end_date 를 안 보낸다 → 띠 길이를 지키며 시작일만 옮긴다
    const knowsEnd = 'end_date' in body
    const end = endDateOf(date, s(body, 'end_date'))
    await sql`
      UPDATE schedule_events SET
        title = ${s(body, 'title') || '제목 없는 일정'},
        end_date = CASE WHEN ${knowsEnd}::boolean THEN ${end}::date ELSE end_date + (${date}::date - event_date) END,
        event_date = ${date},
        event_time = ${s(body, 'event_time') || null},
        category_id = ${categoryId || null},
        leave_of = CASE WHEN ${'leave_of' in body}::boolean THEN ${leaveOf(s(body, 'leave_of'))} ELSE leave_of END,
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
      RETURNING to_char(updated_at AT TIME ZONE 'Asia/Seoul', 'YYYY-MM-DD"T"HH24:MI:SS.MS') AS updated_at
    `) as { updated_at: string }[]
    return { updated_at: rows[0]?.updated_at ?? '' }
  }
  if (method === 'POST' && b === 'move') {
    const date = s(body, 'date')
    if (!isDate(date)) throw new ApiError(400, '날짜가 올바르지 않아요.')
    // date = 새 시작일. 여러 날 일정은 길이를 그대로 두고 통째로 움직인다(웹 moveEvent 와 같다)
    await sql`
      UPDATE schedule_events
      SET end_date = end_date + (${date}::date - event_date), event_date = ${date}, updated_at = now(), updated_by = ${admin}
      WHERE id = ${eventId}
    `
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

/** 계정 폴더(= clients) + 안의 계정들. 순서를 손댄 적 없는 폴더(position null)는 맨 위에 최근 것부터. */
async function clientList() {
  const [clientRows, accountRows, categories] = await Promise.all([
    sql`SELECT * FROM clients ORDER BY position ASC NULLS FIRST, created_at DESC`,
    sql`SELECT id, client_id, category, label, url, username, password_enc, memo FROM client_accounts ORDER BY created_at`,
    accountCategories(),
  ])
  // 웹 /admin/clients 와 같다 — 비밀번호는 원문으로 보이도록 복호화해 내려준다(관리자 인증 화면 전용)
  const accounts: (AccountView & { url: string | null; memo: string | null })[] = (accountRows as ClientAccount[]).map(x => ({
    id: x.id,
    client_id: x.client_id,
    category: x.category,
    label: x.label,
    username: x.username,
    password: x.password_enc ? decrypt(x.password_enc) : '',
    url: x.url,
    memo: x.memo,
  }))
  return {
    clients: (clientRows as Client[]).map(c => ({ ...c, accounts: accounts.filter(x => x.client_id === c.id) })),
    categories,
  }
}

async function clients({ method, body }: Ctx, a?: string, b?: string) {
  if (method === 'GET' && !a) return clientList()
  if (method === 'POST' && !a) {
    const rows = (await sql`
      INSERT INTO clients (name, color) VALUES (${s(body, 'name') || '이름 없는 클라이언트'}, ${folderColor(body)}) RETURNING id
    `) as { id: number }[]
    revalidatePath('/admin/clients')
    return { id: rows[0]?.id }
  }
  if (method === 'POST' && a === 'order') {
    await saveOrder('clients', body)
    revalidatePath('/admin/clients')
    return { ok: true }
  }
  if (!a) throw new ApiError(404, '없는 주소예요.')
  const cid = id(a)

  if (method === 'PATCH' && !b) {
    const name = s(body, 'name')
    if ('name' in body || !('color' in body)) {
      if (!name) throw new ApiError(400, '이름을 적어 주세요.')
      await sql`UPDATE clients SET name = ${name}, updated_at = now() WHERE id = ${cid}`
    }
    if ('color' in body) await sql`UPDATE clients SET color = ${folderColor(body)}, updated_at = now() WHERE id = ${cid}`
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

/** AI 칸: 대충 적은 글·사진 → 나눠서 바로 넣는다. 넣은 줄 번호를 돌려줘 화면이 되돌릴 수 있다. */
async function sortIn(body: Body) {
  const text = s(body, 'text').slice(0, 20_000)
  const images = (Array.isArray(body.images) ? body.images : []).slice(0, 6).flatMap((x): SortImage[] => {
    const v = x as Partial<SortImage>
    return typeof v?.data === 'string' && ['image/jpeg', 'image/png', 'image/webp'].includes(v.media_type ?? '') ? [v as SortImage] : []
  })
  // 기기가 사진에서 읽은 글자(맥·아이폰) — AI 열쇠가 없을 때 이걸로 나눈다
  const seen = s(body, 'seen').slice(0, 20_000)
  if (!text && !images.length && !seen) throw new ApiError(400, '글이나 사진을 넣어 주세요.')
  const [folderRows, categories] = await Promise.all([sql`SELECT id, name FROM clients ORDER BY position ASC NULLS FIRST, created_at DESC`, accountCategories()])
  const folders = folderRows as SortFolder[]
  const current = folders.find(f => f.id === n(body, 'client_id', 0))?.name ?? null
  if (!aiReady() && !text && !seen) throw new ApiError(400, '사진을 읽으려면 AI 열쇠가 필요해요. 글로 붙여 넣어 주세요.')
  const { items, by } = await sortAccounts({ text: aiReady() && images.length ? text : [text, seen].filter(Boolean).join('\n'), images, folders, categories, current })
  if (!items.length) throw new ApiError(422, '계정을 찾지 못했어요. 아이디나 비밀번호가 보이게 넣어 주세요.')

  const byName = new Map(folders.map(f => [f.name, f.id]))
  const made: number[] = []
  const added: { id: number; client_id: number; folder: string }[] = []
  for (const x of items.slice(0, 50)) {
    let to = byName.get(x.folder)
    if (!to) {
      const [row] = (await sql`INSERT INTO clients (name, color) VALUES (${x.folder}, 'blue') RETURNING id`) as { id: number }[]
      to = row.id
      made.push(to)
      byName.set(x.folder, to)
    }
    const label = categories.find(c => c.key === x.category)?.label ?? CATEGORY_LABEL[x.category] ?? x.category
    const [row] = (await sql`
      INSERT INTO client_accounts (client_id, category, label, url, username, password_enc, memo)
      VALUES (${to}, ${x.category}, ${label}, ${x.url || null}, ${x.username || null}, ${x.password ? encrypt(x.password) : null}, ${x.memo || null})
      RETURNING id
    `) as { id: number }[]
    added.push({ id: row.id, client_id: to, folder: x.folder })
  }
  revalidatePath('/admin/clients')
  return { added, made, by }
}

async function accounts({ method, body }: Ctx, a?: string) {
  if (method === 'POST' && a === 'sort') return sortIn(body)
  if (method === 'POST' && a === 'unsort') {
    const list = (key: string) => (Array.isArray(body[key]) ? (body[key] as unknown[]) : []).map(Number).filter(Number.isInteger)
    await sql`DELETE FROM client_accounts WHERE id = ANY(${list('ids')}::int[])`
    // 같이 만든 폴더는 그 사이 다른 계정이 안 들어왔을 때만
    await sql`DELETE FROM clients c WHERE id = ANY(${list('made')}::int[]) AND NOT EXISTS (SELECT 1 FROM client_accounts a WHERE a.client_id = c.id)`
    revalidatePath('/admin/clients')
    return { ok: true }
  }
  if (!a) throw new ApiError(404, '없는 주소예요.')
  const aid = id(a)
  if (method === 'PATCH') {
    // 보낸 칸만 고친다(누르는 대로 저장). 비밀번호를 비워서 보내면 지워진다. 옛 앱은 종류·아이디·비번을 늘 다 보낸다.
    const row: Record<string, unknown> = {}
    if ('client_id' in body) {
      const to = id(s(body, 'client_id'))
      const [folder] = (await sql`SELECT 1 FROM clients WHERE id = ${to}`) as unknown[]
      if (!folder) throw new ApiError(404, '옮길 폴더가 없어요.')
      row.client_id = to
    }
    if ('category' in body) {
      const category = s(body, 'category') || 'etc'
      const [cat] = (await sql`SELECT label FROM account_categories WHERE key = ${category}`) as { label: string }[]
      row.category = category
      row.label = cat?.label ?? CATEGORY_LABEL[category] ?? category
    }
    if ('username' in body) row.username = ns(body, 'username')
    if ('password' in body) row.password_enc = s(body, 'password') ? encrypt(s(body, 'password')) : null
    if ('url' in body) row.url = ns(body, 'url')
    if ('memo' in body) row.memo = ns(body, 'memo')
    await updateRow('client_accounts', aid, row)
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

// ─────────────────────────── 워크스페이스(폴더) · 계약서(앱은 전부 네이티브 — 문서 재료는 contracts/:id/doc)

/** 칸 이름은 코드에 적힌 것만 온다(사용자 글이 칸 이름이 되는 일 없음). 빈 묶음이면 아무 일도 안 한다. */
async function updateRow(table: 'contracts' | 'contract_folders' | 'client_accounts', rowId: number, row: Record<string, unknown>, touch = false) {
  const keys = Object.keys(row)
  if (!keys.length) return
  const sets = keys.map((k, i) => `${k} = $${i + 2}`)
  if (touch) sets.push('updated_at = now()')
  await sql.query(`UPDATE ${table} SET ${sets.join(', ')} WHERE id = $1`, [rowId, ...Object.values(row)])
}

/** 폴더 순서 — ids 차례대로 0, 1, 2… */
async function saveOrder(table: 'clients' | 'contract_folders', body: Body) {
  const ids = (Array.isArray(body.ids) ? body.ids : []).filter((v): v is number => Number.isInteger(v)).slice(0, 1000)
  if (!ids.length) throw new ApiError(400, '순서가 비어 있어요.')
  await sql.query(
    `UPDATE ${table} AS t SET position = o.n - 1 FROM unnest($1::int[]) WITH ORDINALITY AS o(id, n) WHERE t.id = o.id AND t.position IS DISTINCT FROM o.n - 1`,
    [ids],
  )
}

const folderColor = (b: Body) => color(s(b, 'color'), 'blue')

/** 앱 워크스페이스 한 화면 — 계약서 폴더·계약서 목록·계정 폴더(안의 계정까지) */
async function workspace() {
  const [folders, list, accountsSide] = await Promise.all([
    sql`SELECT id, name, color, position FROM contract_folders ORDER BY position ASC NULLS FIRST, created_at DESC`,
    contractList(),
    clientList(),
  ])
  return { folders: folders as ContractFolder[], contracts: list, ...accountsSide }
}

async function contractFolders({ admin, method, body }: Ctx, a?: string) {
  if (method === 'POST' && !a) {
    const name = s(body, 'name')
    if (!name) throw new ApiError(400, '폴더 이름을 적어 주세요.')
    const rows = (await sql`
      INSERT INTO contract_folders (name, color, created_by) VALUES (${name}, ${folderColor(body)}, ${admin}) RETURNING id
    `) as { id: number }[]
    return { id: rows[0]?.id }
  }
  if (method === 'POST' && a === 'order') {
    await saveOrder('contract_folders', body)
    return { ok: true }
  }
  if (!a) throw new ApiError(404, '없는 주소예요.')
  const fid = id(a)
  if (method === 'PATCH') {
    const row: Record<string, unknown> = {}
    if ('name' in body) {
      row.name = s(body, 'name')
      if (!row.name) throw new ApiError(400, '폴더 이름을 적어 주세요.')
    }
    if ('color' in body) row.color = folderColor(body)
    await updateRow('contract_folders', fid, row)
    return { ok: true }
  }
  if (method === 'DELETE') {
    // 안의 계약서는 지우지 않는다 — folder_id 가 비워져 '폴더 없음'으로
    await sql`DELETE FROM contract_folders WHERE id = ${fid}`
    return { ok: true }
  }
  throw new ApiError(404, '없는 주소예요.')
}

const CONTRACT_TEXTS = [
  'gap_company', 'gap_address', 'gap_biz_no', 'gap_phone', 'gap_ceo',
  'deposit', 'deposit_type', 'payment_terms', 'penalty_rate', 'period', 'warranty', 'account',
] as const

async function contractById(contractId: number) {
  const rows = (await sql`
    SELECT id, folder_id, client_id, title, kind, contract_type, payment_type, status, dev_amount,
           gap_company, gap_address, gap_biz_no, gap_phone, gap_ceo,
           deposit, deposit_type, payment_terms, penalty_rate, period, warranty, account,
           payment_schedule, manmonth_rate, roles, tech_stack, special_terms,
           to_char(contract_date, 'YYYY-MM-DD') AS contract_date,
           to_char(updated_at AT TIME ZONE 'Asia/Seoul', 'YYYY-MM-DD"T"HH24:MI') AS updated_at
    FROM contracts WHERE id = ${contractId}
  `) as Contract[]
  const c = rows[0]
  if (!c) throw new ApiError(404, '지워진 계약서예요.')
  const { vat, total } = computeAmounts(c.dev_amount)
  const mm = computeManMonth(c.dev_amount, c.manmonth_rate ?? DEFAULT_MM_RATE, c.roles ?? [])
  return {
    ...c,
    vat,
    total,
    // 계산은 서버 한 곳에서 — 앱은 받은 금액을 그대로 보여 준다
    schedule_amounts: computeSchedule(c.dev_amount, c.payment_schedule ?? []).map(x => x.amount),
    role_costs: mm.rows.map(r => ({ mm: r.mm, cost: r.laborCost })),
    total_mm: mm.totalMM,
  }
}

/** 앱이 A4 문서(PDF)를 그릴 재료 — 문구·금액은 웹 ContractDocument 와 같은 곳에서 나온다 */
async function contractDoc(contractId: number) {
  const c = await contractById(contractId)
  const subject = contractSubject(c.kind, c.contract_type)
  const mm = computeManMonth(c.dev_amount, c.manmonth_rate ?? DEFAULT_MM_RATE, c.roles ?? [])
  return {
    contract: c,
    provider: PROVIDER,
    schedule: c.payment_type === 'installment' ? computeSchedule(c.dev_amount, c.payment_schedule ?? []) : [],
    date: formatContractDate(c.contract_date),
    fee_guide: FEE_GUIDE,
    pledge: pledge(c.gap_company),
    statement: STATEMENT_PARAGRAPHS,
    chapters: CONTRACT_CHAPTERS.map(ch => ({
      ...ch,
      articles: ch.articles.map(x => ({ ...x, clauses: x.clauses.map(t => interpolate(t, c.dev_amount, subject)) })),
    })),
    manmonth: { rows: mm.rows, total_mm: mm.totalMM, total: mm.totalLabor },
    tech_stack: (c.tech_stack ?? []).filter(t => t.trim()),
    terms: (c.special_terms ?? []).filter(t => (t.title || t.body).trim()),
  }
}

const rowsOf = (b: Body, k: string): Record<string, unknown>[] =>
  (Array.isArray(b[k]) ? b[k] : []).filter((v): v is Record<string, unknown> => !!v && typeof v === 'object').slice(0, 100)
const percent = (v: unknown) => Math.min(100, Math.max(0, Number(v) || 0))

async function folderIdOf(body: Body): Promise<number | null> {
  const fid = n(body, 'folder_id', 0)
  if (!fid) return null
  const rows = (await sql`SELECT 1 FROM contract_folders WHERE id = ${fid}`) as unknown[]
  if (!rows.length) throw new ApiError(404, '옮길 폴더가 없어요.')
  return fid
}

async function contracts({ method, body }: Ctx, a?: string, b?: string) {
  if (method === 'GET' && !a) return { contracts: await contractList() }
  if (method === 'POST' && !a) {
    // 웹 '새 계약서'와 같은 기본값으로 바로 만들어 두고 앱에서 채운다
    const d = emptyDraft()
    const rows = (await sql`
      INSERT INTO contracts
        (folder_id, kind, contract_type, payment_type, payment_schedule, manmonth_rate, roles, tech_stack, title, gap_company,
         deposit, deposit_type, payment_terms, penalty_rate, period, warranty, account)
      VALUES
        (${await folderIdOf(body)}, ${d.kind}, ${d.contract_type}, ${d.payment_type}, ${JSON.stringify(d.payment_schedule)}::jsonb, ${d.manmonth_rate},
         ${JSON.stringify(d.roles)}::jsonb, ${JSON.stringify(d.tech_stack)}::jsonb, ${d.title}, ${s(body, 'gap_company')},
         ${d.deposit}, ${d.deposit_type}, ${d.payment_terms}, ${d.penalty_rate}, ${d.period}, ${d.warranty}, ${d.account})
      RETURNING id
    `) as { id: number }[]
    revalidatePath('/admin/contracts')
    return { contract: await contractById(rows[0].id) }
  }
  if (!a) throw new ApiError(404, '없는 주소예요.')
  const cid = id(a)
  if (method === 'GET') return b === 'doc' ? contractDoc(cid) : { contract: await contractById(cid) }
  if (method === 'PATCH') {
    // 보낸 칸만 고친다(누르는 대로 저장)
    const row: Record<string, unknown> = {}
    if ('folder_id' in body) row.folder_id = await folderIdOf(body)
    for (const k of CONTRACT_TEXTS) if (k in body) row[k] = s(body, k)
    if ('title' in body) row.title = s(body, 'title') || contractTitle(null, null)
    if ('dev_amount' in body) row.dev_amount = Math.min(2_000_000_000, Math.max(0, n(body, 'dev_amount')))
    if ('contract_date' in body) row.contract_date = dateOrNull(body, 'contract_date')
    if ('status' in body) row.status = s(body, 'status') === 'signed' ? 'signed' : 'draft'
    if ('manmonth_rate' in body) row.manmonth_rate = Math.min(2_000_000_000, Math.max(1, n(body, 'manmonth_rate', DEFAULT_MM_RATE)))
    if ('payment_schedule' in body) {
      row.payment_schedule = JSON.stringify(rowsOf(body, 'payment_schedule').map(x => ({ label: String(x.label ?? ''), percent: percent(x.percent) })))
    }
    if ('roles' in body) {
      row.roles = JSON.stringify(
        rowsOf(body, 'roles').map(x => ({
          role: String(x.role ?? ''),
          grade: String(x.grade ?? ''),
          headcount: Math.max(0, Number(x.headcount) || 0),
          participation: percent(x.participation),
          weight: percent(x.weight),
        })),
      )
    }
    if ('tech_stack' in body) {
      row.tech_stack = JSON.stringify((Array.isArray(body.tech_stack) ? body.tech_stack : []).map(t => String(t).trim()).filter(Boolean).slice(0, 100))
    }
    if ('special_terms' in body) {
      row.special_terms = JSON.stringify(rowsOf(body, 'special_terms').map(x => ({ title: String(x.title ?? ''), body: String(x.body ?? '') })))
    }
    if ('client_id' in body) {
      // 고객 고르기 = 그 고객 정보로 갑 칸을 채운다(웹 pickClient 와 같다)
      const clientId = n(body, 'client_id', 0)
      row.client_id = clientId || null
      if (clientId) {
        const [c] = (await sql`
          SELECT name, company, business_number, ceo_name, address, phone FROM clients WHERE id = ${clientId}
        `) as Pick<Client, 'name' | 'company' | 'business_number' | 'ceo_name' | 'address' | 'phone'>[]
        if (!c) throw new ApiError(404, '없는 고객이에요.')
        Object.assign(row, {
          gap_company: c.company || c.name || '',
          gap_address: c.address || '',
          gap_biz_no: c.business_number || '',
          gap_phone: c.phone || '',
          gap_ceo: c.ceo_name || '',
        })
      }
    }
    if ('payment_type' in body) {
      row.payment_type = s(body, 'payment_type') === 'installment' ? 'installment' : 'lump'
      if (row.payment_type === 'installment') {
        await sql`UPDATE contracts SET payment_schedule = ${JSON.stringify(DEFAULT_SCHEDULE)}::jsonb WHERE id = ${cid} AND jsonb_array_length(payment_schedule) = 0`
      }
    }
    if ('kind' in body || 'contract_type' in body) {
      // 분야·종류가 바뀌면 손대지 않은(기본값 그대로인) 계약명·기간·보증만 새 기본값으로(웹 applyCombo 와 같다)
      const [cur] = (await sql`SELECT kind, contract_type, title, period, warranty FROM contracts WHERE id = ${cid}`) as {
        kind: string; contract_type: string; title: string; period: string | null; warranty: string | null
      }[]
      if (!cur) throw new ApiError(404, '지워진 계약서예요.')
      const kind = 'kind' in body ? (s(body, 'kind') === 'app' ? 'app' : 'homepage') : cur.kind
      const type = normType('contract_type' in body ? s(body, 'contract_type') : cur.contract_type)
      const untouched = (v: string | null, defaults: readonly string[]) => !v?.trim() || defaults.includes(v)
      row.kind = kind
      row.contract_type = type
      if (untouched(cur.title, ALL_DEFAULT_TITLES)) row.title = contractTitle(kind, type)
      if (untouched(cur.period, Object.values(TYPE_PERIOD))) row.period = TYPE_PERIOD[type]
      if (untouched(cur.warranty, Object.values(TYPE_WARRANTY))) row.warranty = TYPE_WARRANTY[type]
    }
    await updateRow('contracts', cid, row, true)
    revalidatePath('/admin/contracts')
    revalidatePath(`/admin/contracts/${cid}`)
    return { contract: await contractById(cid) }
  }
  if (method === 'DELETE') {
    await sql`DELETE FROM contracts WHERE id = ${cid}`
    revalidatePath('/admin/contracts')
    return { ok: true }
  }
  throw new ApiError(404, '없는 주소예요.')
}

async function contractList() {
  const rows = (await sql`
    SELECT id, folder_id, title, gap_company, dev_amount, status, kind, contract_type, payment_type,
           to_char(contract_date, 'YYYY-MM-DD') AS contract_date,
           to_char(created_at AT TIME ZONE 'Asia/Seoul', 'YYYY-MM-DD') AS created_at
    FROM contracts ORDER BY created_at DESC, id DESC
  `) as {
    id: number; folder_id: number | null; title: string; gap_company: string | null; dev_amount: number; status: string; kind: string
    contract_type: string | null; payment_type: string; contract_date: string | null; created_at: string
  }[]
  return rows.map(c => ({
    ...c,
    total: computeAmounts(c.dev_amount).total,
    kind_label: c.kind === 'app' ? '앱' : '홈페이지',
    type_label: TYPE_LABEL[normType(c.contract_type)],
  }))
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

  if (a === 'access' && method === 'GET') {
    if (!isOwnerAdmin(admin)) throw new ApiError(403, '대표만 볼 수 있어요.')
    return accessLog()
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
