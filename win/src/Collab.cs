using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;
using System.Windows.Threading;

namespace JaicyDesk
{
    /// <summary>협업 — 사내(전달한 계정 · 캘린더 · 진행 보고 · 인수인계)와 전달받은 사람(허락된 것만)이 같이 쓴다</summary>
    sealed class CollabPage : Page, IDays
    {
        static readonly (string key, string label)[] Can = { ("accounts", "계정 목록"), ("secrets", "비밀번호 · 메모"), ("calendar", "캘린더"), ("reports", "진행 보고"), ("handover", "인수인계") };
        static int _client; static string _ym;
        public static void Forget() { _client = 0; _ym = null; }
        readonly bool _staff; readonly Dictionary<string, Feed> _feeds = new Dictionary<string, Feed>(); readonly DispatcherTimer _tick = new DispatcherTimer { Interval = TimeSpan.FromSeconds(20) };
        J _home = J.None; Table _t; Month _month; DateTime _wheel; bool _edit; Field _body; string _loaded;
        // 쓰는 중인 양식 — 자료가 새로 와도 다시 그리지 않는다
        string _formKey; Pane _form; J _given = J.None;

        public CollabPage(string section) : base(section == null ? "협업" : Shell.Sections.FirstOrDefault(s => s.key == section).label ?? "협업")
        {
            _staff = section == null; Tab = section ?? "people"; if (_ym == null) _ym = Day.Ym(Day.Today);
            _tick.Tick += (s, e) => Reload(); if (_staff) { Loaded += (s, e) => _tick.Start(); Unloaded += (s, e) => _tick.Stop(); }
        }
        protected override bool Railed => true;
        static string P(string path) => Api.Collab + "/" + path;
        Feed Of(string path) => _feeds.TryGetValue(path, out var f) ? f : _feeds[path] = new Feed(path);
        string Path => Tab == "people" || Tab == "none" ? null : Tab == "calendar" ? P($"calendar?client={_client}&ym={_ym}") : P($"{Tab}?client={_client}");
        Feed Now => Of(Path);
        protected override Feed[] Busy => new[] { _staff ? Of(P("home")) : null, Path == null || _client == 0 ? null : Now }.Where(f => f != null).ToArray();
        List<J> Clients => _home["clients"].Arr; List<J> People => _home["partners"].Arr;
        J Client => Clients.FirstOrDefault(c => c.Id == _client) ?? J.None;
        bool Boss => _home["me"]["owner"].Bool;

        void Seat()
        {
            _home = _staff ? Of(P("home")).J : Shell.Now.Partner;
            if (_home.Has && !Client.Has) _client = People.FirstOrDefault(p => p["clientIds"].Arr.Count > 0)?["clientIds"][0].Int ?? 0;
            if (_home.Has && !Client.Has) _client = Clients.FirstOrDefault()?.Id ?? 0;
        }
        protected override async Task<bool> Fetch()
        {
            var a = _staff && await Of(P("home")).Load(); Seat(); if (Path == null || _client == 0) return a || !_staff;
            var path = Path; var b = await Now.Load(); if (path != Path) return false;
            var turned = _loaded != path; _loaded = path; return a || b || turned || !_staff;
        }
        protected override void PickTab(string id) { _edit = false; First = true; base.PickTab(id); Reload(); }
        void Choose(int id) { if (_client == id) return; _client = id; _edit = false; Shut(); First = true; Draw(); Reload(); }
        void Turn(string ym) { _ym = ym; Draw(); Reload(); }
        protected override void Picked(string key) { _t?.Select(key); _month?.Paint(key); if (key != _formKey) { _formKey = null; _form = null; if (key == null || key == "p:new") _given = J.None; } }

        public override void New()
        {
            if (Tab == "people" && Boss) Open("p:new"); else if (Tab == "calendar" && _client > 0) Create(_ym == Day.Ym(Day.Today) ? Day.Today : _ym + "-01", null); else if (Tab == "reports" && _client > 0) Ask();
        }
        void Ask() { if (_staff && Askable.Count == 0) Shell.Now.Say("이 폴더의 진행 보고를 볼 수 있는 계정이 없어요.", true); else Open("r:new"); }
        List<J> Askable => People.Where(p => p["active"].Bool && p["can"]["reports"].Bool && p["clientIds"].Arr.Any(x => x.Int == _client)).ToList();

        // ─────────── 그리기

