import 'server-only'
import { ensureSchema, sql } from './db'

let ready: Promise<void> | null = null

/** 협업 표 — 전달용 계정 · 폴더별 캘린더 · 진행 보고 · 인수인계. 사내 일정(schedule_events)과는 섞이지 않는다. */
export function ensureCollab(): Promise<void> {
  ready ??= (async () => {
    await ensureSchema()
    for (const q of [
      `CREATE TABLE IF NOT EXISTS partners (
        id            serial PRIMARY KEY,
        login_id      text NOT NULL,
        name          text NOT NULL,
        password_hash text NOT NULL,
        client_ids    integer[] NOT NULL DEFAULT '{}',
        can           jsonb NOT NULL DEFAULT '{}'::jsonb,
        active        boolean NOT NULL DEFAULT true,
        token_version integer NOT NULL DEFAULT 1,
        created_by    text,
        created_at    timestamptz NOT NULL DEFAULT now(),
        last_login_at timestamptz
      )`,
      `CREATE UNIQUE INDEX IF NOT EXISTS partners_login_id ON partners (lower(login_id))`,
      `CREATE TABLE IF NOT EXISTS collab_events (
        id         serial PRIMARY KEY,
        client_id  integer NOT NULL REFERENCES clients(id) ON DELETE CASCADE,
        partner_id integer REFERENCES partners(id) ON DELETE SET NULL,
        title      text NOT NULL,
        event_date date NOT NULL,
        end_date   date,
        event_time time,
        memo       text,
        created_by text NOT NULL,
        created_at timestamptz NOT NULL DEFAULT now()
      )`,
      `CREATE INDEX IF NOT EXISTS collab_events_day ON collab_events (client_id, event_date)`,
      `CREATE TABLE IF NOT EXISTS collab_reports (
        id           serial PRIMARY KEY,
        client_id    integer NOT NULL REFERENCES clients(id) ON DELETE CASCADE,
        partner_id   integer REFERENCES partners(id) ON DELETE SET NULL,
        partner_name text NOT NULL,
        kind         text NOT NULL DEFAULT 'weekly',
        title        text NOT NULL,
        message      text,
        week_start   date,
        due_date     date,
        status       text NOT NULL DEFAULT 'requested',
        progress     integer,
        done         text,
        next         text,
        issue        text,
        requested_by text,
        requested_at timestamptz,
        submitted_at timestamptz,
        created_at   timestamptz NOT NULL DEFAULT now()
      )`,
      `CREATE INDEX IF NOT EXISTS collab_reports_client ON collab_reports (client_id, created_at DESC)`,
      `CREATE TABLE IF NOT EXISTS collab_handover (
        client_id  integer PRIMARY KEY REFERENCES clients(id) ON DELETE CASCADE,
        body       text NOT NULL,
        updated_by text,
        updated_at timestamptz NOT NULL DEFAULT now()
      )`,
    ]) await sql.query(q)
  })().catch(e => {
    ready = null
    throw e
  })
  return ready
}
