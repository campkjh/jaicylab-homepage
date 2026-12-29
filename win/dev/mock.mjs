// 시험용 가짜 서버 — 모든 자료는 지어낸 것이다. node mock.mjs <포트> <폴더: 부른 기록 · 내려받기 파일>
import http from 'node:http'
import fs from 'node:fs'
import path from 'node:path'
import zlib from 'node:zlib'

const port = Number(process.argv[2]), dir = process.argv[3]
const today = new Date(Date.now() + 9 * 3600e3).toISOString().slice(0, 10)
const add = (d, n) => new Date(Date.parse(d + 'T00:00:00Z') + n * 864e5).toISOString().slice(0, 10)
const wd = d => new Date(d + 'T00:00:00Z').getUTCDay()
const now = () => new Date().toISOString()
let seq = 1000
const id = () => ++seq
const rev = {}
const touch = t => (rev[t] = (rev[t] ?? 0) + 1)

// 작은 PNG 하나(사진 자리)
const png = (() => {
  const w = 240, h = 160, raw = Buffer.alloc((w * 3 + 1) * h)
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const o = y * (w * 3 + 1) + 1 + x * 3; raw[o] = 250 - y / 2; raw[o + 1] = 190 + x / 5; raw[o + 2] = 140 + y / 2 }
  const crc = b => { let c, r = ~0; for (const x of b) { c = (r ^ x) & 255; for (let k = 0; k < 8; k++) c = c & 1 ? (c >>> 1) ^ 0xedb88320 : c >>> 1; r = (r >>> 8) ^ c } return ~r >>> 0 }
  const chunk = (t, d) => { const b = Buffer.concat([Buffer.from(t), d]), l = Buffer.alloc(4), c = Buffer.alloc(4); l.writeUInt32BE(d.length); c.writeUInt32BE(crc(b)); return Buffer.concat([l, b, c]) }
  const head = Buffer.alloc(13); head.writeUInt32BE(w); head.writeUInt32BE(h, 4); head[8] = 8; head[9] = 2
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))])
})()