        protected override void Draw()
        {
            Seat(); _t = null; _month = null;
            if (_staff) Tabs(new[] { ("people", "전달한 계정", 0) }.Concat(Shell.Sections.Where(s => s.key != "accounts").Select(s => (s.key, s.label, 0))).ToArray());
            // 폴더가 하나면 고를 것이 없다 — 머리에 이름만
            else Title.Content = U.Cols(10, U.Txt(Tab == "none" ? "협업" : Shell.Sections.First(s => s.key == Tab).label, 20, Look.W7), Clients.Count == 1 ? U.Avatar(Client["name"].Str, Client["icon"].Text, 26) : null, Clients.Count == 1 ? U.Txt(Client["name"].Str, 14, Look.W5, C.Soft) : null);
            Rail.Children.Clear();
            if (Clients.Count > 1 && Tab != "people") Rail.Children.Add(Group("폴더", Clients.Select(c => U.Pick(c["name"].Str, c.Id == _client, () => Choose(c.Id), null, c["icon"].Text, true))));
            ShowRail(Rail.Children.Count > 0);
            Tools.Children.Clear();
            if (Tab == "people") { DrawPeople(); return; }
            if (_home.Has && (_client == 0 || Tab == "none")) { Main(U.Empty("볼 수 있는 폴더가 없어요")); return; }
            if (!_home.Has || !Now.Ready && Tab != "calendar") { Main(U.Loading(160)); return; }
            if (Tab == "accounts") DrawAccounts(); else if (Tab == "calendar") DrawCalendar(); else if (Tab == "reports") DrawReports(); else DrawHandover();
        }

        void DrawPeople()
        {
            if (Boss) Buttons(U.Btn("계정 만들기", New));
            if (!_home.Has) { Main(U.Loading(160)); return; }
            var v = new VBox(0, Tally(People.Count, "명"));
            if (People.Count == 0) v.Children.Add(U.Empty("전달한 계정이 없어요"));
            else
            {
                v.Children.Add(_t = new Table(new Col("이름"), new Col("볼 수 있는 폴더"), new Col("화면", 0, 0, 3), new Col("마지막 접속", 130, 0, 2)) { Fresh = First });
                foreach (var p in People)
                {
                    var key = "p:" + p.Id; var ids = p["clientIds"].Arr.Select(x => x.Int).ToList(); var names = string.Join(" · ", Clients.Where(c => ids.Contains(c.Id)).Select(c => c["name"].Str));
                    _t.Add(key, Boss ? () => Toggle(key) : (Action)null, null, U.Two(p["name"].Str, p["loginId"].Str), U.Txt(names.Length == 0 ? "—" : names), U.Txt(string.Join(", ", Can.Where(c => p["can"][c.key].Bool).Select(c => c.label)), 12.5, Look.W4, C.Muted).Wrap(18, 2),
                        U.Txt(!p["active"].Bool ? "꺼 둠" : p["lastLoginAt"].Text == null ? "아직 없음" : When(p["lastLoginAt"].Str), 12.5, Look.W4, C.Muted));
                }
                _t.Select(OpenKey);
            }
            Main(v);
        }
        static string When(string s) => Day.Month(Clock.Date(s)) + " " + Clock.Time(s);
        static FrameworkElement Tally(int n, string unit) { var t = U.Txt("", 13, Look.W5, C.Muted); t.Inlines.Clear(); t.Inlines.Add(new Run(n.ToString()) { FontWeight = Look.W7, Foreground = C.Ink }); t.Inlines.Add(unit); return U.Cols(0, t, U.Space()).Hi(38); }

