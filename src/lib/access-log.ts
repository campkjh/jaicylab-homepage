import { sql } from './db'

/** 팀원 접속 기록(대표만 — 부르는 쪽에서 isOwnerAdmin 확인). 웹 설정과 앱이 같이 쓴다. 날짜 = 서울 기준, 자정 넘긴 접속은 시작한 날로. */
export async function accessLog() {
  const [summary, days, pages] = await Promise.all([
    sql`
      SELECT name,
             SUM(CASE WHEN (started_at AT TIME ZONE 'Asia/Seoul')::date = (now() AT TIME ZONE 'Asia/Seoul')::date
                      THEN EXTRACT(EPOCH FROM (ended_at - started_at)) ELSE 0 END)::int AS today_sec,
             SUM(CASE WHEN started_at > now() - interval '7 days'
                      THEN EXTRACT(EPOCH FROM (ended_at - started_at)) ELSE 0 END)::int AS week_sec,
             SUM(CASE WHEN started_at > now() - interval '30 days'
                      THEN EXTRACT(EPOCH FROM (ended_at - started_at)) ELSE 0 END)::int AS month_sec,
             MAX(ended_at) AS last_at
      FROM admin_sessions
      GROUP BY name
      ORDER BY month_sec DESC, name
    `,
    sql`
      SELECT name,
             to_char((started_at AT TIME ZONE 'Asia/Seoul')::date, 'YYYY-MM-DD') AS day,
             SUM(EXTRACT(EPOCH FROM (ended_at - started_at)))::int AS seconds,
             COUNT(*)::int AS sessions,
             MIN(started_at) AS first_at,
             MAX(ended_at)   AS last_at
      FROM admin_sessions
      WHERE started_at > now() - interval '60 days'
      GROUP BY name, (started_at AT TIME ZONE 'Asia/Seoul')::date
      ORDER BY day DESC, name
      LIMIT 200
    `,
    sql`
      SELECT name, location,
             SUM(EXTRACT(EPOCH FROM (ended_at - started_at)))::int AS seconds,
             MAX(ended_at) AS last_at
      FROM admin_page_views
      WHERE started_at > now() - interval '7 days'
      GROUP BY name, location
      HAVING SUM(EXTRACT(EPOCH FROM (ended_at - started_at))) >= 30
      ORDER BY name, seconds DESC
    `,
  ])
  return { summary, days, pages }
}