const cats = [{ id: 1, name: '회의', color: 'blue', usage: 4 }, { id: 2, name: '개발', color: 'green', usage: 6 }, { id: 3, name: '디자인', color: 'purple', usage: 2 }, { id: 4, name: '휴가', color: 'amber', usage: 3 }]
const statuses = [{ id: 1, key: 'todo', label: '해야 함', color: 'gray', is_done: false, usage: 2 }, { id: 2, key: 'doing', label: '하는 중', color: 'blue', is_done: false, usage: 1 }, { id: 3, key: 'done', label: '끝남', color: 'green', is_done: true, usage: 5 }]
const kinds = [{ id: 1, key: 'web', label: '홈페이지', usage: 3 }, { id: 2, key: 'mail', label: '메일', usage: 1 }, { id: 3, key: 'server', label: '서버', usage: 2 }]
const staff = ['김하나', '이두리']
const ev = (title, a, b, time, cat, x = {}) => ({ id: id(), title, event_date: a, end_date: b, event_time: time, category_id: cat, body_html: '', updated_by: '이두리', updated_at: now(), leave_of: null, leave_who: [], ...x })
const m1 = today.slice(0, 8) + '01'
const events = [
  ev('주간 회의', today, null, '10:00', 1, { body_html: '<h3>안건</h3><p>이번 주 <strong>배포 일정</strong>과 <span style="color: #e5484d">급한 일</span></p><ul><li>메인 화면 확인</li><li>문의 답장</li></ul><p>참고 <a href="https://example.com/">링크</a></p>' }),
  ev('새 화면 개발', add(today, -2), add(today, 3), null, 2), ev('시안 검토', add(m1, 8), add(m1, 11), '14:00', 3), ev('김하나 휴가', add(m1, 15), add(m1, 16), null, 4, { leave_of: '김하나', leave_who: ['김하나'] }),
  ev('고객 미팅', add(m1, 4), null, '15:30', 1), ev('점검', add(m1, 4), null, null, 2), ev('자료 정리', add(m1, 4), null, null, 3), ev('메일 답장', add(m1, 4), null, null, 1), ev('서버 정리', add(m1, 4), null, '18:00', 2), ev('긴 이름의 일정이 한 칸 안에서 잘 줄어드는지', add(m1, 22), null, '09:00', 3),
]
const meals = [{ id: id(), meal_date: today, slot: 'lunch', title: '비빔밥', memo: '', image_url: '/mock.png', kcal: 620, created_by: '이두리' }, { id: id(), meal_date: add(m1, 9), slot: 'dinner', title: '파스타', memo: '', image_url: null, kcal: null, created_by: '이두리' }]
let timelines = [{ id: id(), title: '새 화면 글자 확인', assignee: '김하나', status: 'doing' }, { id: id(), title: '견적서 보내기', assignee: '이두리', status: 'todo' }, { id: id(), title: '도메인 연장', assignee: null, status: null }]
const past = [{ id: 1, title: '로고 바꾸기', assignee: '김하나', done_at: add(today, -3) }, { id: 2, title: '문구 고치기', assignee: '이두리', done_at: add(today, -5) }]
const tl = () => timelines.map(t => { const s = statuses.find(x => x.key === t.status); return { ...t, color: t.assignee === '김하나' ? 'purple' : 'blue', done: false, status_label: s?.label ?? null, status_color: s?.color ?? 'gray', status_is_done: !!s?.is_done, done_at: null } })
let clients = [{ id: 11, name: '가나다 스튜디오', color: 'blue', icon: '🎨' }, { id: 12, name: '라마바 학원', color: 'green', icon: '📚' }, { id: 13, name: '사아자 카페', color: 'amber', icon: '☕' }, { id: 14, name: '차카타 상점', color: 'red', icon: null }]
let accounts = [
  { id: 21, client_id: 11, category: 'web', username: 'ganada', password: 'Sample-1234', url: 'https://example.com/admin', memo: '관리자' }, { id: 22, client_id: 11, category: 'mail', username: 'hello@example.com', password: 'Sample-5678', url: '', memo: '대표 메일' },
  { id: 23, client_id: 12, category: 'web', username: 'ramaba', password: 'Test-0000', url: 'https://example.org', memo: '' }, { id: 24, client_id: 12, category: 'server', username: 'root', password: 'Test-1111', url: '', memo: '시험 서버\n포트 2222' }, { id: 25, client_id: 13, category: 'web', username: 'saaja', password: '', url: 'https://example.net/login', memo: '비밀번호 받아야 함' }, { id: 26, client_id: 14, category: 'server', username: 'deploy', password: 'Test-2222', url: '', memo: '' },
]
let contacts = [{ id: 31, client_id: 11, name: '홍길동', role: '대표', phone: '010-0000-0001', email: 'hong@example.com', memo: '오전에 전화' }, { id: 32, client_id: 12, name: '성춘향', role: '실장', phone: '010-0000-0002', email: '', memo: '' }]
let folders = [{ id: 41, name: '올해 계약', color: 'blue' }, { id: 42, name: '지난 계약', color: 'gray' }]
const contract = (i, gap, title, amount, x = {}) => ({ id: i, folder_id: 41, client_id: null, title, kind: 'homepage', contract_type: 'new', payment_type: 'installment', status: 'draft', dev_amount: amount, gap_company: gap, gap_address: '서울시 어딘가 1길 2', gap_biz_no: '000-00-00000', gap_phone: '02-000-0000', gap_ceo: '홍길동', deposit: '없음', deposit_type: 'N/A', payment_terms: '단계별 지급', penalty_rate: '0.1%', period: '계약일로부터 60일', warranty: '12개월', account: '가상은행 000-0000-0000', payment_schedule: [{ label: '계약금', percent: 30 }, { label: '중도금', percent: 40 }, { label: '잔금', percent: 30 }], manmonth_rate: 9000000, roles: [{ role: '기획', grade: '고급', headcount: 1, participation: 50, weight: 30 }, { role: '개발', grade: '중급', headcount: 2, participation: 100, weight: 70 }], tech_stack: ['Next.js', 'Postgres'], special_terms: [{ title: '산출물', body: '원본 파일은 잔금 뒤에 전달한다.\n수정은 두 번까지 한다.' }], contract_date: add(today, -10), updated_at: now(), ...x })
let contracts = [contract(51, '가나다 스튜디오', '홈페이지 새로 만들기', 12000000), contract(52, '라마바 학원', '수강 신청 앱', 38000000, { kind: 'app', status: 'signed', contract_date: add(today, -40) }), contract(53, '사아자 카페', '예약 화면 추가', 4500000, { contract_type: 'addon', folder_id: null, contract_date: null })]
const KIND = { homepage: '홈페이지', app: '앱' }, TYPE = { new: '신규개발', addon: '추가개발', maintenance: '유지보수', small: '소규모개발' }
const full = c => { const vat = Math.round(c.dev_amount / 10); return { ...c, vat, total: c.dev_amount + vat, schedule_amounts: c.payment_schedule.map(s => Math.round(c.dev_amount * s.percent / 100)), role_costs: c.roles.map(r => ({ mm: c.dev_amount * r.weight / 100 / c.manmonth_rate, cost: c.dev_amount * r.weight / 100 })), total_mm: c.dev_amount / c.manmonth_rate } }
const row = c => ({ id: c.id, folder_id: c.folder_id, title: c.title, gap_company: c.gap_company, dev_amount: c.dev_amount, total: Math.round(c.dev_amount * 1.1), status: c.status, kind_label: KIND[c.kind], type_label: TYPE[c.contract_type], contract_date: c.contract_date, created_at: add(today, -20) })
const para = '갑과 을은 서로 믿고 성실하게 이 계약을 지키며, 맡은 일을 정한 날까지 마친다. 이 글은 시험용으로 지어낸 문장이라 실제 계약과 아무 관계가 없다.'
const doc = c => { const f = full(c), [y, m, d] = (c.contract_date ?? '').split('-'); return {
  contract: f, provider: { company: '시험용 회사', address: '서울시 시험구 시험로 1', bizType: '서비스', bizItem: '소프트웨어', bizNo: '000-00-00000', phone: '02-000-0000', ceo: '아무개' },
  schedule: c.payment_type === 'installment' ? c.payment_schedule.map((s, i) => ({ ...s, amount: f.schedule_amounts[i] })) : [], date: { y: y || null, m: m ? String(+m) : null, d: d ? String(+d) : null }, fee_guide: para, pledge: para + ' ' + para, statement: [para, para, para],
  chapters: Array.from({ length: 6 }, (_, i) => ({ titleKo: `제${i + 1}장 시험용 조항`, titleEn: `Chapter ${i + 1} sample`, articles: Array.from({ length: 4 }, (_, k) => ({ no: `제${i * 4 + k + 1}조`, title: '지어낸 제목', clauses: ['① ' + para, '② ' + para] })) })),
  manmonth: { rows: c.roles.map((r, i) => ({ ...r, ...f.role_costs[i], laborCost: f.role_costs[i].cost })), total_mm: f.total_mm, total: c.dev_amount }, tech_stack: c.tech_stack, terms: c.special_terms } }