        void DrawAccounts()
        {
            var all = Now.J["accounts"].Arr; var secret = _home["me"]["can"]["secrets"].Bool; var v = new VBox(0, Tally(all.Count, "개"));
            if (all.Count == 0) v.Children.Add(U.Empty("계정이 없어요"));
            else
            {
                var t = secret ? new Table(new Col("계정"), new Col("아이디"), new Col("비밀번호"), new Col("메모", 0, .22, 3)) : new Table(new Col("계정"), new Col("아이디")); t.Fresh = First; v.Children.Add(t);
                foreach (var a in all)
                {
                    string kind = a["categoryLabel"].Str, label = a["label"].Text ?? kind, url = a["url"].Text; if (kind == label) kind = "";
                    var web = url != null && Regex.IsMatch(url, "^https?://"); var sub = U.Cols(0, kind.Length == 0 ? null : U.Txt(kind + (url != null ? " · " : ""), 12.5, Look.W4, C.Muted), url == null ? null : (web ? (UIElement)U.Link(Regex.Replace(url, "^https?://", ""), () => U.Open(url), 12.5) : U.Txt(url, 12.5, Look.W4, C.Muted)).Star(), url == null ? U.Space() : null);
                    var name = new VBox(2, U.Txt(label, 14, Look.W6), kind.Length == 0 && url == null ? null : sub).Mid();
                    if (secret) t.Add(null, null, null, name, U.CopyText(a["username"].Text, "아이디"), U.CopyText(a["password"].Text, "비밀번호", 13, null, null, true, true), U.Txt(a["memo"].Str, 12.5, Look.W4, C.Muted).Wrap(18, 2));
                    else t.Add(null, null, null, name, U.CopyText(a["username"].Text, "아이디"));
                }
            }
            Main(v);
        }

        // 달력 — 스케줄과 같은 한 달 화면
        public bool Food => false;
        public J On(string day, string ym)
        {
            var on = Now.J["events"].Arr.Where(e => !Day.Before(day, e["date"].Str) && !Day.Before(e["endDate"].Text ?? e["date"].Str, day));
            return new J(Make.D("events", on.Select(e => (object)Make.D("id", e.Id, "title", e["title"].Str, "event_date", e["date"].Str, "end_date", e["endDate"].Text, "event_time", e["time"].Text, "color", "blue", "category_id", 0)).ToArray()));
        }
        void DrawCalendar()
        {
            Buttons(U.Btn("오늘", () => Turn(Day.Ym(Day.Today))), U.Btn("일정 추가", New));
            var names = new System.Windows.Controls.Primitives.UniformGrid { Columns = 7, Height = 30 }; for (var i = 0; i < 7; i++) names.Children.Add(U.Txt(Day.Names[i], 12.5, Look.W5, i == 0 ? C.Red : i == 6 ? C.Sat : C.Muted).At(9));
            var bar = U.Cols(12, U.Txt(Day.YmTitle(_ym), 16, Look.W6).W(108), U.IconBtn("WebBack", "지난달", () => Turn(Day.Shift(_ym, -1)), 18, 32, C.Soft, null, true), U.IconBtn("AdmChevron", "다음 달", () => Turn(Day.Shift(_ym, 1)), 18, 32, C.Soft, null, true), U.Space()).At(22, 0, 14); bar.Height = 52;
            _month = new Month(this, _ym, new HashSet<int>()); _month.Paint(OpenKey); var cal = new Border { Child = _month, Background = C.None };
            cal.PreviewMouseWheel += (s, e) => { e.Handled = true; if (DateTime.Now - _wheel < TimeSpan.FromSeconds(.3)) return; _wheel = DateTime.Now; Turn(Day.Shift(_ym, e.Delta > 0 ? -1 : 1)); };
            MainRaw(U.TopFill(new VBox(0, bar, U.Under(names, 31)), cal));
        }
        public void Create(string from, string to) => Open("e:new:" + from + ":" + to);
        void IDays.Open(string key) { if (key.StartsWith("day:")) { var d = key.Substring(4); var any = On(d, null)["events"].Arr; if (any.Count == 0) Create(d, null); else base.Open(key); } else base.Open(key); }
        J Event(int id) => Now.J["events"].Arr.FirstOrDefault(e => e.Id == id) ?? J.None;
        public void MoveTo(string text, string day)
        {
            var p = text.Split(':'); if (p[0] != "event" || p[2] == day) return; var e = Event(int.Parse(p[1])); if (!e.Has) return; if (!e["editable"].Bool) { Shell.Now.Say("다른 사람이 올린 일정이에요.", true); return; }
            var by = Day.Diff(p[2], day); Send("PATCH", P("calendar/" + e.Id), Make.D("client", _client, "title", e["title"].Str, "date", Day.Add(e["date"].Str, by), "endDate", e["endDate"].Text == null ? "" : Day.Add(e["endDate"].Str, by), "time", e["time"].Str, "memo", e["memo"].Str));
        }
        public void DropEvent(int id, string title) { if (!Event(id)["editable"].Bool) { Shell.Now.Say("다른 사람이 올린 일정이에요.", true); return; } Shell.Now.Delete("이 일정을 지울까요?", title, () => { Shut(); Send("DELETE", P("calendar/" + id)); }); }
        public void DropMeal(J m) { }
        public void Project(int id) { }

