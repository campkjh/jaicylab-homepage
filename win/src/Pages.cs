using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace JaicyDesk
{
    static class Bits
    {
        public static readonly (string key, string label)[] States = { ("planning", "기획"), ("in_progress", "진행중"), ("review", "검수"), ("done", "완료"), ("paused", "보류") };
        public static Border State(string s) => U.Chip(States.FirstOrDefault(x => x.key == s).label ?? s, s == "in_progress" ? "green" : s == "review" ? "amber" : s == "done" ? "blue" : "gray");
        /// <summary>프로젝트 이름 밑에 적는 폴더 이름 — 이름이 같으면 두 번 적지 않는다</summary>
        public static string Folder(J p) => p["client_name"].Text == null ? "미지정" : p["client_name"].Str == p["name"].Str ? null : p["client_name"].Str;
        public static FrameworkElement Progress(int v) => U.Cols(10, U.Bar(v).Star(), U.Txt(v + "%", 12.5, Look.W5, C.Muted).Do(t => t.TextAlignment = TextAlignment.Right).W(36));
        public static List<Item> Marks(string icon, Action<string> pick)
        {
            var all = new[] { "📁", "🏥", "🏢", "🏠", "🏫", "🛒", "🍽️", "☕", "💇", "💄", "💪", "🎨", "🎬", "🎵", "📱", "💻", "🚗", "✈️", "⚖️", "💰", "📚", "🐶", "🌿", "⭐", "❤️" };
            return new List<Item> { new Item("사진 고르기", () => { var i = Files.Picture(); if (i != null) Shell.Now.Run(async () => pick(await Api.Upload(i, "avatar"))); }), new Item("이모지", null, false, false, null, all.Select(e => new Item(e, () => pick(e), e == icon)).ToList()), icon == null ? null : new Item("지우기", () => pick(null), false, true) };
        }
        /// <summary>아이콘 + 이름 칸</summary>
        public static FrameworkElement Mark(string name, string icon, Action<string> pick, UIElement field)
        {
            Tap b = null;
            b = new Tap(new Border { Background = C.None, Child = U.Avatar(name, icon, 56) }, () => Menus.Pop(b, Marks(icon, pick)), C.None) { VerticalAlignment = VerticalAlignment.Bottom }.Help("아이콘 바꾸기");
            return U.Cols(12, b, field.Star());
        }
        public static FrameworkElement Num(string s, bool dim = false) => U.Txt(s, 14, Look.W5, dim ? C.Muted : C.Ink);
    }

    // ─────────── 대시보드

    sealed class HomePage : Page
    {
        readonly Feed _f = new Feed("dashboard");
        public HomePage() : base("대시보드") { }
        protected override bool Railed => false;
        public override string[] Tables => new[] { "projects", "project_tasks", "clients", "schedule_events", "event_categories" };
        protected override Feed[] Busy => new[] { _f };
        string[] Week { get { var a = Day.Add(Day.Today, -Day.Weekday(Day.Today)); return Enumerable.Range(0, 7).Select(i => Day.Add(a, i)).ToArray(); } }
        protected override async Task<bool> Fetch() { var a = _f.Load(); foreach (var ym in Week.Select(Day.Ym).Distinct()) await Months.Need(ym); await a; return true; }

        protected override void Draw()
        {
            var bar = new Tiles(0, 0, 7, Week.Select((d, i) =>
            {
                var n = Months.On(d)["events"].Arr.Count;
                return (UIElement)U.RowBtn(new VBox(5, U.Txt(Day.Names[i], 12.5, Look.W5, i == 0 ? C.Red : i == 6 ? C.Sat : C.Muted).Mid2(), U.Txt(Day.Num(d).ToString(), 18, Look.W6).Mid2(), U.Txt(n > 0 ? n + "건" : " ", 12, Look.W6, C.BrandInk).Mid2()), () => { Shell.Now.OpenDay = d; Shell.Now.Go("schedule"); }, d == Day.Today, 12, double.NaN, new Thickness(0, 12, 0, 12));
            }));
            var all = new VBox(0, new Border { Child = bar, BorderBrush = C.Line, BorderThickness = new Thickness(0, 0, 0, 1), Padding = new Thickness(0, 6, 0, 16) });
            if (!_f.Ready) all.Children.Add(U.Loading(160));
            else
            {
                var s = _f.J["stats"];
                var nums = new List<(string, int, string, string)> { ("진행 중 프로젝트", s["active_projects"].Int, "개", "projects"), ("남은 할 일", s["open_tasks"].Int, "개", "projects"), ("오늘까지 마감", s["due_tasks"].Int, "개", "projects"), ("클라이언트", s["total_clients"].Int, "곳", "accounts") };
                foreach (var p in Months.Leave(int.Parse(Day.Today.Substring(0, 4)))["people"].Arr) nums.Add((p["name"].Str + " 휴가", p["left"].Int, "/ " + p["total"].Int, "leave"));
                all.Children.Add(new Tiles(8, 0, 3, nums.Select(n => (UIElement)U.RowBtn(new VBox(5, U.Txt(n.Item1, 13, Look.W5, C.Soft), U.Cols(3, U.Txt(n.Item2.ToString(), 23, Look.W7, n.Item2 < 0 ? C.Danger : C.Ink), U.Txt(n.Item3, 14, Look.W6, C.Muted).Do(t => t.VerticalAlignment = VerticalAlignment.Bottom).At(0, 0, 0, 3)).Left()),
                    () => { if (n.Item4 == "leave") Shell.Now.OpenLeave = true; Shell.Now.Go(n.Item4 == "leave" ? "schedule" : n.Item4); }, false, 12, double.NaN, new Thickness(12, 10, 12, 10)))).At(-12, 26, -12));
                all.Children.Add(U.Cols(36, Tasks().Top().Star(), Projects().Top().Star()).At(0, 34));
            }
            Main(all);
        }
        static FrameworkElement Top(string t, int n) => U.Cols(6, U.Txt(t, 16, Look.W6), U.Txt(n.ToString(), 16, Look.W6, C.Muted), U.Space()).At(0, 0, 0, 8);
        FrameworkElement Tasks()
        {
            var l = _f.J["tasks"].Arr; var v = new VBox(0, Top("할 일", l.Count)); var i = 0;
            if (l.Count == 0) v.Children.Add(U.Empty("할 일이 없어요"));
            foreach (var t in l)
            {
                var d = t["due_date"].Text; var n = d == null ? 0 : Day.Diff(Day.Today, d);
                v.Children.Add(U.Under(U.Cols(10, U.IconBtn("AdmCircle", "완료", () => Send("POST", $"tasks/{t.Id}/toggle"), 19, 28, null, C.Brand),
                    U.RowBtn(U.Two(t["title"].Str, t["project_name"].Str).Do(x => ((TextBlock)((VBox)x).Children[0]).FontWeight = Look.W5), () => { Shell.Now.OpenProject = t["project_id"].Int; Shell.Now.Go("projects"); }, false, 8, 46).Star(),
                    d == null ? null : U.Txt(n < 0 ? -n + "일 지남" : n == 0 ? "오늘" : n == 1 ? "내일" : n + "일 남음", 12.5, Look.W5, n < 0 ? C.Danger : n == 0 ? C.BrandInk : n == 1 ? C.Soft : C.Muted)), 54).Rise(First ? i++ : 99));
            }
            return v;
        }
        FrameworkElement Projects()
        {
            var l = _f.J["projects"].Arr; var v = new VBox(0, Top("진행 중 프로젝트", l.Count)); var i = 0;
            if (l.Count == 0) v.Children.Add(U.Empty("진행 중인 프로젝트가 없어요"));
            foreach (var p in l)
                v.Children.Add(U.Under(U.RowBtn(U.Cols(12, U.Avatar(p["name"].Str, p["icon"].Text), U.Two(p["name"].Str, Bits.Folder(p)).Star(), Bits.State(p["status"].Str), Bits.Progress(p["progress"].Int).W(150)), () => { Shell.Now.OpenProject = p.Id; Shell.Now.Go("projects"); }, false, 12, 54, new Thickness(10, 0, 10, 0)).At(-10, 0, -10), 55).Rise(First ? i++ : 99));
            return v;
        }
    }

    // ─────────── 프로젝트

    sealed class ProjectsPage : Page
    {
        readonly Feed _f = new Feed("projects");
        string _client = "all";
        Table _t;
        readonly VBox _side = new VBox(6);
        public ProjectsPage() : base("프로젝트")
        {
            Seek = new Field("", "이름 · 클라이언트", icon: "AdmSearch").On(q => Draw());
            Rail.Children.Add(Group("찾기", new[] { Seek })); Rail.Children.Add(_side);
            Buttons(U.Btn("새 프로젝트", New));
        }
        public override string[] Tables => new[] { "projects", "project_tasks", "project_notes", "clients" };
        protected override Feed[] Busy => new[] { _f };
        protected override Task<bool> Fetch() => _f.Load();
        public override void New() => Open("new");
        public override void Arrive() { if (!_f.Ready || Shell.Now.OpenProject == 0) return; var id = Shell.Now.OpenProject; Shell.Now.OpenProject = 0; if (OpenKey != id.ToString()) Open(id.ToString()); if (_rows.TryGetValue(id.ToString(), out var r)) r.BringIntoView(); }
        readonly Dictionary<string, Border> _rows = new Dictionary<string, Border>();
        protected override void Picked(string key) => _t?.Select(key);
        List<(string key, string label)> Clients => new[] { ("0", "미지정") }.Concat(_f.J["clients"].Arr.Select(c => (c.Id.ToString(), c["name"].Str))).ToList();

        protected override void Draw()
        {
            Tabs(new[] { ("all", "전체", 0) }.Concat(Bits.States.Select(s => (s.key, s.label, 0))).ToArray());
            var all = _f.J["projects"].Arr;
            string Of(J p) => p["client_id"].Int.ToString();
            var used = Clients.Where(c => all.Any(p => Of(p) == c.key)).ToList();
            var g = Group("클라이언트", new[] { U.Pick("전체", _client == "all", () => { _client = "all"; Draw(); }, all.Count) }.Concat(used.Where(c => c.key != "0").Concat(used.Where(c => c.key == "0")).Select(c => U.Pick(c.label, _client == c.key, () => { _client = c.key; Draw(); }, all.Count(p => Of(p) == c.key), _f.J["clients"].Arr.FirstOrDefault(x => x.Id.ToString() == c.key)?["icon"].Text, c.key != "0"))));
            _side.Children.Clear(); _side.Children.Add(g);
            var q = Seek.Value;
            var rows = all.Where(p => (Tab == "all" || p["status"].Str == Tab) && (_client == "all" || Of(p) == _client) && (q.Length == 0 || U.Has(p["name"].Str + " " + p["client_name"].Str, q))).ToList();
            _rows.Clear(); _t = null;
            var v = new VBox(0, Count(rows.Count));
            if (!_f.Ready) v.Children.Add(U.Loading(160));
            else if (rows.Count == 0) v.Children.Add(U.Empty("프로젝트가 없어요"));
            else
            {
                v.Children.Add(_t = new Table(new Col("프로젝트"), new Col("상태", 84), new Col("진척도", 0, .24, 2), new Col("할 일", 72, 0, 3, true), new Col("마감", 104, 0, 4, true)) { Fresh = First });
                foreach (var p in rows)
                {
                    var left = p["tasks"].Arr.Count(t => !t["done"].Bool); var key = p.Id.ToString();
                    _rows[key] = _t.Add(key, () => Toggle(key), () => new[] { new Item("삭제", () => Remove(p), false, true) },
                        U.Cols(11, U.Avatar(p["name"].Str, p["icon"].Text), U.Two(p["name"].Str, Bits.Folder(p)).Star()), Bits.State(p["status"].Str), Bits.Progress(p["progress"].Int), Bits.Num(left.ToString(), left == 0), Bits.Num(p["due_date"].Text == null ? "—" : Day.Word(p["due_date"].Str), p["due_date"].Text == null));
                }
                _t.Select(OpenKey);
            }
            Main(v);
        }
        void Remove(J p) => Shell.Now.Delete("프로젝트를 지울까요?", p["name"].Str + " · 할 일과 메모도 같이 지워져요.", () => { if (OpenKey == p.Id.ToString()) Shut(); Send("DELETE", "projects/" + p.Id); });

        // 새 프로젝트에 적는 중인 값
        string _name = "", _icon, _pick = "0", _state = "planning", _start, _due, _note = "";
        protected override Pane Detail(string key)
        {
            if (key == "new")
            {
                Tap add = null; var busy = false;
                void Add()
                {
                    if (_name.Trim().Length == 0 || busy) return; busy = true; add.Off(true);
                    // 클라이언트를 안 고르면 서버가 같은 이름의 계정 폴더를 만들어 잇는다
                    Send("POST", "projects", Make.D("name", _name.Trim(), "icon", _icon ?? "", "client_id", int.Parse(_pick), "status", _state, "description", _note, "start_date", _start ?? "", "due_date", _due ?? ""),
                        j => { _name = _note = ""; _icon = _start = _due = null; _pick = "0"; _state = "planning"; Shut(); Shell.Now.OpenProject = j["id"].Int; }, () => { busy = false; add.Off(false); });
                }
                add = U.Foot("추가", Add, _name.Trim().Length == 0);
                var n = new Field(_name).On(x => { _name = x; add.Off(x.Trim().Length == 0); }).Enter(Add);
                U.Later(.5, () => { if (OpenKey == "new") n.Box.Focus(); });
                return new Pane("새 프로젝트", null, null, new VBox(14,
                    Bits.Mark(_name, _icon, i => { _icon = i; RedrawPane(); }, U.Labeled("이름", n)),
                    U.Pair(U.Labeled("클라이언트", Boxes.Select(Clients.Select(c => c.key == "0" ? ("0", "같은 이름으로 만들기") : c), _pick, x => _pick = x)), U.Labeled("상태", Boxes.Select(Bits.States, _state, x => _state = x))),
                    U.Pair(U.Labeled("시작일", Boxes.Date(_start, x => _start = x, "없음", brief: false)), U.Labeled("마감일", Boxes.Date(_due, x => _due = x, "없음", true, () => _start))),
                    U.Labeled("설명", new Field(_note, "", true, 110).On(x => _note = x))), new[] { add });
            }
            var p = _f.J["projects"].Arr.FirstOrDefault(x => x.Id.ToString() == key);
            if (p == null) return null;
            // 서버는 모든 칸을 한꺼번에 받는다 — 지금 화면 자료에 바꾼 칸만 얹어 보낸다
            void Save(string k, object val)
            {
                J made = null;
                _f.Put(_f.J.With("projects", _f.J["projects"].Arr.Select(x =>
                {
                    if (x.Id != p.Id) return x.Raw;
                    made = x.With(k, val);
                    if (k == "client_id") made = made.With("client_name", (int)val == 0 ? null : Clients.FirstOrDefault(c => c.key == val.ToString()).label);
                    return made.Raw;
                }).ToArray()));
                if (made == null) return;
                Redraw();
                Send("PATCH", "projects/" + p.Id, Make.D("name", made["name"].Str, "client_id", made["client_id"].Int, "status", made["status"].Str, "progress", made["progress"].Int, "description", made["description"].Str, "start_date", made["start_date"].Str, "due_date", made["due_date"].Str));
            }
            string due = null;
            Tap put = null; var task = new Field("", "할 일").Quick();
            void AddTask() { var t = task.Value; if (t.Length == 0) return; task.Value = ""; Send("POST", $"projects/{p.Id}/tasks", Make.D("title", t, "due_date", due ?? "")); }
            put = U.Btn("추가", AddTask, 44).Off(true); task.On(x => put.Off(x.Length == 0)).Enter(AddTask);
            var tasks = p["tasks"].Arr; var lines = new VBox();
            foreach (var t in tasks)
            {
                var done = t["done"].Bool; var bin = U.IconBtn("AdmBin", "삭제", () => Send("DELETE", "tasks/" + t.Id), 14, 26, null, C.Red); bin.Opacity = 0;
                var row = U.Under(U.Cols(6, U.IconBtn(done ? "AdmCheckCircle" : "AdmCircle", done ? "완료 취소" : "완료", () => Send("POST", $"tasks/{t.Id}/toggle"), 19, 28, done ? C.Brand : C.Muted, C.Brand),
                    U.Txt(t["title"].Str, 14, Look.W5, done ? C.Muted : C.Ink).Do(x => { if (done) x.TextDecorations = TextDecorations.Strikethrough; }).Star(), t["due_date"].Text == null ? null : U.Txt(Day.Word(t["due_date"].Str), 12.5, Look.W5, !done && Day.Before(t["due_date"].Str, Day.Today) ? C.Danger : C.Muted), bin).At(-4), 44);
                row.Background = C.None; row.MouseEnter += (s, e) => bin.Opacity = 1; row.MouseLeave += (s, e) => bin.Opacity = 0;
                lines.Children.Add(row);
            }
            Tap save = null; var note = new Field("", "메모", true, 64).Quick();
            void AddNote() { var t = note.Value.Trim(); if (t.Length == 0) return; note.Value = ""; Send("POST", $"projects/{p.Id}/notes", Make.D("body", t)); }
            save = U.Btn("추가", AddNote).Right(); save.Visibility = Visibility.Collapsed; note.On(x => save.Visibility = x.Trim().Length > 0 ? Visibility.Visible : Visibility.Collapsed);
            note.Box.PreviewKeyDown += (s, e) => { if (e.Key == Key.Enter && Keyboard.Modifiers == ModifierKeys.Control) { e.Handled = true; AddNote(); } };
            var notes = new VBox(8);
            foreach (var n in p["notes"].Arr)
            {
                var bin = U.IconBtn("AdmBin", "삭제", () => Send("DELETE", "notes/" + n.Id), 13, 24, null, C.Red); bin.Opacity = 0;
                var card = new Border { Background = C.Fill, CornerRadius = new CornerRadius(12), Padding = new Thickness(14, 7, 10, 13), Child = new VBox(2, U.Cols(4, U.Txt(n["created_at"].Str, 12, Look.W4, C.Muted).Star(), bin), U.Long(n["body"].Str)) };
                card.MouseEnter += (s, e) => bin.Opacity = 1; card.MouseLeave += (s, e) => bin.Opacity = 0;
                notes.Children.Add(card);
            }
            return new Pane("프로젝트", null, new[] { U.Bin("프로젝트 삭제", () => Remove(p)) }, new VBox(14,
                Bits.Mark(p["name"].Str, p["icon"].Text, i => Send("PATCH", "projects/" + p.Id, Make.D("icon", i ?? "")), U.Labeled("이름", new Field(p["name"].Str).Auto(x => { if (x.Length > 0) Save("name", x); }))),
                U.Pair(U.Labeled("클라이언트", Boxes.Select(Clients, p["client_id"].Int.ToString(), x => Save("client_id", int.Parse(x)))), U.Labeled("상태", Boxes.Select(Bits.States, p["status"].Str, x => Save("status", x)))),
                U.Pair(U.Labeled("시작일", Boxes.Date(p["start_date"].Text, x => Save("start_date", x ?? ""), "없음")), U.Labeled("마감일", Boxes.Date(p["due_date"].Text, x => Save("due_date", x ?? ""), "없음"))),
                U.Labeled("진척도", Boxes.Slide(p["progress"].Int, x => Save("progress", x))),
                U.Labeled("설명", new Field(p["description"].Str, "", true, 90).Auto(x => Save("description", x))),
                U.Section("할 일", tasks.Count(t => !t["done"].Bool), U.Cols(8, task.Star(), Boxes.Date(null, x => due = x, "마감일", true, null, true).W(104), put), lines),
                U.Section("메모", p["notes"].Arr.Count, note, save, notes)), null);
        }
    }

    // ─────────── 견적함

    sealed class QuotesPage : Page
    {
        readonly Feed _f = new Feed("quotes");
        string _step = "all"; Table _t; readonly VBox _side = new VBox(6);
        static readonly (string key, string label, string tone)[] States = { ("new", "신규", "sky"), ("contacted", "연락함", "amber"), ("done", "완료", "green") }, Steps = { ("inquiry", "견적 문의", "gray"), ("requested", "개발 의뢰", "indigo"), ("done", "개발 완료", "green") };
        static readonly (string key, string label)[] Dev = { ("googleId", "구글 아이디"), ("googlePw", "구글 비번"), ("naverId", "네이버 아이디"), ("naverPw", "네이버 비번"), ("cardNumber", "카드번호"), ("cardExpiry", "유효기간"), ("cardCvc", "CVC"), ("bizNumber", "사업자번호"), ("address", "주소"), ("ceo", "대표자") };
        public QuotesPage() : base("견적함") { Seek = new Field("", "이름 · 전화 · 메모", icon: "AdmSearch").On(q => Draw()); Rail.Children.Add(Group("찾기", new[] { Seek })); Rail.Children.Add(_side); }
        public override string[] Tables => new[] { "medinity_quotes" };
        protected override Feed[] Busy => new[] { _f };
        protected override Task<bool> Fetch() => _f.Load();
        protected override void Picked(string key) => _t?.Select(key);
        static string Name(J q) => q["title"].Text ?? q["clinic_name"].Text ?? q["contact_name"].Text ?? "견적 요청 " + q.Id;
        void Set(J q, string s) { if (q["status"].Str == s) return; _f.Put(_f.J.With("quotes", _f.J["quotes"].Arr.Select(x => x.Id == q.Id ? x.With("status", s).Raw : x.Raw).ToArray())); Redraw(); Send("PATCH", "quotes/" + q.Id, Make.D("status", s)); }

        protected override void Draw()
        {
            var all = _f.J["quotes"].Arr;
            Tabs(new[] { ("all", "전체", 0) }.Concat(States.Select(s => (s.key, s.label, s.key == "new" ? all.Count(q => q["status"].Str == "new") : 0))).ToArray());
            _side.Children.Clear();
            _side.Children.Add(Group("단계", new[] { U.Pick("전체", _step == "all", () => { _step = "all"; Draw(); }, all.Count) }.Concat(Steps.Select(s => U.Pick(s.label, _step == s.key, () => { _step = s.key; Draw(); }, all.Count(q => q["req_status"].Str == s.key))))));
            var w = Seek.Value;
            var rows = all.Where(r => (Tab == "all" || r["status"].Str == Tab) && (_step == "all" || r["req_status"].Str == _step) && (w.Length == 0 || U.Has(string.Join(" ", new[] { "title", "clinic_name", "contact_name", "phone", "email", "memo" }.Select(k => r[k].Str)), w))).ToList();
            _t = null; var v = new VBox(0, Count(rows.Count));
            if (!_f.Ready) v.Children.Add(U.Loading(160)); else if (rows.Count == 0) v.Children.Add(U.Empty("견적 요청이 없어요"));
            else
            {
                v.Children.Add(_t = new Table(new Col("이름"), new Col("상태", 84), new Col("단계", 104, 0, 3), new Col("합계", 130, 0, 1, true), new Col("접수", 110, 0, 2, true)) { Fresh = First });
                foreach (var r in rows)
                {
                    var key = r.Id.ToString(); var st = States.FirstOrDefault(s => s.key == r["status"].Str); var sp = Steps.FirstOrDefault(s => s.key == r["req_status"].Str);
                    _t.Add(key, () => Toggle(key), () => States.Select(s => new Item(s.label, () => Set(r, s.key), r["status"].Str == s.key)).Concat(r["phone"].Text == null ? new Item[0] : new[] { Item.Bar, new Item("전화번호 복사", () => Shell.Now.Copy(r["phone"].Str, "전화번호")) }),
                        U.Two(Name(r), string.Join(" · ", new[] { "contact_name", "phone", "email" }.Select(k => r[k].Text).Where(x => x != null))), st.key == null ? new Border() : U.Chip(st.label, st.tone), sp.key == null ? new Border() : U.Chip(sp.label, sp.tone), U.Txt(Clock.Won(r["total"].Long), 14, Look.W6), Bits.Num(Day.Word(r["created_at"].Str.Split('T', ' ')[0])));
                }
                _t.Select(OpenKey);
            }
            Main(v);
        }
        protected override Pane Detail(string key)
        {
            var q = _f.J["quotes"].Arr.FirstOrDefault(x => x.Id.ToString() == key);
            if (q == null) return null;
            var info = new VBox(0);
            foreach (var x in new[] { ("담당자", "contact_name"), ("전화", "phone"), ("이메일", "email") }) if (q[x.Item2].Text != null) info.Children.Add(U.Info(x.Item1, q[x.Item2].Str));
            if (q["reference_url"].Text is string u) info.Children.Add(U.Info("레퍼런스", u, () => U.Open(u)));
            info.Children.Add(U.Info("공급가", Clock.Won(q["subtotal"].Long))); info.Children.Add(U.Info("합계", Clock.Won(q["total"].Long)));
            var v = new VBox(14, new VBox(4, U.Txt(Name(q), 19, Look.W7).Wrap(), U.Txt(q["created_at"].Str.Replace("T", " ").PadRight(16).Substring(0, 16), 13, Look.W4, C.Muted)), new Tiles(6, 0, 3, States.Select(s => U.Pick(s.label, q["status"].Str == s.key, () => Set(q, s.key)))), info);
            if (q["memo"].Text != null) v.Children.Add(new Border { Background = C.Fill, CornerRadius = new CornerRadius(12), Padding = new Thickness(14), Child = U.Long(q["memo"].Str) });
            var picks = q["selections"].Arr;
            if (picks.Count > 0) { var l = new VBox(); foreach (var s in picks) l.Children.Add(U.Under(U.Cols(8, U.Txt(s["label"].Str).Star(), U.Txt(s["price"].Long == 0 ? "포함" : Clock.Won(s["price"].Long), 14, Look.W5, C.Soft)), 40)); v.Children.Add(U.Section("고른 항목", picks.Count, l)); }
            var dev = q["dev"].Obj.Where(x => new J(x.Value).Text != null && !(x.Value is System.Collections.IDictionary) && !(x.Value is object[])).ToList();
            if (dev.Count > 0) { var l = new VBox(); foreach (var d in Dev.Where(d => q["dev"][d.key].Text != null)) l.Children.Add(U.Info(d.label, q["dev"][d.key].Str)); v.Children.Add(U.Section("개발 의뢰", null, l)); }
            return new Pane("접수 " + q.Id, null, new[] { U.Bin("견적 요청 삭제", () => Shell.Now.Delete("견적 요청을 지울까요?", Name(q), () => { Shut(); Send("DELETE", "quotes/" + q.Id); })) }, v,
                _f.J["canPreview"].Bool ? new[] { U.Foot("홈페이지 미리보기", () => U.Open(Site.Url("/medinity/site/" + q.Id).AbsoluteUri)) } : null);
        }
    }

    // ─────────── 자주쓰는말

    sealed class PhrasesPage : Page
    {
        readonly Feed _f = new Feed("phrases"); Table _t; readonly AskBar _ask; readonly ContentControl _list = new ContentControl { Focusable = false };
        string _label = "", _text = "";
        public PhrasesPage() : base("자주쓰는말")
        {
            Tab = "phrases";
            Seek = new Field("", "찾기", icon: "AdmSearch").On(q => Draw());
            _ask = new AskBar("카톡 대화를 붙여 넣거나 내보낸 파일을 넣으세요", Read);
            Buttons(U.Btn("새 문구", New));
            MainRaw(AskBar.Under(new VBox(4, U.Cols(8, _count, U.Space(), Seek.W(260)), _list), _ask, this));
        }
        readonly ContentControl _count = new ContentControl { Focusable = false, VerticalAlignment = VerticalAlignment.Center };
        protected override bool Railed => false;
        public override string[] Tables => new[] { "quick_phrases", "talk_notes" };
        protected override Feed[] Busy => new[] { _f };
        protected override Task<bool> Fetch() => _f.Load();
        public override void New() { if (Tab != "phrases") PickTab("phrases"); Open("new"); }
        protected override void Picked(string key) { _t?.Select(key); if (Tab == "talks") Draw(); }

        protected override void Draw()
        {
            Tabs(("phrases", "문구", 0), ("talks", "카톡", 0));
            var q = Seek.Value; _t = null;
            if (!_f.Ready) { _list.Content = U.Loading(160); return; }
            if (Tab == "talks")
            {
                var met = _f.J["talks"].Arr.Where(t => q.Length == 0 || new[] { "name", "who", "summary", "todo" }.Any(k => U.Has(t[k].Str, q))).ToList();
                _count.Content = Count(met.Count).Hi(44); var i = 0;
                _list.Content = met.Count == 0 ? U.Empty("정리한 대화가 없어요") : new Tiles(10, 320, 0, met.Select(t =>
                {
                    var key = "t" + t.Id;
                    return (UIElement)Cards.Face(new VBox(0, U.Cols(12, Cards.Mark(t["name"].Str), new VBox(3, U.Txt(t["name"].Str, 15, Look.W6), U.Txt(t["span"].Text ?? t["updated"].Str, 12.5, Look.W4, C.Muted)).Mid().Star()).At(0, 0, 0, 12),
                        t["who"].Text == null ? null : U.Txt(t["who"].Str, 13.5, Look.W5).Wrap(21, 3), t["summary"].Text == null ? null : U.Txt(t["summary"].Str, 13.5, Look.W4, C.Soft).Wrap(21, 4).At(0, 8)), OpenKey == key, () => Toggle(key)).Menu(() => new[] { new Item("복사", () => Shell.Now.Copy(Whole(t), "카드")), new Item("삭제", () => RemoveTalk(t), false, true) }).Rise(First ? i++ : 99);
                }));
                return;
            }
            var rows = _f.J["phrases"].Arr.Where(p => q.Length == 0 || U.Has(p["label"].Str + " " + p["body"].Str, q)).ToList();
            _count.Content = Count(rows.Count).Hi(44);
            if (rows.Count == 0) { _list.Content = U.Empty("문구가 없어요"); return; }
            _t = new Table(new Col("제목", 0, .24), new Col("내용"), new Col("", 84, 0, 1, true)) { Fresh = First };
            foreach (var p in rows)
            {
                var key = p.Id.ToString();
                _t.Add(key, () => Toggle(key), () => new[] { new Item("복사", () => Shell.Now.Copy(p["body"].Str, "문구")), new Item("삭제", () => Remove(p), false, true) },
                    U.Txt(p["label"].Text ?? "제목 없음", 14, Look.W6, p["label"].Text == null ? C.Muted : C.Ink), U.Txt(p["body"].Str.Trim(), 13.5, Look.W4, C.Soft).Wrap(20, 2),
                    U.RowBtn(U.Txt("복사", 13, Look.W6).Mid2(), () => Shell.Now.Copy(p["body"].Str, "문구"), false, 15, 30, new Thickness(12, 0, 12, 0)).Mid());
            }
            _t.Select(OpenKey); _list.Content = _t;
        }
        void Remove(J p) => Shell.Now.Delete("문구를 지울까요?", p["label"].Text, () => { if (OpenKey == p.Id.ToString()) Shut(); Send("DELETE", "phrases/" + p.Id); });
        void RemoveTalk(J t) => Shell.Now.Delete("카드를 지울까요?", t["name"].Str + " · 되돌릴 수 없어요.", () => { if (OpenKey == "t" + t.Id) Shut(); Send("DELETE", "talks/" + t.Id); });
        static string Whole(J t) => string.Join("\n\n", new[] { t["name"].Str, t["who"].Str, t["summary"].Str, t["todo"].Text == null ? "" : "남은 일\n" + t["todo"].Str }.Where(x => x.Length > 0));

        async Task Read(Dictionary<string, object> body)
        {
            var j = await Api.Call("POST", "talks", body, 90);
            await _f.Load(); Seek.Value = ""; Tab = "talks"; Draw(); Open("t" + j.Id);
            var b = j["before"];
            Shell.Now.Say(b.Has ? j["name"].Str + " 카드에 이어 썼어요" : j["name"].Str + " 대화를 정리했어요", false, () =>
            {
                if (b.Has) Send("PATCH", "talks/" + j.Id, Make.D("name", b["name"].Str, "who", b["who"].Str, "summary", b["summary"].Str, "todo", b["todo"].Str)); else { Shut(); Send("DELETE", "talks/" + j.Id); }
            });
        }

        protected override Pane Detail(string key)
        {
            if (key == "new")
            {
                Tap add = null; add = U.Foot("추가", () => { Send("POST", "phrases", Make.D("label", _label.Trim(), "body", _text)); _label = _text = ""; Shut(); }, _text.Trim().Length == 0);
                return new Pane("새 문구", null, null, new VBox(14, U.Labeled("제목", new Field(_label).On(x => _label = x)), U.Labeled("내용", new Field(_text, "", true, 320).On(x => { _text = x; add.Off(x.Trim().Length == 0); }))), new[] { add });
            }
            if (key[0] == 't')
            {
                var t = _f.J["talks"].Arr.FirstOrDefault(x => "t" + x.Id == key); if (t == null) return null;
                Action<string> S(string k) => x => Send("PATCH", "talks/" + t.Id, Make.D(k, x));
                return new Pane("카톡", null, new[] { U.Bin("카드 삭제", () => RemoveTalk(t)) }, new VBox(14, U.Labeled("이름", new Field(t["name"].Str).Auto(S("name"))), t["span"].Text == null ? null : U.Txt(t["span"].Str, 12.5, Look.W4, C.Muted).At(0, -6),
                    U.Labeled("어떤 사람", new Field(t["who"].Str, "", true, 104).Auto(S("who"))), U.Labeled("오간 이야기", new Field(t["summary"].Str, "", true, 148).Auto(S("summary"))), U.Labeled("남은 일", new Field(t["todo"].Str, "", true, 60).Auto(S("todo")))), new[] { U.Foot("복사", () => Shell.Now.Copy(Whole(t), "카드")) });
            }
            var p = _f.J["phrases"].Arr.FirstOrDefault(x => x.Id.ToString() == key); if (p == null) return null;
            void Save(string k, string x)
            {
                J made = null;
                _f.Put(_f.J.With("phrases", _f.J["phrases"].Arr.Select(y => y.Id == p.Id ? (made = y.With(k, x)).Raw : y.Raw).ToArray()));
                if (made != null) Send("PATCH", "phrases/" + p.Id, Make.D("label", made["label"].Str, "body", made["body"].Str)); Redraw();
            }
            return new Pane("문구", null, new[] { U.Bin("문구 삭제", () => Remove(p)) }, new VBox(14, U.Labeled("제목", new Field(p["label"].Str).Auto(x => Save("label", x))), U.Labeled("내용", new Field(p["body"].Str, "", true, 320).Auto(x => Save("body", x)))),
                new[] { U.Foot("복사", () => Shell.Now.Copy(_f.J["phrases"].Arr.FirstOrDefault(x => x.Id == p.Id)?["body"].Str, "문구")) });
        }
    }

    // ─────────── 설정

    sealed class SettingsPage : Page
    {
        readonly Feed _f = new Feed("settings"), _m = new Feed("/api/admin/members"), _a = new Feed("settings/access");
        public SettingsPage() : base("설정") { Tab = Prefs.Get("settings").Text ?? "profile"; }
        protected override bool Railed => false;
        public override string[] Tables => new[] { "event_categories", "timeline_statuses", "account_categories", "admin_profiles", "admin_members" };
        protected override Feed[] Busy => new[] { _f, _m };
        protected override async Task<bool> Fetch()
        {
            var a = await _f.Load(); bool b = false, c = false;
            try { b = await _m.Load(); } catch (ApiError e) when (e.Status == 403) { }
            if (_f.J["owner"].Bool) try { c = await _a.Load(); } catch (ApiError e) when (e.Status == 403) { }
            return a || b || c;
        }
        protected override void PickTab(string id) { Prefs.Set("settings", id); base.PickTab(id); }

        protected override void Draw()
        {
            var people = _m.J["members"].Arr;
            var tabs = new List<(string, string, int)> { ("profile", "프로필", 0) };
            if (_m.J["canApprove"].Bool && people.Count > 0) tabs.Add(("team", "팀원 승인", people.Count(x => x["status"].Str == "pending")));
            tabs.Add(("categories", "일정 카테고리", 0)); tabs.Add(("statuses", "타임라인 태그", 0)); tabs.Add(("kinds", "계정 종류", 0));
            if (_a.Ready) tabs.Add(("access", "접속 기록", 0));
            if (_f.Ready && tabs.All(t => t.Item1 != Tab)) Tab = "profile";
            Tabs(tabs.ToArray());
            FrameworkElement v = !_f.Ready ? U.Loading(160) : Tab == "team" ? Team(people) : Tab == "categories" ? Tags("settings/categories", "name", _f.J["categories"].Arr, true) : Tab == "statuses" ? Tags("settings/statuses", "label", _f.J["statuses"].Arr, true, true) : Tab == "kinds" ? Tags("settings/account-categories", "label", _f.J["accountCategories"].Arr, false) : Tab == "access" ? Log() : Profile();
            v.MaxWidth = 960; v.HorizontalAlignment = HorizontalAlignment.Stretch;
            Main(new Border { Child = v.Left().Do(x => x.Width = 960) });
            MainHost.SizeChanged -= Fit; MainHost.SizeChanged += Fit; _fit = v; Fit(null, null);
        }
        FrameworkElement _fit;
        void Fit(object s, SizeChangedEventArgs e) { if (_fit != null && MainHost.ActualWidth > 0) _fit.Width = Math.Max(300, Math.Min(960, MainHost.ActualWidth - 48)); }

        FrameworkElement Profile()
        {
            var p = _f.J["profile"];
            void Avatar(string url) => Send("PATCH", "settings/profile", Make.D("avatar_url", url ?? ""), j => { Shell.Now.Avatar = url; Shell.Now.Side(); });
            void Photo() { var i = Files.Picture(); if (i != null) Shell.Now.Run(async () => Avatar(await Api.Upload(i, "avatar"))); }
            var face = new Tap(new Border { Background = C.None, Child = U.Avatar(p["name"].Str, p["avatar_url"].Text, 76) }, Photo, C.None).Help("사진 바꾸기");
            return new VBox(22, U.Cols(18, face, new VBox(10, U.Txt(p["name"].Str, 19, Look.W7), U.Cols(8, U.Btn("사진 바꾸기", Photo), p["avatar_url"].Text == null ? null : U.Btn("사진 지우기", () => Avatar(null)), U.Space())).Mid().Star()),
                U.Labeled("직급", new Field(p["position"].Str).Auto(x => Send("PATCH", "settings/profile", Make.D("position", x), j => { Shell.Now.Position = x.Length == 0 ? null : x; Shell.Now.Side(); }))).W(320).Left(),
                U.Cols(12, U.Txt("제이씨랩 " + App.Version, 12.5, Look.W4, C.Muted), U.Btn("업데이트 확인", () => Updater.Check(false)), U.Space())).At(0, 6);
        }

        FrameworkElement Team(List<J> all)
        {
            var v = new VBox();
            foreach (var m in all)
            {
                var s = m["status"].Str;
                void Do(string a) => Send("POST", "/api/admin/members/" + m.Id, Make.D("action", a));
                v.Children.Add(U.Under(U.Cols(8, U.Avatar(m["name"].Str, null), U.Two(m["name"].Str, string.Join(" · ", new[] { m["provider"].Str == "password" ? "아이디" : m["provider"].Str == "kakao" ? "카카오" : m["provider"].Str == "apple" ? "Apple" : null, m["loginId"].Text, m["createdAt"].Text == null ? null : "신청 " + Clock.Full(m["createdAt"].Str) }.Where(x => x != null))),
                    U.Chip(s == "pending" ? "승인 대기" : s == "approved" ? "승인됨" : "거절됨", s == "pending" ? "amber" : s == "approved" ? "green" : "gray"), U.Space(),
                    s != "approved" ? U.Btn("승인", () => Do("approve")) : null, s == "pending" ? U.Btn("거절", () => Do("reject")) : null,
                    s == "approved" ? U.Btn("승인 취소", () => Shell.Now.Ask("승인을 취소할까요?", m["name"].Str + " · 바로 로그아웃돼요.", "승인 취소", true, () => Do("reject"))) : null,
                    U.IconBtn("AdmBin", "삭제", () => Shell.Now.Delete("팀원을 지울까요?", m["name"].Str + " · 바로 로그아웃돼요.", () => Do("remove")), 15, 32, null, C.Red)), 62));
            }
            return v;
        }

        FrameworkElement Tags(string path, string key, List<J> rows, bool colors, bool done = false)
        {
            Tap add = null; var name = new Field("", "이름").Quick();
            void Add() { var n = name.Value; if (n.Length == 0) return; name.Value = ""; Send("POST", path, Make.D(key, n, "color", Tone.Choices[rows.Count % Tone.Choices.Length].key)); }
            add = U.Btn("추가", Add, 44).Off(true); name.On(x => add.Off(x.Length == 0)).Enter(Add);
            var v = new VBox(0, U.Cols(8, name.W(280), add, U.Space()).At(0, 6, 0, 14));
            for (var i = 0; i < rows.Count; i++)
            {
                var r = rows[i]; bool a = i == 0, z = i == rows.Count - 1;
                void Save(string k, object x) { var b = Make.D(key, r[key].Str); if (colors) b["color"] = r["color"].Str; if (done) b["is_done"] = r["is_done"].Bool; b[k] = x; Send("PATCH", path + "/" + r.Id, b); }
                void Move(string d) => Send("POST", path + "/" + r.Id + "/move", Make.D("dir", d));
                Tap dot = null;
                if (colors) dot = new Tap(new Border { Width = 24, Height = 24, CornerRadius = new CornerRadius(8), Background = Tone.Of(r["color"].Str).Dot }, () => Menus.Pop(dot, Tone.Choices.Select(c => new Item(c.label, () => Save("color", c.key), r["color"].Str == c.key, false, Tone.Of(c.key).Dot))), Tone.Of(r["color"].Str).Dot) { VerticalAlignment = VerticalAlignment.Center }.Help("색");
                var side = U.Cols(2, U.IconBtn("AdmArrowUp", "위로", () => Move("up"), 18).Off(a), U.IconBtn("AdmArrowDown", "아래로", () => Move("down"), 18).Off(z), U.IconBtn("AdmBin", "삭제", () => Shell.Now.Delete($"‘{r[key].Str}’ 지울까요?", r["usage"].Int > 0 ? $"쓰고 있는 {r["usage"].Int}건은 남고 미지정이 돼요." : null, () => Send("DELETE", path + "/" + r.Id)), 14, 28, null, C.Red));
                side.Opacity = .45;
                var line = U.Under(U.Cols(10, dot, new Field(r[key].Str).Auto(x => { if (x.Length > 0) Save(key, x); }).W(260), done ? U.Cols(8, U.Switch(r["is_done"].Bool, x => Save("is_done", x)), U.Txt("완료", 13, Look.W5, C.Soft)) : null, U.Space(), U.Txt(r["usage"].Int + "건", 13, Look.W5, C.Muted).At(0, 0, 6), side), 58);
                line.Background = C.None; line.MouseEnter += (s, e) => side.Opacity = 1; line.MouseLeave += (s, e) => side.Opacity = .45;
                v.Children.Add(line);
            }
            return v;
        }

        FrameworkElement Log()
        {
            FrameworkElement Line(string[] v, bool head = false) => U.Under(U.Cols(8, v.Select((s, i) => (UIElement)U.Txt(s, head ? 12.5 : 14, head ? Look.W5 : i == 0 ? Look.W6 : Look.W5, head ? C.Muted : i == 0 ? C.Ink : C.Soft).Do(t => t.TextAlignment = i == 0 ? TextAlignment.Left : TextAlignment.Right).Star()).ToArray()), head ? 40 : 48);
            var a = new VBox(0, Line(new[] { "이름", "오늘", "7일", "30일", "마지막" }, true));
            foreach (var u in _a.J["summary"].Arr) a.Children.Add(Line(new[] { u["name"].Str, Clock.Span(u["today_sec"].Int), Clock.Span(u["week_sec"].Int), Clock.Span(u["month_sec"].Int), u["last_at"].Text == null ? "—" : Clock.Full(u["last_at"].Str) }));
            var b = new VBox(0, Line(new[] { "이름", "날짜", "접속 시간", "첫 접속", "마지막", "횟수" }, true));
            foreach (var d in _a.J["days"].Arr.Take(60)) b.Children.Add(Line(new[] { d["name"].Str, $"{Day.Short(d["day"].Str)} ({Day.Names[Day.Weekday(d["day"].Str)]})", Clock.Span(d["seconds"].Int), Clock.Time(d["first_at"].Str), Clock.Time(d["last_at"].Str), d["sessions"].Int + "번" }));
            return new VBox(34, a, _a.J["days"].Arr.Count > 0 ? b : null);
        }
    }
}
