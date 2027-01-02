import 'server-only'
import { sql } from './db'

// 팀 어드민 실시간 — 표마다 '바뀜 번호'(admin_rev)를 DB 트리거가 올린다(웹·앱·스크립트 어디서 고쳐도).
// 앱은 몇 초마다 GET /api/admin/app/pulse 로 번호만 보고, 바뀐 표가 있으면 보고 있는 화면만 다시 받는다.
// 트리거는 실패해도 원래 쓰기를 막지 않는다(EXCEPTION → 무시).

export const LIVE_TABLES = [
  'schedule_events', 'meal_entries', 'schedule_timelines', 'event_categories', 'timeline_statuses',
  'projects', 'project_tasks', 'project_notes',
  'clients', 'client_accounts', 'client_contacts', 'account_categories', 'client_cards', 'contracts', 'contract_folders',
  'quick_phrases', 'talk_notes', 'medinity_quotes', 'inquiries',
  'admin_members', 'admin_profiles',
  'partners', 'collab_events', 'collab_reports', 'collab_handover',
] as const

let ready: Promise<void> | null = null
export function ensureLiveTriggers(): Promise<void> {
  if (!ready) {
    ready = (async () => {
      await sql.query(`CREATE TABLE IF NOT EXISTS admin_rev (
        scope text PRIMARY KEY,
        rev   bigint NOT NULL DEFAULT 0,
        at    timestamptz NOT NULL DEFAULT now()
      )`)
      const existing = (await sql.query(
        `SELECT c.relname AS name, EXISTS (SELECT 1 FROM pg_trigger t WHERE t.tgrelid = c.oid AND t.tgname = 'admin_rev_row') AS has
           FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
          WHERE n.nspname = 'public' AND c.relkind = 'r' AND c.relname = ANY($1)`,
        [LIVE_TABLES as unknown as string[]],
      )) as { name: string; has: boolean }[]
      const missing = existing.filter(r => !r.has).map(r => r.name)
      if (!missing.length) return
      await sql.query(`CREATE OR REPLACE FUNCTION admin_rev_bump() RETURNS trigger LANGUAGE plpgsql AS $$
        BEGIN
          BEGIN
            INSERT INTO admin_rev (scope, rev, at) VALUES (TG_TABLE_NAME, 1, now())
            ON CONFLICT (scope) DO UPDATE SET rev = admin_rev.rev + 1, at = now();
          EXCEPTION WHEN others THEN NULL;
          END;
          RETURN NULL;
        END $$`)
      for (const table of missing) {
        // 표 이름은 위 고정 목록에서만 온다. 줄 단위 = 실제로 바뀐 줄이 있을 때만(시작 때 'ON CONFLICT DO NOTHING' 씨앗 넣기는 안 올림)
        await sql.query(`DROP TRIGGER IF EXISTS admin_rev_bump ON "${table}"`)
        await sql.query(`CREATE OR REPLACE TRIGGER admin_rev_row AFTER INSERT OR UPDATE OR DELETE ON "${table}" FOR EACH ROW EXECUTE FUNCTION admin_rev_bump()`)
      }
    })().catch(err => {
      ready = null
      throw err
    })
  }
  return ready
}

/** { 표 이름: 바뀜 번호 } — 아직 한 번도 안 바뀐 표는 빠진다 */
export async function livePulse(): Promise<Record<string, number>> {
  await ensureLiveTriggers()
  const rows = (await sql`SELECT scope, rev FROM admin_rev`) as { scope: string; rev: string | number }[]
  return Object.fromEntries(rows.map(r => [r.scope, Number(r.rev)]))
}