        void DrawReports()
        {
            Buttons(U.Btn(_staff ? "보고 요청" : "보고 쓰기", Ask));
            var all = Now.J["reports"].Arr; var v = new VBox(0, Tally(all.Count, "건"));
            if (all.Count == 0) v.Children.Add(U.Empty("진행 보고가 없어요"));
            else
            {
                v.Children.Add(_t = new Table(new Col("보고"), new Col("진행", 170), new Col("한 일", 0, 0, 2)) { Fresh = First });
                foreach (var r in all)
                {
                    var key = "r:" + r.Id; var asked = r["status"].Str == "requested";
                    var sub = r["partnerName"].Str + " · " + (asked ? (r["dueDate"].Text != null ? Day.Month(r["dueDate"].Str) + "까지" : When(r["requestedAt"].Str) + " 요청") : When(r["submittedAt"].Str));
                    _t.Add(key, () => Toggle(key), _staff ? () => new[] { new Item("삭제", () => DropReport(r), false, true) } : (Func<IEnumerable<Item>>)null, asked && !_staff, 62, U.Two(r["title"].Str, sub), asked ? U.Chip("기다리는 중", "amber") : r["progress"].Raw == null ? U.Chip("답 옴", "blue") : (UIElement)Bits.Progress(r["progress"].Int), U.Txt(r["done"].Text ?? r["message"].Str, 12.5, Look.W4, C.Muted).Wrap(18, 2));
                }
                _t.Select(OpenKey);
            }
            Main(v);
        }
        void DropReport(J r) => Shell.Now.Delete("이 보고를 지울까요?", r["title"].Str, () => { Shut(); Send("DELETE", P("reports/" + r.Id)); });

        void DrawHandover()
        {
            var j = Now.J; var text = j["body"].Str; var name = Client["name"].Str;
            var when = U.Cols(0, U.Txt(j["updatedAt"].Text == null ? "" : When(j["updatedAt"].Str) + " 고침", 13, Look.W5, C.Muted), U.Space()).Hi(38);
            if (_edit)
            {
                Tap save = null; Buttons(U.Btn("취소", () => { _edit = false; _body = null; U.Blur(); Draw(); }), save = U.Btn("저장", () => { save.Off(true); Send("PUT", P("handover"), Make.D("client", _client, "body", _body.Value), x => { _edit = false; _body = null; First = true; }, () => save.Off(false)); }));
                if (_body == null) { _body = new Field(text, "", true, 520); Main(new VBox(0, when, _body)); } // 쓰는 중에는 갈아 끼우지 않는다
                return;
            }
            Buttons(text.Length == 0 ? null : U.Btn("파일 받기", () =>
            {
                var to = Files.SaveAs(name + " 인수인계.md", "마크다운|*.md"); if (to == null) return;
                try { File.WriteAllText(to, text, new UTF8Encoding(false)); Shell.Now.Say("저장했어요"); } catch (Exception) { Shell.Now.Say("저장하지 못했어요.", true); }
            }), _staff ? U.Btn("고치기", () => { _edit = true; _body = null; Draw(); U.Later(.05, () => _body?.Box.Focus()); }) : null);
            Main(new VBox(10, when, text.Length == 0 ? U.Empty("인수인계 글이 없어요") : Markdown.View(text)));
        }

        // ─────────── 상세

        protected override Pane Detail(string key)
        {
            if (key.StartsWith("day:"))
            {
                var d = key.Substring(4); var v = new VBox();
                foreach (var e in On(d, null)["events"].Arr) v.Children.Add(U.RowBtn(U.Cols(12, new Border { Width = 4, Height = 32, CornerRadius = new CornerRadius(2), Background = Tone.Of("blue").Dot }, U.Two(e["title"].Str, string.Join(" · ", new[] { e["end_date"].Text == null ? null : Day.Short(e["event_date"].Str) + " – " + Day.Short(e["end_date"].Str), e["event_time"].Text }.Where(x => x != null))).Star()), () => base.Open("event:" + e.Id), false, 12, 62, new Thickness(8, 0, 8, 0)).At(-8, 0, -8));
                if (v.Children.Count == 0) v.Children.Add(U.Empty("일정이 없어요"));
                return new Pane(Day.Long(d), null, null, v, new[] { U.Foot("일정 추가", () => Create(d, null)) });
            }
            if (_formKey == key && _form != null) return _form;
            var p = key.Split(':'); var made = p[0] == "p" ? PersonForm(p[1]) : p[0] == "e" || p[0] == "event" ? EventPane(p) : ReportPane(p[1]);
            _formKey = key; return _form = made;
        }
        void Again(string key) { _form = null; _formKey = null; if (key == null) Shut(); else Open(key); }