let projects = [
  { id: 61, client_id: 11, name: '가나다 스튜디오', status: 'in_progress', progress: 60, description: '첫 화면과 문의 화면', start_date: add(today, -20), due_date: add(today, 12), icon: '🎨', tasks: [{ id: 71, title: '문의 화면 만들기', done: false, due_date: today }, { id: 72, title: '글자 고르기', done: true, due_date: null }, { id: 73, title: '사진 받기', done: false, due_date: add(today, -1) }], notes: [{ id: 81, body: '사진은 다음 주에 받기로 함', created_at: add(today, -2) }] },
  { id: 62, client_id: 12, name: '수강 신청 앱', status: 'review', progress: 90, description: '', start_date: null, due_date: add(today, 3), icon: null, tasks: [{ id: 74, title: '심사 자료', done: false, due_date: add(today, 1) }], notes: [] }, { id: 63, client_id: null, name: '사내 정리', status: 'planning', progress: 5, description: '', start_date: null, due_date: null, icon: '🌿', tasks: [], notes: [] }, { id: 64, client_id: 13, name: '예약 화면', status: 'done', progress: 100, description: '', start_date: null, due_date: add(today, -30), icon: '☕', tasks: [], notes: [] },
]
const quotes = [{ id: 91, title: '가상 의원 홈페이지', clinic_name: '가상 의원', contact_name: '이몽룡', phone: '010-0000-0003', email: 'lee@example.com', memo: '밝은 느낌이면 좋겠어요', reference_url: 'https://example.com', selections: [{ label: '기본 구성', price: 3000000 }, { label: '예약 화면', price: 800000 }, { label: '도메인', price: 0 }], subtotal: 3800000, total: 4180000, status: 'new', req_status: 'inquiry', dev: {}, created_at: add(today, -1) + ' 11:20' }, { id: 92, title: null, clinic_name: '없는 치과', contact_name: '변학도', phone: '010-0000-0004', email: '', memo: '', reference_url: null, selections: [{ label: '기본 구성', price: 3000000 }], subtotal: 3000000, total: 3300000, status: 'contacted', req_status: 'requested', dev: { googleId: 'sample', address: '서울시 어딘가' }, created_at: add(today, -6) + ' 09:05' }]
let phrases = [{ id: 101, label: '첫 인사', body: '안녕하세요. 문의 주셔서 고맙습니다.\n편하신 시간을 알려 주시면 전화드릴게요.', created_by: '김하나', created_at: today }, { id: 102, label: '입금 안내', body: '계약금 입금 뒤에 바로 시작합니다.', created_by: '김하나', created_at: today }]
let talks = [{ id: 111, name: '홍길동', who: '가나다 스튜디오 대표. 오전에 연락이 잘 됨', summary: '첫 화면은 밝게, 문의 화면은 짧게 하기로 했다.', todo: '사진 받기', span: `${today.slice(0, 7)} 대화`, updated: today }]
let profile = { name: '김하나', avatar_url: null, position: '대표' }
let members = [{ id: 1, name: '박세모', loginId: 'semo', provider: 'password', status: 'pending', createdAt: now() }, { id: 2, name: '이두리', loginId: 'duri', provider: 'password', status: 'approved', createdAt: add(today, -90) + 'T01:00:00Z' }]

