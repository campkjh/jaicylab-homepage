import 'server-only'
import crypto from 'node:crypto'
import http2 from 'node:http2'
import { sql } from './db'
import { adminNames } from './auth'

// 팀 어드민 iOS 푸시(APNs 직접). 앱이 로그인 뒤 기기 토큰을 /api/admin/push/register 로 올리고,
// 새 식단·새 견적서·팀원 가입 신청 때 여기서 보낸다.
// 환경변수: APNS_KEY_ID · APNS_PRIVATE_KEY(.p8 본문, 줄바꿈은 \n 으로 넣어도 됨) · APNS_TEAM_ID(기본 M575VS828L) · APNS_TOPIC(기본 com.jaicylab.app)
// 개발 빌드(sandbox 토큰)는 APNS_SANDBOX_KEY_ID · APNS_SANDBOX_PRIVATE_KEY 로 서명(없으면 위 키로). Apple 은 앱 전용(topic) 키를 환경별로 따로 만든다.
// 키가 없으면 조용히 건너뛴다(로그만).

export type PushEnv = 'production' | 'sandbox'

let ready: Promise<void> | null = null
function ensureDeviceSchema(): Promise<void> {
  if (!ready) {
    ready = (async () => {
      await sql.query(`CREATE TABLE IF NOT EXISTS admin_devices (
        token      text PRIMARY KEY,
        name       text NOT NULL,
        env        text NOT NULL DEFAULT 'production',
        created_at timestamptz NOT NULL DEFAULT now(),
        updated_at timestamptz NOT NULL DEFAULT now()
      )`)
      await sql.query(`CREATE INDEX IF NOT EXISTS admin_devices_name ON admin_devices (name)`)
    })().catch(err => {
      ready = null
      throw err
    })
  }
  return ready
}

export async function registerDevice(name: string, token: string, env: PushEnv): Promise<void> {
  await ensureDeviceSchema()
  await sql`
    INSERT INTO admin_devices (token, name, env) VALUES (${token}, ${name}, ${env})
    ON CONFLICT (token) DO UPDATE SET name = EXCLUDED.name, env = EXCLUDED.env, updated_at = now()`
}

export async function unregisterDevice(token: string): Promise<void> {
  await ensureDeviceSchema()
  await sql`DELETE FROM admin_devices WHERE token = ${token}`
}

// MARK: APNs

type Device = { token: string; name: string; env: PushEnv }

const jwtCache: Partial<Record<PushEnv, { at: number; value: string }>> = {}
function providerToken(env: PushEnv): string | null {
  const sandbox = env === 'sandbox' && process.env.APNS_SANDBOX_KEY_ID && process.env.APNS_SANDBOX_PRIVATE_KEY
  const keyId = sandbox ? process.env.APNS_SANDBOX_KEY_ID : process.env.APNS_KEY_ID
  const raw = sandbox ? process.env.APNS_SANDBOX_PRIVATE_KEY : process.env.APNS_PRIVATE_KEY
  if (!keyId || !raw) return null
  const cached = jwtCache[env]
  if (cached && Date.now() - cached.at < 45 * 60_000) return cached.value
  const teamId = process.env.APNS_TEAM_ID || 'M575VS828L'
  const enc = (o: object) => Buffer.from(JSON.stringify(o)).toString('base64url')
  const head = `${enc({ alg: 'ES256', kid: keyId })}.${enc({ iss: teamId, iat: Math.floor(Date.now() / 1000) })}`
  const key = crypto.createPrivateKey(raw.replace(/\\n/g, '\n').trim())
  const sig = crypto.sign('sha256', Buffer.from(head), { key, dsaEncoding: 'ieee-p1363' }).toString('base64url')
  jwtCache[env] = { at: Date.now(), value: `${head}.${sig}` }
  return jwtCache[env]!.value
}

function sendBatch(env: PushEnv, devices: Device[], payload: object, jwt: string): Promise<string[]> {
  const host = env === 'sandbox' ? 'https://api.sandbox.push.apple.com' : 'https://api.push.apple.com'
  const topic = process.env.APNS_TOPIC || 'com.jaicylab.app'
  const body = JSON.stringify(payload)
  return new Promise(resolve => {
    const dead: string[] = []
    let left = devices.length
    if (!left) return resolve(dead)
    const client = http2.connect(host)
    const done = () => {
      if (--left === 0) {
        client.close()
        resolve(dead)
      }
    }
    client.on('error', err => {
      console.error('[push] connect', err)
      client.destroy()
      resolve(dead)
    })
    for (const d of devices) {
      const req = client.request({
        ':method': 'POST',
        ':path': `/3/device/${d.token}`,
        authorization: `bearer ${jwt}`,
        'apns-topic': topic,
        'apns-push-type': 'alert',
        'apns-priority': '10',
        'content-type': 'application/json',
      })
      let status = 0
      let text = ''
      req.setTimeout(10_000, () => req.close())
      req.on('response', h => (status = Number(h[':status'])))
      req.on('data', c => (text += c))
      req.on('end', () => {
        if (status !== 200) {
          // 410(앱 지움)·BadDeviceToken·Unregistered = 토큰 지움
          if (status === 410 || /BadDeviceToken|Unregistered|DeviceTokenNotForTopic/.test(text)) dead.push(d.token)
          else console.error('[push] apns', status, text)
        }
        done()
      })
      req.on('error', () => done())
      req.end(body)
    }
  })
}