        Pane PersonForm(string which)
        {
            var it = which == "new" ? J.None : People.FirstOrDefault(x => x.Id.ToString() == which); if (it == null || !Boss) return null;
            var name = new Field(it["name"].Str); var login = new Field(it["loginId"].Str); name.Box.MaxLength = login.Box.MaxLength = 20; login.Off(it.Has);
            var ids = new HashSet<int>(it["clientIds"].Arr.Select(x => x.Int)); var can = Can.ToDictionary(c => c.key, c => it.Has ? it["can"][c.key].Bool : c.key != "secrets"); var active = !it.Has || it["active"].Bool; var busy = false;
            Tap save = null; var folders = new VBox(6); var screens = new VBox(6); var line = new ContentControl { Focusable = false };
            void Ready() => save?.Off(busy || name.Value.Length == 0 || login.Value.Length < 4 || ids.Count == 0);
            void Rows()
            {
                folders.Children.Clear(); foreach (var c in Clients) folders.Children.Add(U.Pick(c["name"].Str, ids.Contains(c.Id), () => { if (!ids.Remove(c.Id)) ids.Add(c.Id); Rows(); Ready(); }, null, c["icon"].Text, true));
                screens.Children.Clear(); foreach (var c in Can.Where(c => c.key != "secrets" || can["accounts"])) screens.Children.Add(U.Pick(c.label, can[c.key], () => { can[c.key] = !can[c.key]; if (c.key == "accounts") can["secrets"] = false; Rows(); }));
                if (it.Has) line.Content = U.Cols(8, U.Btn("새 비밀번호", () => Shell.Now.Ask("새 비밀번호를 만들까요?", "지금 비밀번호와 로그인은 바로 끊겨요.", "만들기", false, () => Shell.Now.Run(async () => { var j = await Api.Call("POST", P($"partners/{it.Id}/password"), Make.D()); _given = new J(Make.D("id", it.Id, "loginId", it["loginId"].Str, "password", j["password"].Str)); Again("p:" + it.Id); }))), U.Btn(active ? "계정 끄기" : "계정 켜기", () => { active = !active; Rows(); }), active ? null : U.Txt("꺼 둠", 13, Look.W5, C.Muted), U.Space());
            }
            void Save()
            {
                if (busy) return; busy = true; Ready(); var body = Make.D("loginId", login.Value, "name", name.Value, "clientIds", ids.ToArray(), "can", can.ToDictionary(x => x.Key, x => (object)x.Value), "active", active);
                Send(it.Has ? "PATCH" : "POST", P(it.Has ? "partners/" + it.Id : "partners"), body, async j =>
                {
                    var id = j["partner"].Id; var home = Of(P("home"));
                    home.Put(home.J.With("partners", (it.Has ? People.Select(x => x.Id == id ? j["partner"].Raw : x.Raw) : People.Select(x => x.Raw).Concat(new[] { j["partner"].Raw })).ToArray())); Draw();
                    if (it.Has) { Shell.Now.Say("저장했어요"); Again(null); } else { _given = new J(Make.D("id", id, "loginId", j["partner"]["loginId"].Str, "password", j["password"].Str)); await Task.Yield(); Again("p:" + id); }
                }, () => { busy = false; Ready(); });
            }
            save = U.Foot(it.Has ? "저장" : "만들기", Save); Ready(); Rows(); name.On(x => Ready()); login.On(x => Ready());
            UIElement once = null;
            if (_given.Has && _given.Id == it.Id && it.Has)
            {
                var say = Site.Url("/partner").AbsoluteUri + "\n아이디: " + _given["loginId"].Str + "\n비밀번호: " + _given["password"].Str;
                once = new VBox(8, new Border { CornerRadius = new CornerRadius(12), Background = C.Fill, Padding = new Thickness(14), Child = U.Long(say, 14) }, U.Btn("아이디·비밀번호 복사", () => Shell.Now.Copy(say, "아이디·비밀번호", true)).Left());
            }
            return new Pane(it.Has ? it["name"].Str : "계정 만들기", null, !it.Has ? null : new[] { U.Bin("계정 삭제", () => Shell.Now.Delete(it["name"].Str + " 계정을 지울까요?", null, () => { Shut(); Send("DELETE", P("partners/" + it.Id)); })) },
                new VBox(14, once, U.Labeled("이름", name), U.Labeled("아이디", login), U.Section("볼 수 있는 폴더", null, folders), U.Section("볼 수 있는 화면", null, screens), it.Has ? U.Section("로그인", null, line) : null), new[] { save });
        }