// 협업
const all = { accounts: true, secrets: true, calendar: true, reports: true, handover: true }
let partners = [{ id: 201, loginId: 'partner', name: '최동글', active: true, clientIds: [11, 12], can: { ...all }, lastLoginAt: now() }, { id: 202, loginId: 'viewer', name: '정세모', active: false, clientIds: [13], can: { ...all, secrets: false, reports: false }, lastLoginAt: null }]
let shared = [{ id: 211, client: 11, title: '중간 점검', date: add(m1, 11), endDate: add(m1, 13), time: null, memo: '화면 같이 보기', by: '최동글', mine: true }, { id: 212, client: 11, title: '전달 회의', date: today, endDate: null, time: '16:00', memo: '', by: '김하나', mine: false }]
let reports = [
  { id: 221, client: 11, kind: 'weekly', title: '주간 진행 보고', message: '이번 주에 어디까지 됐는지 알려 주세요', weekStart: today, dueDate: add(today, 2), status: 'requested', progress: null, done: null, next: null, issue: null, submittedAt: null }, { id: 222, client: 11, kind: 'etc', title: '사진 원본이 있나요', message: '큰 사진이 필요해요', weekStart: null, dueDate: null, status: 'requested', progress: null, done: null, next: null, issue: null, submittedAt: null },
  { id: 223, client: 11, kind: 'weekly', title: '주간 진행 보고', message: null, weekStart: add(today, -7), dueDate: null, status: 'submitted', progress: 55, done: '첫 화면을 끝내고 문의 화면을 시작했어요.\n글꼴을 바꿨어요.', next: '문의 화면 마무리', issue: '사진이 더 필요해요', submittedAt: now() }, { id: 224, client: 11, kind: 'etc', title: '로고 파일', message: '어디 있나요', weekStart: null, dueDate: null, status: 'submitted', progress: null, done: '공유 폴더에 올려 두었어요', next: null, issue: null, submittedAt: now() },
]
const hand = { 11: { body: '# 가나다 스튜디오\n\n지금까지 만든 것을 적었다. **시험용으로 지어낸 글**이다.\n\n## 끝난 것\n\n- 첫 화면\n- 문의 화면\n  - 사진 여러 장\n- 관리자 화면\n\n## 화면 목록\n\n| 화면 | 주소 | 상태 |\n|---|---|---|\n| 첫 화면 | `/` | 끝남 |\n| 문의 | `/contact` | 하는 중 |\n| 관리자 | `/admin` | 끝남 |\n\n---\n\n## 켜는 차례\n\n1. 저장소를 받는다\n2. `npm install` 을 한다\n3. **환경 값**을 채운다\n\n### 남은 일\n\n문의 메일이 두 번 가는 문제를 고친다.\n', updatedAt: now(), updatedBy: '김하나' } }