/**
 * names 에게(없으면 모두) 알림. path = 누르면 앱에서 열 어드민 경로.
 * excludeTokens = 보낸 기기만 빼기(같은 계정을 여러 폰이 써도 다른 폰은 받는다 — 이름으로 빼지 않는다).
 */
export async function notifyTeam(input: { title: string; body: string; path?: string; names?: string[]; excludeTokens?: string[] }): Promise<void> {
  try {
    if (!providerToken('production') && !providerToken('sandbox')) {
      console.warn('[push] APNS 키가 없어 보내지 않음:', input.title)
      return
    }
    await ensureDeviceSchema()
    let devices = (await sql`SELECT token, name, env FROM admin_devices`) as Device[]
    if (input.names) devices = devices.filter(d => input.names!.includes(d.name))
    if (input.excludeTokens?.length) devices = devices.filter(d => !input.excludeTokens!.includes(d.token))
    if (!devices.length) return
    const payload = {
      aps: { alert: { title: input.title, body: input.body }, sound: 'default', 'thread-id': input.path ?? 'admin' },
      path: input.path ?? '/admin',
    }
    const dead: string[] = []
    for (const env of ['production', 'sandbox'] as const) {
      const jwt = providerToken(env)
      const list = devices.filter(d => d.env === env)
      if (jwt && list.length) dead.push(...(await sendBatch(env, list, payload, jwt)))
    }
    for (const token of dead) await unregisterDevice(token)
  } catch (err) {
    console.error('[push] notifyTeam', err)
  }
}

/** 팀원 가입 승인 권한자(ADMIN_USERS 내부 계정, 제한 계정 제외)에게 */
export async function notifyApprovers(input: { title: string; body: string; path?: string }): Promise<void> {
  const restricted = new Set(['메디니티'])
  await notifyTeam({ ...input, names: adminNames().filter(n => !restricted.has(n)) })
}

const MEAL_SLOT: Record<string, string> = { breakfast: '아침', lunch: '점심', dinner: '저녁', snack: '간식' }

function dayLabel(iso?: string | null): string {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(iso ?? '')
  return m ? `${Number(m[2])}월 ${Number(m[3])}일` : ''
}

/** 새 식단 — 올린 기기만 빼고 팀 모두에게(웹에서 올리면 빼는 기기 없음) */
export async function notifyNewMeal(meal: { meal_date?: string; slot?: string | null; title?: string | null }, by: string, senderToken?: string): Promise<void> {
  const slot = meal.slot ? (MEAL_SLOT[meal.slot] ?? meal.slot) : ''
  const what = [dayLabel(meal.meal_date), slot, meal.title].filter(Boolean).join(' · ') || '새 식단'
  await notifyTeam({ title: '새 식단이 등록됐어요', body: `${by}님 · ${what}`, path: '/admin/schedule', excludeTokens: senderToken ? [senderToken] : [] })
}

/** 새 일정(앱에서 등록) — 올린 기기만 빼고 팀 모두에게 */
export async function notifyNewEvent(event: { event_date?: string; end_date?: string | null; event_time?: string | null; title?: string | null }, by: string, senderToken?: string): Promise<void> {
  const days = [dayLabel(event.event_date), dayLabel(event.end_date)].filter(Boolean).join(' ~ ')
  const when = [days, event.event_time?.slice(0, 5)].filter(Boolean).join(' ')
  const what = [when, event.title?.trim()].filter(Boolean).join(' · ') || '새 일정'
  await notifyTeam({ title: '새 일정이 등록됐어요', body: `${by}님 · ${what}`, path: '/admin/schedule', excludeTokens: senderToken ? [senderToken] : [] })
}

/** 새 견적서(메디니티 견적 빌더에서 저장 — 웹이라 빼는 기기 없음) — 팀 모두에게 */
export async function notifyNewQuote(quote: { title?: string | null; total?: number | null }, by?: string): Promise<void> {
  const won = typeof quote.total === 'number' && quote.total > 0 ? ` · ${quote.total.toLocaleString('ko-KR')}원` : ''
  await notifyTeam({ title: '새 견적서가 등록됐어요', body: `${by ? `${by}님 · ` : ''}${quote.title?.trim() || '제목 없음'}${won}`, path: '/admin/quotes' })
}