        Pane EventPane(string[] p)
        {
            var it = p[0] == "event" ? Event(int.Parse(p[1])) : J.None; if (p[0] == "event" && !it.Has) return null;
            string date = it["date"].Text ?? p[2], end = it["endDate"].Text ?? (p.Length > 3 && p[3].Length > 0 ? string.Join(":", p.Skip(3)) : null), time = it["time"].Text; var can = !it.Has || it["editable"].Bool; Tap save = null; var busy = false;
            var title = new Field(it["title"].Str); var memo = new Field(it["memo"].Str, "", true, 130); void Ready() => save.Off(busy || title.Value.Length == 0);
            void Save() { if (busy || title.Value.Length == 0) return; busy = true; Ready(); Send(it.Has ? "PATCH" : "POST", P(it.Has ? "calendar/" + it.Id : "calendar"), Make.D("client", _client, "title", title.Value, "date", date, "endDate", end ?? "", "time", time ?? "", "memo", memo.Value), j => Shut(), () => { busy = false; Ready(); }); }
            save = U.Foot("저장", Save); Ready(); title.On(x => Ready()).Enter(Save); if (!it.Has) U.Later(.5, () => title.Box.Focus());
            var v = new VBox(14, U.Labeled("제목", title), U.Pair(U.Labeled("시작", Boxes.Date(date, d => { if (end != null) end = Day.Add(d, Day.Diff(date, end)); date = d; }, clear: false, brief: true)), U.Labeled("끝", Boxes.Date(end, d => end = d == date ? null : d, "없음", true, () => date, true))), U.Labeled("시간", Boxes.Time(time, t => time = t)), U.Labeled("메모", memo)); v.IsEnabled = can;
            return new Pane(it.Has ? "일정" : "새 일정", it["by"].Str, it.Has && can ? new[] { U.Bin("일정 삭제", () => DropEvent(it.Id, it["title"].Str)) } : null, v, can ? new[] { save } : null);
        }