const span = (a, b) => { const o = []; for (let d = a; d <= (b ?? a) && o.length < 60; d = add(d, 1)) o.push(d); return o }
const work = e => span(e.event_date, e.end_date).filter(d => wd(d) % 6).length
const leave = year => ({ year, people: staff.map((name, i) => { const uses = events.filter(e => e.leave_who.includes(name) && e.event_date.startsWith(String(year))).map(e => ({ id: e.id, title: e.title, start: e.event_date, end: e.end_date, days: work(e) })), used = uses.reduce((a, u) => a + u.days, 0); return { name, color: i ? 'blue' : 'purple', total: 12, used, left: 12 - used, uses } }) })
const month = ym => { const first = ym + '-01', start = add(first, -wd(first)), cells = []; for (let d = start; cells.length < 28 || d.slice(0, 7) === ym || cells.length % 7; d = add(d, 1)) cells.push({ date: d, day: +d.slice(8), inMonth: d.startsWith(ym), isToday: d === today, holiday: d.endsWith('-25') ? '쉬는 날' : null, isSunday: !wd(d), isSaturday: wd(d) === 6, events: events.filter(e => e.event_date <= d && (e.end_date ?? e.event_date) >= d).map(view), meals: meals.filter(m => m.meal_date === d), tasks: projects.flatMap(p => p.tasks.filter(t => t.due_date === d).map(t => ({ id: t.id, title: t.title, done: t.done, project_id: p.id }))) }); return { month: { ym, cells, leave: leave(+ym.slice(0, 4)) }, today } }
const view = e => { const c = cats.find(x => x.id === e.category_id); return { ...e, category_name: c?.name ?? null, color: e.leave_who.length === 1 ? (e.leave_who[0] === staff[0] ? 'purple' : 'blue') : c?.color ?? 'gray' } }
const report = year => { const l = leave(year); return { report: { years: [year, year - 1], people: l.people.map((p, i) => ({ ...p, months: Array.from({ length: 12 }, (_, m) => p.uses.filter(u => +u.start.slice(5, 7) === m + 1).reduce((a, u) => a + u.days, 0)), weekdays: i ? [0, 0, 0, 0, 0] : [1, 0, 2, 0, 1], rested: { leave: p.used, weekend: 100, holiday: 14, total: 114 + p.used }, worked: 240, longest: i ? null : { days: 4, start: add(today, -30), end: add(today, -27) }, last: p.uses.length ? { days: 3, date: add(today, -3) } : null, next: null })), together: [add(m1, 15)], kinds: cats.map(c => ({ name: c.name, count: c.usage })) } } }
const project = p => ({ ...p, client_name: clients.find(c => c.id === p.client_id)?.name ?? null })
const err = (s, error) => Object.assign(new Error(error), { status: s })
const patch = (list, i, b) => { const x = list.find(v => v.id === +i); if (!x) throw err(404, '지워졌어요.'); return Object.assign(x, b) }
const drop = (list, i) => { const k = list.findIndex(v => v.id === +i); if (k >= 0) list.splice(k, 1); return { ok: true } }
const E = b => ({ title: b.title, event_date: b.event_date, end_date: b.end_date || null, event_time: b.event_time || null, category_id: b.category_id || null, leave_of: b.leave_of || null, leave_who: b.leave_of && b.leave_of !== 'none' ? b.leave_of.split(',') : [], updated_by: '김하나', updated_at: now() })

