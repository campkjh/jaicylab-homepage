import { neon } from '@neondatabase/serverless'

const DATABASE_URL = process.env.DATABASE_URL || ''

// URL이 없어도 모듈 로드는 성공해야 한다. (로그인 화면은 DB를 쓰지 않는다)
// 실제 쿼리를 던지는 순간 ensureSchema()가 알아보기 쉬운 에러를 낸다.
export const sql = neon(DATABASE_URL || 'postgresql://placeholder:placeholder@localhost/placeholder')

// date 컬럼은 반드시 to_char(col, 'YYYY-MM-DD')로 뽑을 것.
// 그냥 받으면 드라이버가 Date로 파싱해 KST(UTC+9)에서 하루 밀리고(2026-09-30 → 2026-09-29T15:00Z),
// <input type="date">에도 들어가지 않는다. 드라이버의 types 옵션은 HTTP 드라이버에서 무시된다.

// Neon HTTP 드라이버는 한 번에 한 문장만 실행할 수 있어 DDL을 하나씩 돌린다.
const DDL = [
  `CREATE TABLE IF NOT EXISTS clients (
    id              serial PRIMARY KEY,
    name            text NOT NULL,
    company         text,
    contact_name    text,
    phone           text,
    email           text,
    business_number text,
    ceo_name        text,
    address         text,
    memo            text,
    created_at      timestamptz NOT NULL DEFAULT now(),
    updated_at      timestamptz NOT NULL DEFAULT now()
  )`,
  `CREATE TABLE IF NOT EXISTS client_accounts (
    id           serial PRIMARY KEY,
    client_id    integer NOT NULL REFERENCES clients(id) ON DELETE CASCADE,
    category     text NOT NULL DEFAULT 'etc',
    label        text NOT NULL,
    url          text,
    username     text,
    password_enc text,
    memo         text,
    created_at   timestamptz NOT NULL DEFAULT now()
  )`,
  `CREATE TABLE IF NOT EXISTS client_cards (
    id          serial PRIMARY KEY,
    client_id   integer NOT NULL REFERENCES clients(id) ON DELETE CASCADE,
    label       text NOT NULL,
    brand       text,
    holder      text,
    last4       text,
    number_enc  text,
    expiry_enc  text,
    cvc_enc     text,
    memo        text,
    created_at  timestamptz NOT NULL DEFAULT now()
  )`,
  `CREATE TABLE IF NOT EXISTS projects (
    id          serial PRIMARY KEY,
    client_id   integer REFERENCES clients(id) ON DELETE SET NULL,
    name        text NOT NULL,
    status      text NOT NULL DEFAULT 'planning',
    progress    integer NOT NULL DEFAULT 0,
    start_date  date,
    due_date    date,
    description text,
    created_at  timestamptz NOT NULL DEFAULT now(),
    updated_at  timestamptz NOT NULL DEFAULT now()
  )`,
  `CREATE TABLE IF NOT EXISTS project_tasks (
    id         serial PRIMARY KEY,
    project_id integer NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
    title      text NOT NULL,
    done       boolean NOT NULL DEFAULT false,
    due_date   date,
    position   integer NOT NULL DEFAULT 0,
    created_at timestamptz NOT NULL DEFAULT now()
  )`,
  `CREATE TABLE IF NOT EXISTS project_notes (
    id         serial PRIMARY KEY,
    project_id integer NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
    body       text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now()
  )`,
  `CREATE TABLE IF NOT EXISTS event_categories (
    id         serial PRIMARY KEY,
    name       text NOT NULL,
    color      text NOT NULL DEFAULT 'blue',
    position   integer NOT NULL DEFAULT 0,
    created_at timestamptz NOT NULL DEFAULT now()
  )`,
  `CREATE TABLE IF NOT EXISTS schedule_events (
    id          serial PRIMARY KEY,
    category_id integer REFERENCES event_categories(id) ON DELETE SET NULL,
    title       text NOT NULL,
    event_date  date NOT NULL,
    event_time  time,
    memo        text,
    created_at  timestamptz NOT NULL DEFAULT now()
  )`,
  // 일정 색은 카테고리가 들고 있다. 초기 버전에 있던 project_id/color 컬럼은 더 이상 쓰지 않는다.
  `ALTER TABLE schedule_events ADD COLUMN IF NOT EXISTS category_id integer REFERENCES event_categories(id) ON DELETE SET NULL`,
  `ALTER TABLE schedule_events DROP COLUMN IF EXISTS project_id`,
  `ALTER TABLE schedule_events DROP COLUMN IF EXISTS color`,
  `INSERT INTO event_categories (name, color, position)
   SELECT * FROM (VALUES ('미팅','blue',0),('개발','green',1),('디자인','purple',2),('마감','red',3),('기타','gray',4)) AS v(name,color,position)
   WHERE NOT EXISTS (SELECT 1 FROM event_categories)`,
  // 노션식 리치 본문 (sanitize 된 HTML)
  `ALTER TABLE schedule_events ADD COLUMN IF NOT EXISTS body_html text`,
  `ALTER TABLE schedule_events ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now()`,
  `ALTER TABLE schedule_events ADD COLUMN IF NOT EXISTS updated_by text`,
  // 여러 날 일정(띠). event_date = 시작일, end_date = 종료일. 하루짜리는 null.
  `ALTER TABLE schedule_events ADD COLUMN IF NOT EXISTS end_date date`,
  // 휴가면 쓰는 사람 이름(1년 12개에서 빠진다). 보통 일정은 null.
  `ALTER TABLE schedule_events ADD COLUMN IF NOT EXISTS leave_of text`,

  `CREATE TABLE IF NOT EXISTS admin_profiles (
    name       text PRIMARY KEY,
    avatar_url text,
    updated_at timestamptz NOT NULL DEFAULT now()
  )`,
  `ALTER TABLE admin_profiles ADD COLUMN IF NOT EXISTS position text`,

  // 접속 상태 + 타이핑 표시. 폴링으로 갱신한다.
  `CREATE TABLE IF NOT EXISTS admin_presence (
    name        text PRIMARY KEY,
    last_seen   timestamptz NOT NULL DEFAULT now(),
    location    text,
    typing_on   integer
  )`,
  // 타이핑 만료는 서버가 관리한다. 같은 사람이 탭을 여러 개 열어두면
  // 입력하지 않는 탭의 하트비트가 방금 세운 플래그를 지워버리기 때문이다.
  `ALTER TABLE admin_presence ADD COLUMN IF NOT EXISTS typing_until timestamptz`,
  // 마지막 접속 시각('N분 전' 표시용). goOffline 이 last_seen 을 1시간 뒤로 돌려
  // 오프라인 처리를 하기 때문에, 진짜 활동 시각은 이 칸에 따로 적는다.
  `ALTER TABLE admin_presence ADD COLUMN IF NOT EXISTS last_active timestamptz`,

  // 직원 접속 로그. 하트비트가 끊기지 않고 이어지는 동안을 한 번의 '접속'으로 본다.
  // (자리를 비워도 탭이 열려 있으면 계속 접속으로 집계된다 — 로그인 시간 기준이 아니다)
  `CREATE TABLE IF NOT EXISTS admin_sessions (
    id         serial PRIMARY KEY,
    name       text NOT NULL,
    started_at timestamptz NOT NULL DEFAULT now(),
    ended_at   timestamptz NOT NULL DEFAULT now()
  )`,
  `CREATE INDEX IF NOT EXISTS admin_sessions_name_ended_idx ON admin_sessions (name, ended_at DESC)`,

  // 화면 공유 프레임. 본인이 '화면 공유'를 켜는 동안 10초마다 한 장씩 쌓이고,
  // 하루가 지난 것은 업로드할 때마다 함께 지운다(이미지는 비공개 Blob, 여기엔 경로만).
  `CREATE TABLE IF NOT EXISTS screen_frames (
    id       serial PRIMARY KEY,
    name     text NOT NULL,
    pathname text NOT NULL,
    taken_at timestamptz NOT NULL DEFAULT now()
  )`,
  `CREATE INDEX IF NOT EXISTS screen_frames_name_taken_idx ON screen_frames (name, taken_at DESC)`,
  `CREATE INDEX IF NOT EXISTS screen_frames_taken_idx ON screen_frames (taken_at)`,

  // 페이지별 활동 로그. 하트비트의 location 을 이어 붙여 '어느 화면을 언제부터 언제까지' 봤는지 남긴다.
  `CREATE TABLE IF NOT EXISTS admin_page_views (
    id         serial PRIMARY KEY,
    name       text NOT NULL,
    location   text NOT NULL,
    started_at timestamptz NOT NULL DEFAULT now(),
    ended_at   timestamptz NOT NULL DEFAULT now()
  )`,
  `CREATE INDEX IF NOT EXISTS admin_page_views_name_ended_idx ON admin_page_views (name, ended_at DESC)`,

  `CREATE TABLE IF NOT EXISTS meal_entries (
    id         serial PRIMARY KEY,
    meal_date  date NOT NULL,
    slot       text NOT NULL DEFAULT 'lunch',
    title      text NOT NULL,
    memo       text,
    image_url  text,
    kcal       integer,
    created_by text,
    created_at timestamptz NOT NULL DEFAULT now()
  )`,

  // 우측 패널의 할 일 목록. 담당자 태그(관리자 이름)를 붙인다.
  `CREATE TABLE IF NOT EXISTS schedule_timelines (
    id         serial PRIMARY KEY,
    title      text NOT NULL,
    start_date date,
    end_date   date,
    color      text NOT NULL DEFAULT 'blue',
    done       boolean NOT NULL DEFAULT false,
    created_by text,
    created_at timestamptz NOT NULL DEFAULT now()
  )`,
  // 초기 버전은 오늘~마감 띠였다. 지금은 담당자 태그 방식이라 날짜가 필요 없다.
  `ALTER TABLE schedule_timelines ADD COLUMN IF NOT EXISTS assignee text`,
  // 상태 태그: urgent | in_progress | maintenance | hold | done (긴급>진행중>유지보수>보류>완료 순으로 정렬)
  `ALTER TABLE schedule_timelines ADD COLUMN IF NOT EXISTS status text`,
  // 완료 태그가 붙은 시각. 완료한 다음 날부터 목록에서 빠지고 '지난 기록'에서만 보인다.
  `ALTER TABLE schedule_timelines ADD COLUMN IF NOT EXISTS done_at timestamptz`,
  // 예전 체크(done boolean)로 완료했던 항목을 완료 태그 체계로 옮긴다.
  `UPDATE schedule_timelines SET status = 'done', done_at = coalesce(done_at, now())
   WHERE done = true AND (status IS DISTINCT FROM 'done')`,
  `ALTER TABLE schedule_timelines ALTER COLUMN start_date DROP NOT NULL`,
  `ALTER TABLE schedule_timelines ALTER COLUMN end_date DROP NOT NULL`,

  // 타임라인 상태 태그. 설정에서 추가·수정·삭제한다.
  // schedule_timelines.status 는 여기 key 를 가리킨다. is_done 태그를 붙이면 완료로 처리되어
  // 다음 날(KST)부터 목록에서 빠지고 '지난 기록'으로 넘어간다.
  `CREATE TABLE IF NOT EXISTS timeline_statuses (
    id         serial PRIMARY KEY,
    key        text NOT NULL UNIQUE,
    label      text NOT NULL,
    color      text NOT NULL DEFAULT 'gray',
    is_done    boolean NOT NULL DEFAULT false,
    position   integer NOT NULL DEFAULT 0,
    created_at timestamptz NOT NULL DEFAULT now()
  )`,
  // 기존 하드코딩 상태(긴급>진행중>유지보수>보류>완료)를 그대로 옮긴다. key 는 기존 데이터와 맞춘다.
  `INSERT INTO timeline_statuses (key, label, color, is_done, position)
   SELECT * FROM (VALUES
     ('urgent','긴급','red',false,0),
     ('in_progress','진행중','green',false,1),
     ('maintenance','유지보수','amber',false,2),
     ('hold','보류','gray',false,3),
     ('done','완료','blue',true,4)
   ) AS v(key,label,color,is_done,position)
   WHERE NOT EXISTS (SELECT 1 FROM timeline_statuses)`,

  // 계정 종류(구글계정·신용카드 등). 설정에서 추가·수정·삭제한다.
  // client_accounts.category 는 여기 key 를 가리킨다.
  `CREATE TABLE IF NOT EXISTS account_categories (
    id         serial PRIMARY KEY,
    key        text NOT NULL UNIQUE,
    label      text NOT NULL,
    position   integer NOT NULL DEFAULT 0,
    created_at timestamptz NOT NULL DEFAULT now()
  )`,
  // 기존 하드코딩 종류를 그대로 옮긴다. key 는 기존 데이터와 맞춘다.
  `INSERT INTO account_categories (key, label, position)
   SELECT * FROM (VALUES
     ('google','구글계정',0),
     ('apple','애플계정',1),
     ('naver','네이버계정',2),
     ('biznum','사업자 등록번호',3),
     ('card','신용카드',4),
     ('etc','기타',5)
   ) AS v(key,label,position)
   WHERE NOT EXISTS (SELECT 1 FROM account_categories)`,

  // 메디니티(치과 홈페이지) 견적 요청 접수. 공개 /medinity 페이지에서 제출한다.
  `CREATE TABLE IF NOT EXISTS medinity_quotes (
    id           serial PRIMARY KEY,
    clinic_name  text,
    contact_name text NOT NULL,
    phone        text NOT NULL,
    email        text,
    memo         text,
    selections   jsonb NOT NULL DEFAULT '[]'::jsonb,
    subtotal     integer NOT NULL DEFAULT 0,
    total        integer NOT NULL DEFAULT 0,
    status       text NOT NULL DEFAULT 'new',
    created_at   timestamptz NOT NULL DEFAULT now()
  )`,
  // 레퍼런스 PDF 링크. 연락처 없이 요청사항+레퍼런스만으로도 보낼 수 있게 연락처는 선택으로.
  `ALTER TABLE medinity_quotes ADD COLUMN IF NOT EXISTS reference_url text`,
  `ALTER TABLE medinity_quotes ALTER COLUMN contact_name DROP NOT NULL`,
  `ALTER TABLE medinity_quotes ALTER COLUMN phone DROP NOT NULL`,
  // 요청 제목 + 홈 요청관리 파이프라인 단계(inquiry/requested/done) + 개발의뢰 정보(계정·카드·사업자, 평문 jsonb).
  // admin 견적함에서 그대로 열람한다. (모두 명시 컬럼 SELECT 라 캐시플랜 문제 없음)
  `ALTER TABLE medinity_quotes ADD COLUMN IF NOT EXISTS title text`,
  `ALTER TABLE medinity_quotes ADD COLUMN IF NOT EXISTS req_status text`,
  `ALTER TABLE medinity_quotes ADD COLUMN IF NOT EXISTS dev jsonb`,

  // 표준계약서. 어드민에서 금액·고객·특약만 채워 PDF로 출력한다. 고정 법무 문안은 코드(contract-content.ts)에 있다.
  `CREATE TABLE IF NOT EXISTS contracts (
    id            serial PRIMARY KEY,
    client_id     integer REFERENCES clients(id) ON DELETE SET NULL,
    title         text NOT NULL DEFAULT '외주용역 홈페이지 개발',
    gap_company   text,
    gap_address   text,
    gap_biz_no    text,
    gap_phone     text,
    gap_ceo       text,
    dev_amount    integer NOT NULL DEFAULT 0,
    deposit       text DEFAULT 'N/A',
    deposit_type  text DEFAULT 'N/A',
    payment_terms text DEFAULT 'N/A',
    penalty_rate  text DEFAULT 'N/A',
    period        text DEFAULT '선급금 납입일로부터 2개월',
    warranty      text DEFAULT '개발완료 후 무기한 무상보증',
    account       text DEFAULT '(케이뱅크)100-216-345262 예금주(제이씨랩 jaicylab)',
    contract_date date,
    special_terms jsonb NOT NULL DEFAULT '[]'::jsonb,
    status        text NOT NULL DEFAULT 'draft',
    created_at    timestamptz NOT NULL DEFAULT now(),
    updated_at    timestamptz NOT NULL DEFAULT now()
  )`,
  // 분야(홈페이지/앱) + 대금 방식(일시금/중도금·잔금) 변형.
  `ALTER TABLE contracts ADD COLUMN IF NOT EXISTS kind text NOT NULL DEFAULT 'homepage'`,
  // 계약 종류(신규/추가개발/유지보수/소규모) — 기존 행은 신규개발로 간주.
  `ALTER TABLE contracts ADD COLUMN IF NOT EXISTS contract_type text NOT NULL DEFAULT 'new'`,
  `ALTER TABLE contracts ADD COLUMN IF NOT EXISTS payment_type text NOT NULL DEFAULT 'lump'`,
  `ALTER TABLE contracts ADD COLUMN IF NOT EXISTS payment_schedule jsonb NOT NULL DEFAULT '[]'::jsonb`,
  // 맨먼스(투입 인력) 자동 산출.
  `ALTER TABLE contracts ADD COLUMN IF NOT EXISTS manmonth_rate integer NOT NULL DEFAULT 4000000`,
  `ALTER TABLE contracts ADD COLUMN IF NOT EXISTS roles jsonb NOT NULL DEFAULT '[]'::jsonb`,
  `ALTER TABLE contracts ADD COLUMN IF NOT EXISTS tech_stack jsonb NOT NULL DEFAULT '[]'::jsonb`,

  // 앱 워크스페이스의 계약서 폴더. 폴더를 지우면 안의 계약서는 '폴더 없음'으로 남는다.
  // 계정 폴더는 따로 만들지 않고 clients 줄이 그대로 폴더다(색·순서만 더함).
  `CREATE TABLE IF NOT EXISTS contract_folders (
    id         serial PRIMARY KEY,
    name       text NOT NULL,
    color      text NOT NULL DEFAULT 'blue',
    position   integer,
    created_by text,
    created_at timestamptz NOT NULL DEFAULT now()
  )`,
  `ALTER TABLE contracts ADD COLUMN IF NOT EXISTS folder_id integer REFERENCES contract_folders(id) ON DELETE SET NULL`,
  `ALTER TABLE clients ADD COLUMN IF NOT EXISTS color text`,
  // 순서를 손대지 않은 폴더는 null = 맨 위(최근에 만든 것부터)
  `ALTER TABLE clients ADD COLUMN IF NOT EXISTS position integer`,

  // 아이콘(이모지 · 사진) + 계정 폴더 ↔ 프로젝트 짝(lib/pair.ts). 칸을 처음 만들 때 딱 한 번, 있던 것들의 빠진 짝도 채운다
  // (뒤에 한쪽을 지워도 다시 생기지 않는다).
  `DO $$
   BEGIN
     IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = current_schema() AND table_name = 'projects' AND column_name = 'icon') THEN RETURN; END IF;
     LOCK TABLE clients, projects IN ACCESS EXCLUSIVE MODE;
     IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = current_schema() AND table_name = 'projects' AND column_name = 'icon') THEN RETURN; END IF;
     ALTER TABLE clients ADD COLUMN IF NOT EXISTS icon text;
     ALTER TABLE projects ADD COLUMN icon text;
     UPDATE projects p SET client_id = c.id FROM clients c WHERE p.client_id IS NULL AND lower(btrim(p.name)) = lower(btrim(c.name));
     INSERT INTO projects (name, client_id) SELECT c.name, c.id FROM clients c WHERE NOT EXISTS (SELECT 1 FROM projects p WHERE p.client_id = c.id);
     INSERT INTO clients (name, color) SELECT min(btrim(p.name)), 'blue' FROM projects p WHERE p.client_id IS NULL GROUP BY lower(btrim(p.name));
     UPDATE projects p SET client_id = c.id FROM clients c WHERE p.client_id IS NULL AND lower(btrim(p.name)) = lower(btrim(c.name));
   END $$`,

  // 고객사 사람들 연락처. 표를 처음 만들 때 한 번, 폴더 줄에 적혀 있던 옛 전화·메일을 옮겨 담는다.
  `DO $$
   BEGIN
     IF to_regclass('client_contacts') IS NOT NULL THEN RETURN; END IF;
     LOCK TABLE clients IN ACCESS EXCLUSIVE MODE;
     IF to_regclass('client_contacts') IS NOT NULL THEN RETURN; END IF;
     CREATE TABLE client_contacts (
       id         serial PRIMARY KEY,
       client_id  integer NOT NULL REFERENCES clients(id) ON DELETE CASCADE,
       name       text,
       role       text,
       phone      text,
       email      text,
       memo       text,
       created_at timestamptz NOT NULL DEFAULT now()
     );
     CREATE INDEX idx_contacts_client ON client_contacts(client_id);
     INSERT INTO client_contacts (client_id, name, phone, email)
       SELECT id, coalesce(contact_name, ceo_name, name), phone, email FROM clients WHERE phone IS NOT NULL OR email IS NOT NULL;
   END $$`,

  // 카톡 대화를 AI 가 정리한 카드. 대화 원문은 남기지 않는다.
  `CREATE TABLE IF NOT EXISTS talk_notes (
     id         serial PRIMARY KEY,
     room       text,
     name       text NOT NULL,
     who        text,
     summary    text,
     todo       text,
     from_day   date,
     to_day     date,
     total      integer,
     read       integer NOT NULL DEFAULT 0,
     created_by text,
     created_at timestamptz NOT NULL DEFAULT now(),
     updated_at timestamptz NOT NULL DEFAULT now()
   )`,

  // 자주 쓰는 말. 카드에서 바로 복사한다.
  `CREATE TABLE IF NOT EXISTS quick_phrases (
    id         serial PRIMARY KEY,
    label      text,
    body       text NOT NULL,
    created_by text,
    created_at timestamptz NOT NULL DEFAULT now()
  )`,

  `CREATE INDEX IF NOT EXISTS idx_schedule_date ON schedule_events(event_date)`,
  `CREATE INDEX IF NOT EXISTS idx_schedule_category ON schedule_events(category_id)`,
  `CREATE INDEX IF NOT EXISTS idx_meals_date ON meal_entries(meal_date)`,
  `CREATE INDEX IF NOT EXISTS idx_tasks_project ON project_tasks(project_id)`,
  `CREATE INDEX IF NOT EXISTS idx_notes_project ON project_notes(project_id)`,
  `CREATE INDEX IF NOT EXISTS idx_accounts_client ON client_accounts(client_id)`,
  `CREATE INDEX IF NOT EXISTS idx_cards_client ON client_cards(client_id)`,
  `CREATE INDEX IF NOT EXISTS idx_contracts_folder ON contracts(folder_id)`,
]

let ready: Promise<void> | null = null

export function ensureSchema(): Promise<void> {
  if (!ready) {
    ready = (async () => {
      if (!DATABASE_URL) throw new Error('DATABASE_URL 환경변수가 없습니다. .env.local에 Neon 연결 문자열을 넣어 주세요.')
      for (const stmt of DDL) await sql.query(stmt)
    })().catch(err => {
      ready = null // 다음 요청에서 다시 시도할 수 있게
      throw err
    })
  }
  return ready
}

// 타입/상수는 클라이언트에서도 쓰므로 types.ts에 두고 여기서 다시 내보낸다.
export * from './types'