        Pane ReportPane(string which)
        {
            Tap go = null; var busy = false;
            void Post(string path, object body, string said) { if (busy) return; busy = true; go.Off(true); Send("POST", P(path), body, j => { Shell.Now.Say(said); Shut(); }, () => { busy = false; go.Off(false); }); }
            if (which == "new" && _staff)
            {
                var people = Askable; if (people.Count == 0) return null; string to = people[0].Id.ToString(), kind = "weekly", week = Day.Today, due = null; var title = new Field(""); var say = new Field("", "", true, 110); var slot = new ContentControl { Focusable = false };
                UIElement a = U.Labeled("보고할 주", Boxes.Date(week, d => week = d, clear: false)), b = U.Labeled("제목", title); void Show() { slot.Content = kind == "weekly" ? a : b; go.Off(kind == "etc" && title.Value.Length == 0); }
                go = U.Foot("요청하기", () => Post("reports", Make.D("client", _client, "partnerId", int.Parse(to), "kind", kind, "title", title.Value, "message", say.Value, "weekStart", week, "dueDate", due ?? ""), "요청했어요")); Show(); title.On(x => Show());
                return new Pane("보고 요청", null, null, new VBox(14, U.Labeled("받는 사람", Boxes.Select(people.Select(x => (x.Id.ToString(), x["name"].Str)), to, x => to = x)), U.Labeled("종류", Boxes.Select(new[] { ("weekly", "주간 진행 보고"), ("etc", "다른 요청") }, kind, x => { kind = x; Show(); })), slot, U.Labeled("언제까지", Boxes.Date(null, d => due = d, "없음")), U.Labeled("전할 말", say)), new[] { go });
            }
            var all = Now.J["reports"].Arr; var it = which == "new" ? J.None : all.FirstOrDefault(r => r.Id.ToString() == which); if (it == null) return null; var etc = it["kind"].Str == "etc"; var none = it["progress"].Raw == null;
            if (_staff)
            {
                var v = new VBox(18, new VBox(10, U.Txt(it["title"].Str, 19, Look.W7).Wrap(), none ? null : Bits.Progress(it["progress"].Int)));
                foreach (var x in new[] { ("요청", "message"), (etc ? "답" : "한 일", "done"), ("다음 할 일", "next"), ("막힌 점", "issue") }) if (it[x.Item2].Text != null) v.Children.Add(U.Section(x.Item1, null, U.Long(it[x.Item2].Str, 14)));
                return new Pane(it["partnerName"].Str, it["submittedAt"].Text != null ? When(it["submittedAt"].Str) : it["dueDate"].Text != null ? Day.Month(it["dueDate"].Str) + "까지" : null, new[] { U.Bin("보고 삭제", () => DropReport(it)) }, v, null);
            }
            var last = all.FirstOrDefault(r => r["status"].Str == "submitted" && r["progress"].Raw != null); var pct = none ? last?["progress"].Int ?? 0 : it["progress"].Int; var start = it["weekStart"].Text ?? Day.Today; var can = !it.Has || it["editable"].Bool;
            Field done = new Field(it["done"].Str, "", true, 170), next = new Field(it["next"].Str, "", true, 120), issue = new Field(it["issue"].Str, "", true, 80); void Ready() => go.Off(busy || done.Value.Trim().Length == 0);
            go = U.Foot(it["status"].Str == "submitted" ? "고쳐서 보내기" : "보내기", () => Post(it.Has ? "reports/" + it.Id : "reports", Make.D("client", _client, "weekStart", start, "progress", etc ? null : (object)pct, "done", done.Value, "next", etc ? "" : next.Value, "issue", etc ? "" : issue.Value), "보냈어요")); Ready(); done.On(x => Ready());
            var form = new VBox(14, it["message"].Text == null ? null : new Border { CornerRadius = new CornerRadius(12), Background = C.Fill, Padding = new Thickness(14), Child = U.Long(it["message"].Str, 14) }, it.Has ? null : U.Labeled("보고할 주", Boxes.Date(start, d => start = d, clear: false)), etc ? null : U.Labeled("전체 진행도", Boxes.Slide(pct, x => pct = x)), U.Labeled(etc ? "답" : "이번 주에 한 일", done), etc ? null : U.Labeled("다음 주에 할 일", next), etc ? null : U.Labeled("막힌 점 · 필요한 것", issue)); form.IsEnabled = can;
            return new Pane(it["title"].Text ?? "진행 보고", it["dueDate"].Text == null ? null : Day.Month(it["dueDate"].Str) + "까지", null, form, can ? new[] { go } : null);
        }
    }

    /// <summary>마크다운 보기: # ## ### - 1. **굵게** `코드` 표 --- (골라서 복사할 수 있다)</summary>
    static class Markdown
    {
        static void Inline(InlineCollection to, string s)
        {
            foreach (Match m in Regex.Matches(s, @"\*\*(.+?)\*\*|`([^`]+)`|(\*(?!\*)|`|[^*`]+|\*\*)"))
                to.Add(m.Groups[1].Success ? new Run(m.Groups[1].Value) { FontWeight = Look.W6, Foreground = C.Ink } : m.Groups[2].Success ? new Run(m.Groups[2].Value) { FontFamily = Look.Mono, FontSize = 13, Background = C.Fill, Foreground = C.Ink } : new Run(m.Value));
        }
        static Paragraph P(string s, double size, FontWeight w, Brush c, Thickness m) { var p = new Paragraph { FontSize = size, FontWeight = w, Foreground = c, Margin = m, LineHeight = size * 1.65 }; Inline(p.Inlines, s); return p; }
        static string[] Cells(string s) => s.Trim().Trim('|').Split('|').Select(x => x.Trim()).ToArray();