function app(m, p, q, b) {
  const [a, i, s, t] = p
  if (a === 'pulse') return { rev }
  if (a === 'dashboard') { const on = projects.filter(x => x.status !== 'done' && x.status !== 'paused'), open = projects.flatMap(x => x.tasks.filter(k => !k.done).map(k => ({ ...k, project_id: x.id, project_name: x.name }))); return { stats: { active_projects: on.length, total_clients: clients.length, open_tasks: open.length, due_tasks: open.filter(k => k.due_date && k.due_date <= today).length }, projects: on.map(project), tasks: open, today } }
  if (a === 'schedule') { if (i === 'month') return month(q.get('ym')); if (i === 'meta') return { categories: cats, statuses, timelines: tl(), admins: staff, leave: leave(+today.slice(0, 4)), me: profile.name, today }; return report(+q.get('year')) }
  if (a === 'events') {
    if (!i) { const e = ev(b.title || '새 일정', b.event_date, b.end_date || null, b.event_time || null, b.category_id || null, { ...(b.leave_of && { leave_of: b.leave_of, leave_who: [b.leave_of] }), updated_by: '김하나' }); events.push(e); touch('schedule_events'); return { event: view(e) } }
    if (m === 'GET') { const e = events.find(x => x.id === +i); if (!e) throw err(404, '지워진 일정이에요.'); return { event: view(e) } }
    touch('schedule_events'); if (m === 'DELETE') return drop(events, i)
    if (s === 'body') return { event: view(patch(events, i, { body_html: b.html })) }
    if (s === 'move') { const e = events.find(x => x.id === +i), n = Math.round((Date.parse(b.date) - Date.parse(e.event_date)) / 864e5); e.event_date = b.date; if (e.end_date) e.end_date = add(e.end_date, n); return { event: view(e) } }
    return { event: view(patch(events, i, E(b))) }
  }
  if (a === 'meals') { touch('meal_entries'); if (!i) { const x = { id: id(), ...b, image_url: b.image_url || null, created_by: '김하나' }; meals.push(x); return { meal: x } } if (m === 'DELETE') return drop(meals, i); return { meal: patch(meals, i, s === 'move' ? { meal_date: b.date } : b) } }
  if (a === 'timelines') { if (m === 'GET') return { timelines: q.get('archived') ? past : tl() }; touch('schedule_timelines'); if (!i) timelines.push({ id: id(), title: b.title, assignee: b.assignee || null, status: b.status || null }); else if (m === 'DELETE') drop(timelines, i); else if (s === 'toggle') { const x = timelines.find(v => v.id === +i); x.status = x.status === 'done' ? 'todo' : 'done' } else patch(timelines, i, Object.fromEntries(Object.entries(b).map(([k, v]) => [k, v || null]))); return { timelines: tl() } }
  if (a === 'projects') {
    if (m === 'GET') return { projects: projects.map(project), clients }
    touch('projects'); if (!i) { const x = { tasks: [], notes: [], progress: 0, ...b, id: id(), client_id: b.client_id || null, start_date: b.start_date || null, due_date: b.due_date || null }; projects.unshift(x); return { id: x.id } }
    const x = projects.find(v => v.id === +i); if (s === 'tasks') { x.tasks.push({ id: id(), title: b.title, done: false, due_date: b.due_date || null }); return { id: seq } } if (s === 'notes') { x.notes.unshift({ id: id(), body: b.body, created_at: today }); return { id: seq } }
    if (m === 'DELETE') return drop(projects, i); patch(projects, i, { ...b, ...('client_id' in b && { client_id: b.client_id || null }) }); return { ok: true }
  }
  if (a === 'tasks') { touch('project_tasks'); for (const x of projects) { const k = x.tasks.find(v => v.id === +i); if (k) { if (s === 'toggle') k.done = !k.done; else drop(x.tasks, i) } } return { ok: true } }
  if (a === 'notes') { for (const x of projects) drop(x.notes, i); return { ok: true } }
  if (a === 'workspace') return { folders, contracts: contracts.map(row), clients: clients.map(c => ({ ...c, accounts: accounts.filter(x => x.client_id === c.id).map(x => ({ ...x, label: kinds.find(k => k.key === x.category)?.label ?? '기타' })), contacts: contacts.filter(x => x.client_id === c.id) })), categories: kinds }
  if (a === 'clients') { touch('clients'); if (!i) { clients.push({ id: id(), name: b.name, color: 'blue', icon: b.icon || null }); return { id: seq } } if (i === 'order') { clients = b.ids.map(n => clients.find(c => c.id === n)); return { ok: true } } if (s === 'accounts') { accounts.push({ id: id(), client_id: +i, ...b }); return { id: seq } } if (s === 'contacts') { contacts.push({ id: id(), client_id: +i, ...b }); return { id: seq } } if (m === 'DELETE') return drop(clients, i); patch(clients, i, b); return { ok: true } }
  if (a === 'accounts') {
    touch('client_accounts'); if (i === 'sort') { const x = { id: id(), client_id: b.client_id ?? 13, category: 'web', username: 'fromai', password: 'Sample-9999', url: '', memo: '' }; accounts.push(x); const y = { id: id(), client_id: x.client_id, name: '심청', role: '직원', phone: '010-0000-0009', email: '', memo: '' }; contacts.push(y); return { added: [x], contacts: [y], filled: [], made: [], say: '계정 1개와 연락처 1개를 넣었어요' } }
    if (i === 'unsort') { accounts = accounts.filter(x => !b.ids.includes(x.id)); contacts = contacts.filter(x => !b.contacts.includes(x.id)); return { ok: true } } if (m === 'DELETE') return drop(accounts, i); patch(accounts, i, b); return { ok: true }
  }
  if (a === 'contacts') { touch('client_contacts'); if (m === 'DELETE') return drop(contacts, i); patch(contacts, i, b); return { ok: true } }
  if (a === 'contract-folders') { touch('contract_folders'); if (!i) { folders.push({ id: id(), ...b }); return { id: seq } } if (i === 'order') { folders = b.ids.map(n => folders.find(c => c.id === n)); return { ok: true } } if (m === 'DELETE') return drop(folders, i); patch(folders, i, b); return { ok: true } }
  if (a === 'contracts') { if (!i) { const c = contract(id(), b.gap_company, '', 0, { folder_id: b.folder_id || null }); contracts.push(c); return { contract: full(c) } } const c = contracts.find(x => x.id === +i); if (!c) throw err(404, '지워진 계약서예요.'); if (s === 'doc') return doc(c); if (m === 'GET') return { contract: full(c) }; touch('contracts'); if (m === 'DELETE') return drop(contracts, i); patch(contracts, i, { ...b, ...('folder_id' in b && { folder_id: b.folder_id || null }), updated_at: now() }); return { contract: full(c) } }
  if (a === 'quotes') { if (m === 'GET') return { quotes, canPreview: true }; touch('medinity_quotes'); if (m === 'DELETE') return drop(quotes, i); patch(quotes, i, b); return { ok: true } }
  if (a === 'phrases') { if (m === 'GET') return { phrases, talks }; touch('quick_phrases'); if (!i) { phrases.unshift({ id: id(), ...b, created_by: '김하나', created_at: today }); return { id: seq } } if (m === 'DELETE') return drop(phrases, i); patch(phrases, i, b); return { ok: true } }
  if (a === 'talks') { touch('talk_notes'); if (!i) { talks.unshift({ id: id(), name: '성춘향', who: '라마바 학원 실장', summary: b.text.slice(0, 80), todo: '자료 보내기', span: '이번 주', updated: today }); return { id: seq, name: '성춘향', before: null } } if (m === 'DELETE') return drop(talks, i); patch(talks, i, b); return { ok: true } }
  if (a === 'settings') {
    if (!i) return { profile, owner: true, categories: cats, statuses, accountCategories: kinds }
    if (i === 'access') return { summary: staff.map((name, k) => ({ name, today_sec: 5400 - k * 3000, week_sec: 88000, month_sec: 390000, last_at: now() })), days: staff.flatMap(name => [0, 1, 2].map(n => ({ name, day: add(today, -n), seconds: 20000 - n * 3000, first_at: add(today, -n) + 'T00:10:00Z', last_at: add(today, -n) + 'T09:20:00Z', sessions: 3 + n }))) }
    if (i === 'profile') { Object.assign(profile, b); touch('admin_profiles'); return { profile } }
    const list = i === 'categories' ? cats : i === 'statuses' ? statuses : kinds; touch('event_categories'); if (!s) { list.push({ id: id(), key: 'k' + seq, usage: 0, is_done: false, ...b }); return { id: seq } } if (t === 'move') { const k = list.findIndex(x => x.id === +s), o = k + (b.dir === 'up' ? -1 : 1); [list[k], list[o]] = [list[o], list[k]]; return { ok: true } } if (m === 'DELETE') return drop(list, s); patch(list, s, b); return { ok: true }
  }
  throw err(404, '없는 주소예요. ' + p.join('/'))
}

function collab(m, p, q, b, me) {
  const [a, i, s] = p, inside = me === 'staff', self = partners[0], cid = +(q.get('client') ?? b.client)
  if (a === 'logout') return { ok: true }
  if (a === 'home') return inside ? { me: { name: '김하나', owner: true, can: all }, clients: clients.map(({ id, name, icon, color }) => ({ id, name, icon, color })), partners } : { me: { name: self.name, owner: false, can: self.can }, clients: clients.filter(c => self.clientIds.includes(c.id)) }
  if (!inside && !self.clientIds.includes(cid) && m === 'GET') throw err(403, '볼 수 없는 폴더예요.')
  if (a === 'accounts') return { accounts: accounts.filter(x => x.client_id === cid).map(x => ({ id: x.id, category: x.category, categoryLabel: kinds.find(k => k.key === x.category)?.label ?? '기타', label: null, url: x.url || null, username: x.username, password: x.password || null, memo: x.memo || null })) }
  if (a === 'calendar') { if (m === 'GET') return { events: shared.filter(e => e.client === cid).map(e => ({ ...e, editable: inside || e.mine })) }; if (m === 'DELETE') return drop(shared, i); const x = { title: b.title, date: b.date, endDate: b.endDate || null, time: b.time || null, memo: b.memo }; if (i) patch(shared, i, x); else shared.push({ id: id(), client: cid, by: inside ? '김하나' : self.name, mine: !inside, ...x }); return { ok: true, id: seq } }
  if (a === 'reports') {
    const out = r => ({ ...r, partnerName: self.name, requestedBy: '김하나', requestedAt: now(), editable: !inside })
    if (m === 'GET') return { reports: reports.filter(r => r.client === cid).map(out) }; if (m === 'DELETE') return drop(reports, i)
    if (inside) { reports.unshift({ id: id(), client: cid, kind: b.kind, title: b.kind === 'weekly' ? '주간 진행 보고' : b.title, message: b.message, weekStart: b.weekStart, dueDate: b.dueDate || null, status: 'requested', progress: null, done: null, next: null, issue: null, submittedAt: null }); return { ok: true } }
    const old = reports.find(r => r.id === +i); if ((!old || old.kind === 'weekly') && !(b.progress >= 0 && b.progress <= 100)) throw err(400, '진행도를 0부터 100까지로 적어 주세요.')
    const x = { status: 'submitted', progress: b.progress, done: b.done, next: b.next, issue: b.issue, submittedAt: now() }; if (old) Object.assign(old, x); else reports.unshift({ id: id(), client: cid, kind: 'weekly', title: '주간 진행 보고', message: null, weekStart: b.weekStart, dueDate: null, ...x }); return { ok: true }
  }
  if (a === 'handover') { if (m === 'GET') return hand[cid] ?? { body: '', updatedAt: null, updatedBy: null }; hand[cid] = { body: b.body, updatedAt: now(), updatedBy: '김하나' }; return { ok: true } }
  if (a === 'partners' && inside) { if (b.clientIds && !b.clientIds.length) throw err(400, '볼 수 있는 폴더를 골라 주세요.'); if (!i) { const x = { id: id(), loginId: b.loginId, name: b.name, active: true, clientIds: b.clientIds, can: b.can, lastLoginAt: null }; partners.push(x); return { partner: x, password: 'sample-pass-01' } } if (s === 'password') return { password: 'sample-pass-02' }; if (m === 'DELETE') return drop(partners, i); return { partner: patch(partners, i, { name: b.name, clientIds: b.clientIds, can: b.can, active: b.active }) } }
  throw err(404, '없는 주소예요.')
}