        public static FrameworkElement View(string text)
        {
            var doc = new FlowDocument { FontFamily = Look.Font, PagePadding = new Thickness(0), Foreground = C.Soft, TextAlignment = TextAlignment.Left }; var lines = text.Replace("\r", "").Split('\n'); var para = new List<string>();
            void Flush() { if (para.Count > 0) doc.Blocks.Add(P(string.Join(" ", para), 14, Look.W4, C.Soft, new Thickness(0, 0, 0, 12))); para.Clear(); }
            for (var i = 0; i < lines.Length; i++)
            {
                var s = lines[i].TrimEnd(); var t = s.TrimStart(); Match m;
                if (t.Length == 0) { Flush(); continue; }
                if ((m = Regex.Match(t, "^(#{1,6})\\s+(.*)$")).Success) { Flush(); var n = m.Groups[1].Length; doc.Blocks.Add(P(m.Groups[2].Value, n == 1 ? 22 : n == 2 ? 17 : 14.5, n == 1 ? Look.W7 : Look.W6, C.Ink, new Thickness(0, doc.Blocks.Count == 0 ? 0 : n == 1 ? 26 : n == 2 ? 24 : 14, 0, n < 3 ? 10 : 6))); continue; }
                if (Regex.IsMatch(t, "^(-{3,}|\\*{3,})$")) { Flush(); doc.Blocks.Add(new BlockUIContainer(U.Rule(8, 18))); continue; }
                if (t.StartsWith("|") && i + 1 < lines.Length && Regex.IsMatch(lines[i + 1].Trim(), "^\\|?[\\s:|-]+$") && lines[i + 1].Contains("-"))
                {
                    Flush(); var rows = new List<string[]> { Cells(t) }; for (i += 2; i < lines.Length && lines[i].Trim().StartsWith("|"); i++) rows.Add(Cells(lines[i])); i--;
                    var table = new System.Windows.Documents.Table { CellSpacing = 0, Margin = new Thickness(0, 2, 0, 16) }; var g = new TableRowGroup(); table.RowGroups.Add(g); var n = rows.Max(r => r.Length); for (var k = 0; k < n; k++) table.Columns.Add(new TableColumn { Width = new GridLength(k == 0 && n == 2 ? .4 : 1, GridUnitType.Star) });
                    for (var r = 0; r < rows.Count; r++) { var row = new TableRow(); for (var k = 0; k < n; k++) row.Cells.Add(new TableCell(P(k < rows[r].Length ? rows[r][k] : "", 13.5, r == 0 ? Look.W5 : Look.W4, r == 0 ? C.Muted : C.Soft, new Thickness(0))) { BorderBrush = C.Line, BorderThickness = new Thickness(0, 0, 0, 1), Padding = new Thickness(k == 0 ? 0 : 10, 9, 10, 9) }); g.Rows.Add(row); }
                    doc.Blocks.Add(table); continue;
                }
                if ((m = Regex.Match(s, @"^(\s*)([-*]|\d+\.)\s+(.*)$")).Success)
                {
                    Flush(); var num = char.IsDigit(m.Groups[2].Value[0]); var style = num ? TextMarkerStyle.Decimal : TextMarkerStyle.Disc; var deep = m.Groups[1].Length >= 2; var item = new ListItem(P(m.Groups[3].Value, 14, Look.W4, C.Soft, new Thickness(0, 0, 0, 4)));
                    List New(double bottom) => new List { MarkerStyle = style, Margin = new Thickness(0, 0, 0, bottom), Padding = new Thickness(22, 0, 0, 0), StartIndex = num && int.TryParse(m.Groups[2].Value.TrimEnd('.'), out var k) && k > 0 ? k : 1 };
                    if (deep && doc.Blocks.LastBlock is List outer && outer.ListItems.LastListItem is ListItem last) { if (!(last.Blocks.LastBlock is List inner) || inner.MarkerStyle != style) last.Blocks.Add(inner = New(2)); inner.ListItems.Add(item); }
                    else { if (!(doc.Blocks.LastBlock is List l) || l.MarkerStyle != style || i > 0 && lines[i - 1].Trim().Length == 0 && num && m.Groups[2].Value == "1.") doc.Blocks.Add(l = New(12)); l.ListItems.Add(item); }
                    continue;
                }
                para.Add(t);
            }
            Flush();
            var box = new RichTextBox(doc) { IsReadOnly = true, IsTabStop = false, BorderThickness = new Thickness(0), Background = C.None, FontFamily = Look.Font, Padding = new Thickness(0), MaxWidth = 860, HorizontalAlignment = HorizontalAlignment.Left, VerticalScrollBarVisibility = ScrollBarVisibility.Disabled, FocusVisualStyle = null, SelectionBrush = C.Brand, SelectionOpacity = .25 };
            U.PassWheel(box); return box;
        }
    }
}