http.createServer(async (req, res) => {
  const u = new URL(req.url, 'http://x'), p = u.pathname.split('/').filter(Boolean), chunks = []
  for await (const c of req) chunks.push(c)
  const raw = Buffer.concat(chunks), send = (s, o, h = {}) => { res.writeHead(s, { 'content-type': 'application/json; charset=utf-8', ...h }); res.end(JSON.stringify(o)) }
  if (req.method !== 'GET') fs.appendFileSync(path.join(dir, 'calls.txt'), `${req.method} ${u.pathname} ${raw.length < 3000 && !u.pathname.includes('upload') ? raw.toString() : raw.length + '바이트'}\n`)
  try {
    if (u.pathname === '/mock.png') { res.writeHead(200, { 'content-type': 'image/png' }); return res.end(png) }
    if (p[0] === 'download') { const f = path.join(dir, 'download', path.basename(u.pathname)); if (!fs.existsSync(f)) return send(404, {}); res.writeHead(200); return fs.createReadStream(f).pipe(res) }
    const up = u.pathname.endsWith('/upload'), b = !up && raw.length ? JSON.parse(raw) : {}, ck = req.headers.cookie ?? ''
    if (u.pathname === '/api/admin/login') return b.id === 'staff' && b.password === 'sample' ? send(200, { ok: true }, { 'set-cookie': 'jl_admin=sample-staff; Path=/; HttpOnly' }) : send(401, { error: '아이디나 비밀번호가 맞지 않아요.' })
    if (u.pathname === '/api/partner/login') return b.id === 'partner' && b.password === 'sample' ? send(200, { ok: true }, { 'set-cookie': 'jl_partner=sample-partner; Path=/; HttpOnly' }) : send(401, { error: '아이디나 비밀번호가 맞지 않아요.' })
    if (u.pathname === '/api/admin/signup') return send(200, { ok: true, pending: false })
    if (p[1] === 'partner') { if (ck !== 'jl_partner=sample-partner') return send(401, { error: '로그인이 필요해요.' }); return send(200, collab(req.method, p.slice(2), u.searchParams, b, 'partner')) }
    if (ck !== 'jl_admin=sample-staff') return send(401, { error: '로그인이 필요해요.' })
    if (up) return send(200, { url: '/mock.png' })
    if (p[2] === 'me') return send(200, { name: profile.name, position: profile.position, avatarUrl: profile.avatar_url, owner: true })
    if (p[2] === 'members') { if (req.method === 'GET') return send(200, { canApprove: true, members }); if (b.action === 'remove') members = members.filter(x => x.id !== +p[3]); else patch(members, p[3], { status: b.action === 'approve' ? 'approved' : 'rejected' }); return send(200, { ok: true }) }
    if (p[2] === 'collab') return send(200, collab(req.method, p.slice(3), u.searchParams, b, 'staff'))
    send(200, app(req.method, p.slice(3), u.searchParams, b))
  } catch (e) { if (!e.status) console.error(e); send(e.status ?? 500, { error: e.status ? e.message : '서버에 문제가 생겼어요.' }) }
}).listen(port, '127.0.0.1', () => console.log('가짜 서버 켜짐 ' + port))
