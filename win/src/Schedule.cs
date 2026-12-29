using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Threading;

namespace JaicyDesk
{
    /// <summary>달마다 받아 둔 일정 · 식단 · 할 일 · 휴가</summary>
    static class Months
    {
        public static readonly string[] Tables = { "schedule_events", "meal_entries", "event_categories", "project_tasks" };
        static Dictionary<string, Dictionary<string, J>> _data = new Dictionary<string, Dictionary<string, J>>();
        static readonly Dictionary<string, string> _same = new Dictionary<string, string>();
        static readonly HashSet<string> _stale = new HashSet<string>();
        static readonly Dictionary<int, J> _leave = new Dictionary<int, J>();
        static int _turn;
        public static bool Has(string ym) => _data.ContainsKey(ym);
        public static async Task<bool> Need(string ym)
        {
            if (_data.ContainsKey(ym) && !_stale.Contains(ym)) return false;
            _stale.Remove(ym); var turn = _turn;
            try
            {
                var m = (await Api.Call("GET", "schedule/month?ym=" + ym))["month"];
                if (turn != _turn) return false;
                var same = m.Same; if (_same.TryGetValue(ym, out var old) && old == same) return false;
                _same[ym] = same;
                var d = new Dictionary<string, J>(); foreach (var c in m["cells"].Arr) d[c["date"].Str] = c;
                _data[ym] = d; if (m["leave"]["year"].Int > 0) _leave[m["leave"]["year"].Int] = m["leave"];
                return true;
            }
            catch (Exception) { _stale.Add(ym); throw; }
        }
        public static void Stale() { foreach (var k in _data.Keys) _stale.Add(k); }
        public static void Forget() { _turn++; _data = new Dictionary<string, Dictionary<string, J>>(); _same.Clear(); _stale.Clear(); _leave.Clear(); }
        public static J On(string day, string ym = null) => _data.TryGetValue(ym ?? Day.Ym(day), out var d) && d.TryGetValue(day, out var c) ? c : J.None;
        public static J Leave(int year) => _leave.TryGetValue(year, out var l) ? l : J.None;
    }

    static class Meals
    {
        public static readonly (string key, string label, string tone)[] Slots = { ("breakfast", "아침", "amber"), ("lunch", "점심", "green"), ("dinner", "저녁", "indigo"), ("snack", "간식", "pink") };
        public static (string key, string label, string tone) Of(J m) => Slots.FirstOrDefault(s => s.key == m["slot"].Str);
    }

    /// <summary>달력이 기대는 화면(스케줄 · 협업 캘린더)</summary>
    interface IDays { J On(string day, string ym); bool Food { get; } void Create(string from, string to); void Open(string key); void MoveTo(string text, string day); void DropEvent(int id, string title); void DropMeal(J m); void Project(int id); }

    sealed class SchedulePage : Page, IDays
    {
        static string _ym;
        readonly HashSet<int> _off = new HashSet<int>();
        readonly Feed _meta = new Feed("schedule/meta");
        readonly TextBlock _title = U.Txt("", 20, Look.W7);
        readonly ContentControl _chips = new ContentControl { Focusable = false }; readonly Border _cal = new Border { ClipToBounds = true, Background = C.None };
        readonly Timeline _line; readonly ColumnDefinition _lineCol; readonly Grid _lineHost = new Grid { ClipToBounds = true };
        DateTime _wheel; EventForm _event; LeaveView _leaveView; Month _month;

        public SchedulePage() : base("")
        {
            if (_ym == null) _ym = Day.Ym(Day.Today);
            Title.Content = U.Cols(12, _title.W(136), U.Cols(6, U.IconBtn("WebBack", "지난달", () => Step(-1), 18, 32, C.Soft, null, true), U.IconBtn("AdmChevron", "다음 달", () => Step(1), 18, 32, C.Soft, null, true)));
            Buttons(U.Btn("오늘", () => { var to = Day.Ym(Day.Today); Turn(to, string.CompareOrdinal(to, _ym)); }), U.Btn("식단", () => Open("meal:0:" + Day.Today)), U.Btn("새 일정", New));
            var names = new System.Windows.Controls.Primitives.UniformGrid { Columns = 7, Height = 30 };
            for (var i = 0; i < 7; i++) names.Children.Add(U.Txt(Day.Names[i], 12.5, Look.W5, i == 0 ? C.Red : i == 6 ? C.Sat : C.Muted).At(9));
            var left = U.TopFill(new VBox(0, _chips, U.Under(names, 31)), _cal);
            _line = new Timeline(this);
            var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition()); g.ColumnDefinitions.Add(_lineCol = new ColumnDefinition { Width = GridLength.Auto });
            g.Children.Add(left);
            var w = Prefs.Get("timeline").Num; _lineHost.Width = w >= 200 && w <= 560 ? w : 248;
            var grip = new Border { Width = 6, Background = C.None, Cursor = Cursors.SizeWE, HorizontalAlignment = HorizontalAlignment.Left }; double? from = null, was = null;
            grip.MouseLeftButtonDown += (s, e) => { from = e.GetPosition(this).X; was = _lineHost.Width; grip.CaptureMouse(); e.Handled = true; };
            grip.MouseMove += (s, e) => { if (from != null) _lineHost.Width = Math.Max(200, Math.Min(Math.Min(560, ActualWidth * .4), was.Value - (e.GetPosition(this).X - from.Value))); };
            grip.MouseLeftButtonUp += (s, e) => { if (from == null) return; from = null; grip.ReleaseMouseCapture(); Prefs.Set("timeline", _lineHost.Width); };
            _lineHost.Children.Add(new Border { BorderBrush = C.Line, BorderThickness = new Thickness(1, 0, 0, 0), Child = _line }); _lineHost.Children.Add(grip);
            Grid.SetColumn(_lineHost, 1); g.Children.Add(_lineHost);
            MainRaw(g);
            _cal.PreviewMouseWheel += (s, e) => { e.Handled = true; if (DateTime.Now - _wheel < TimeSpan.FromSeconds(.3)) return; _wheel = DateTime.Now; Step(e.Delta > 0 ? -1 : 1); };
        }
        protected override bool Railed => false;
        protected override double PaneWidth(string key) => key == "leave" ? 720 : key.StartsWith("event") ? 520 : 440;
        public override string[] Tables => Months.Tables.Concat(new[] { "timeline_statuses", "schedule_timelines" }).ToArray();
        int Year => int.Parse(_ym.Substring(0, 4));
        public List<J> Categories => _meta.J["categories"].Arr;
        public J On(string day, string ym) => Months.On(day, ym);
        public bool Food => true;

        protected override async Task<bool> Fetch()
        {
            var a = _meta.Load(); var b = Months.Need(_ym);
            var news = await b | await a;
            foreach (var n in new[] { -1, 1 }) await Months.Need(Day.Shift(_ym, n));
            var y = Day.Ym(Day.Today); if (y != _ym) await Months.Need(y);
            if (_event != null) await _event.Load(); if (_leaveView != null) await _leaveView.Load();
            return news || First;
        }
        public override void Arrive()
        {
            if (Shell.Now.OpenDay is string d) { Shell.Now.OpenDay = null; Turn(Day.Ym(d), 0); Open("day:" + d); }
            if (Shell.Now.OpenLeave) { Shell.Now.OpenLeave = false; Open("leave"); }
        }
        public override void New() => Create(Day.Today, null);
        public void Create(string from, string to) => Shell.Now.Run(async () => { var j = await Api.Call("POST", "events", Make.D("event_date", from, "end_date", to ?? "")); _fresh = j["event"].Id; Open("event:" + _fresh); Months.Stale(); Reload(); });
        int _fresh; string _mealKey; Pane _mealPane;
        void Step(int n) => Turn(Day.Shift(_ym, n), n);
        async void Turn(string ym, int way)
        {
            var moved = ym != _ym; _ym = ym;
            DrawAll();
            if (moved && way != 0 && _month != null) { var m = new TranslateTransform(); _month.RenderTransform = m; m.BeginAnimation(TranslateTransform.YProperty, U.To(0, .4, way > 0 ? 60 : -60)); _month.BeginAnimation(OpacityProperty, U.To(1, .25, .2)); }
            try { if (await Months.Need(ym) && _ym == ym) DrawAll(); foreach (var n in new[] { -1, 1 }) await Months.Need(Day.Shift(ym, n)); } catch (Exception e) { Shell.Now.Fail(e); }
        }
        protected override void Picked(string key)
        {
            var on = key != null; if (!on || !key.StartsWith("event:")) _event = null; if (key != "leave") _leaveView = null; if (key != _mealKey) _mealKey = null;
            var w = Prefs.Get("timeline").Num; w = w >= 200 && w <= 560 ? w : 248;
            _lineHost.BeginAnimation(WidthProperty, null); if (on) _lineHost.Width = 0; else { var a = U.To(w, .34, 0); a.Completed += (s, e) => { if (OpenKey == null) { _lineHost.BeginAnimation(WidthProperty, null); _lineHost.Width = w; } }; _lineHost.BeginAnimation(WidthProperty, a); }
            _month?.Paint(key);
        }
        void DrawAll() { Head2(); _cal.Child = _month = new Month(this, _ym, _off); _month.Paint(OpenKey); }
        protected override void Draw() { DrawAll(); _line.Show(_meta.J); }

        void Head2()
        {
            _title.Text = Day.YmTitle(_ym);
            Tap One(int id, string name, string tone) => new Tap(new Border { Height = 28, CornerRadius = new CornerRadius(14), Background = Tone.Of(tone).Fill, Padding = new Thickness(11, 0, 11, 0), Child = U.Txt(name, 12.5, Look.W6, Tone.Of(tone).Text) }, () => { if (!_off.Remove(id)) _off.Add(id); DrawAll(); }, Tone.Of(tone).Fill) { Opacity = _off.Contains(id) ? .32 : 1 }.Do(t => System.Windows.Automation.AutomationProperties.SetName(t, name + (_off.Contains(id) ? " 보이기" : " 가리기")));
            var pills = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
            foreach (var p in Categories.Select(c => One(c.Id, c["name"].Str, c["color"].Str)).Concat(new[] { One(0, "식단", "green") })) pills.Children.Add(p.At(0, 0, 6));
            Tap off = null; var l = Months.Leave(Year)["people"].Arr;
            if (l.Count > 0)
            {
                off = U.Btn("휴가", () => Toggle("leave"));
                var row = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center }; row.Children.Add(U.Txt("휴가", 13, Look.W5, C.Muted));
                foreach (var p in l) { row.Children.Add(U.Txt(p["name"].Str, 13).At(8)); row.Children.Add(U.Txt(p["left"].Int.ToString(), 13, Look.W7, p["left"].Int < 0 ? C.Danger : C.BrandInk).At(4)); }
                off.Face.Child = row; System.Windows.Automation.AutomationProperties.SetName(off, "휴가");
            }
            var s = new ScrollViewer { Content = pills, HorizontalScrollBarVisibility = ScrollBarVisibility.Hidden, VerticalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false };
            _chips.Content = new Border { Height = 52, Padding = new Thickness(22, 0, 14, 0), Child = U.Cols(10, s.Star(), off) };
        }

        // ─────────── 일

        public void MoveTo(string text, string day)
        {
            var p = text.Split(':'); if (p.Length < 3 || p[2] == day || p[0] != "event" && p[0] != "meal") return;
            Shell.Now.Run(async () => { await Api.Call("POST", p[0] + "s/" + p[1] + "/move", Make.D("date", p[0] == "event" ? Day.Add(p[3], Day.Diff(p[2], day)) : day)); Again(); });
        }
        public void Again() { Months.Stale(); Reload(); }
        public void DropEvent(int id, string title) => Shell.Now.Delete("일정을 지울까요?", title, () => Shell.Now.Run(async () => { _event?.Kill(id); await Api.Call("DELETE", "events/" + id); if (OpenKey == "event:" + id) Shut(); Again(); }));
        public void DropMeal(J m) => Shell.Now.Delete("식단을 지울까요?", m["title"].Str, () => Shell.Now.Run(async () => { await Api.Call("DELETE", "meals/" + m.Id); if (OpenKey != null && OpenKey.StartsWith("meal:" + m.Id)) Shut(); Again(); }));
        public void Project(int id) { Shell.Now.OpenProject = id; Shell.Now.Go("projects"); }
        public void TakeLeave(string name, int year) => Shell.Now.Run(async () =>
        {
            var day = Day.Today.StartsWith(year.ToString()) ? Day.Today : Day.FirstWorkday(year);
            var j = await Api.Call("POST", "events", Make.D("event_date", day, "title", name + " 휴가", "leave_of", name)); Open("event:" + j["event"].Id); Again();
        });

        protected override Pane Detail(string key)
        {
            var p = key.Split(':');
            if (p[0] == "event") { var id = int.Parse(p[1]); if (_event == null || _event.Id != id) { _event = new EventForm(this, id, _fresh == id); _fresh = 0; } return _event.Pane; }
            if (p[0] == "leave") return (_leaveView ?? (_leaveView = new LeaveView(this, Year))).Pane;
            if (p[0] == "meal") { if (_mealKey != key) { _mealPane = Meal(int.Parse(p[1]), p[2]); _mealKey = key; } return _mealPane; }
            var d = Months.On(p[1]); var v = new VBox();
            FrameworkElement Row(string title, string tone, string sub, string image, Action tap) => U.RowBtn(U.Cols(12, new Border { Width = 4, Height = 32, CornerRadius = new CornerRadius(2), Background = Tone.Of(tone).Dot, VerticalAlignment = VerticalAlignment.Center }, U.Two(title, sub).Star(), image == null ? null : U.Photo(image, 10).W(40).Hi(40)), tap, false, 12, 62, new Thickness(8, 0, 8, 0)).At(-8, 0, -8);
            foreach (var e in d["events"].Arr) v.Children.Add(Row(e["title"].Str, e["color"].Str, string.Join(" · ", new[] { e["end_date"].Text == null ? null : Day.Short(e["event_date"].Str) + " – " + Day.Short(e["end_date"].Str), e["event_time"].Text }.Where(x => x != null)), null, () => Open("event:" + e.Id)));
            foreach (var m in d["meals"].Arr) v.Children.Add(Row(m["title"].Str, Meals.Of(m).tone, Meals.Of(m).label + (m["kcal"].Int > 0 ? $" · {m["kcal"].Int}kcal" : ""), m["image_url"].Text, () => Open("meal:" + m.Id + ":" + p[1])));
            foreach (var t in d["tasks"].Arr) v.Children.Add(Row(t["title"].Str, "gray", "할 일", null, () => Project(t["project_id"].Int)));
            if (v.Children.Count == 0) v.Children.Add(U.Empty("일정이 없어요"));
            return new Pane(Day.Long(p[1]), d["holiday"].Text, null, v, new[] { U.Foot("식단", () => Open("meal:0:" + p[1])), U.Foot("일정 추가", () => Create(p[1], null)) });
        }

        Pane Meal(int id, string day)
        {
            var m = id == 0 ? J.None : Months.On(day)["meals"].Arr.FirstOrDefault(x => x.Id == id); if (m == null) return null;
            var h = DateTime.UtcNow.AddHours(9).Hour;
            string date = m["meal_date"].Text ?? day, slot = m["slot"].Text ?? (h < 10 ? "breakfast" : h < 15 ? "lunch" : h < 21 ? "dinner" : "snack"), image = m["image_url"].Text; var busy = false;
            Tap save = null; var title = new Field(m["title"].Str); var kcal = new Field(m["kcal"].Int > 0 ? m["kcal"].Str : "", number: true); var memo = new Field(m["memo"].Str, "", true, 104);
            var photo = new ContentControl { Focusable = false }; var slots = new ContentControl { Focusable = false };
            void Ready() => save.Off(busy || title.Value.Length == 0);
            void Upload(System.Windows.Media.Imaging.BitmapSource i) { if (i == null) return; busy = true; Ready(); Photo(); Shell.Now.Run(async () => { image = await Api.Upload(i, "meal"); busy = false; Ready(); Photo(); }, () => { busy = false; Ready(); Photo(); }); }
            void Photo()
            {
                var b = image != null ? U.Photo(image, 12) : new Border { CornerRadius = new CornerRadius(12), Background = C.Fill }; b.Height = image == null ? 120 : 240;
                b.Child = busy ? U.Loading() : image == null ? new VBox(8, U.Icon("AdmCamera", 22, C.Muted), U.Txt("사진", 13, Look.W5, C.Muted).Mid2()).Mid() : null;
                var tap = new Tap(new Border { Background = C.None, Child = b }, () => Upload(Files.Picture()), C.None).Help("사진"); tap.AllowDrop = true;
                tap.Drop += (s, e) => { if (e.Data.GetData(DataFormats.FileDrop) is string[] f && f.Length > 0) Upload(Pic.File(f[0])); };
                photo.Content = U.Layers(tap, image == null ? null : U.IconBtn("AdmX", "사진 빼기", () => { image = null; Photo(); }, 12, 30, C.Ink, null, true).Right().Top().At(0, 10, 10));
            }
            void Slot() => slots.Content = new Tiles(6, 0, 4, Meals.Slots.Select(s => U.Pick(s.label, slot == s.key, () => { slot = s.key; Slot(); })));
            void Save()
            {
                if (busy || title.Value.Length == 0) return; busy = true; Ready();
                Shell.Now.Run(async () =>
                {
                    await Api.Call(id == 0 ? "POST" : "PATCH", id == 0 ? "meals" : "meals/" + id, Make.D("meal_date", date, "slot", slot, "title", title.Value, "memo", memo.Value, "image_url", image ?? "", "kcal", int.TryParse(kcal.Value, out var k) ? k : 0));
                    Shut(); Again();
                }, () => { busy = false; Ready(); });
            }
            save = U.Foot(id == 0 ? "추가" : "저장", Save); Ready(); Photo(); Slot(); title.On(x => Ready()).Enter(Save); kcal.Enter(Save);
            return new Pane(id == 0 ? "새 식단" : "식단", null, id == 0 ? null : new[] { U.Bin("식단 삭제", () => DropMeal(m)) }, new VBox(14, photo, slots, U.Labeled("메뉴", title), U.Cols(8, U.Labeled("날짜", Boxes.Date(date, x => date = x, clear: false)).Star(), U.Labeled("kcal", kcal).W(120)), U.Labeled("메모", memo)), new[] { save });
        }
    }

    // ─────────── 한 달 = 한 화면

    sealed class Month : Canvas
    {
        sealed class Seat { public J E; public int Lane, From, To; public bool Head, Tail; public string Kind; }
        readonly IDays _page; readonly string _ym; readonly HashSet<int> _off;
        readonly Dictionary<string, Border> _cells = new Dictionary<string, Border>(); readonly List<(string key, Border face, Tone tone)> _chips = new List<(string, Border, Tone)>();
        string _open, _from, _to; Point _at; bool _down; DateTime _tapped; string _tappedDay;
        double _cell, _row; int _weeks; string _start;

        public Month(IDays page, string ym, HashSet<int> off)
        {
            _page = page; _ym = ym; _off = off; Background = C.None; ClipToBounds = true; AllowDrop = true;
            (_start, _weeks) = Day.Grid(ym);
            SizeChanged += (s, e) => { if (e.NewSize.Width > 10 && e.NewSize.Height > 10) Build(e.NewSize); };
            MouseLeftButtonDown += (s, e) => { if (Cell(e.OriginalSource) == null) return; _at = e.GetPosition(this); _down = true; _from = _to = null; CaptureMouse(); };
            MouseMove += (s, e) =>
            {
                if (!_down) return; var p = e.GetPosition(this);
                if (_from == null && Math.Abs(p.X - _at.X) + Math.Abs(p.Y - _at.Y) < 9) return;
                string a = DayAt(_at), b = DayAt(p); if (Day.Before(b, a)) { var t = a; a = b; b = t; }
                if (a == _from && b == _to) return; _from = a; _to = b; Paint(_open);
            };
            MouseLeftButtonUp += (s, e) =>
            {
                if (!_down) return; _down = false; ReleaseMouseCapture();
                if (_from != null) { string a = _from, b = _to; _from = _to = null; Paint(_open); _page.Create(a, a == b ? null : b); return; }
                var d = DayAt(_at);
                if (_tappedDay == d && DateTime.Now - _tapped < TimeSpan.FromMilliseconds(System.Windows.Forms.SystemInformation.DoubleClickTime)) { _tappedDay = null; _page.Create(d, null); return; }
                _tappedDay = d; _tapped = DateTime.Now; _page.Open("day:" + d);
            };
            void Over(object s, DragEventArgs e) { var t = Drag.Text(e); var ok = t != null && (t.StartsWith("event:") || t.StartsWith("meal:")); e.Effects = ok ? DragDropEffects.Move : DragDropEffects.None; e.Handled = true; var d = ok ? DayAt(e.GetPosition(this)) : null; if (d != _from) { _from = _to = d; Paint(_open); } }
            DragOver += Over; DragLeave += (s, e) => { _from = _to = null; Paint(_open); };
            Drop += (s, e) => { _from = _to = null; Paint(_open); e.Handled = true; var t = Drag.Text(e); if (t != null) _page.MoveTo(t, DayAt(e.GetPosition(this))); };
        }
        string Cell(object o) { for (var d = o as DependencyObject; d != null && d != this; d = VisualTreeHelper.GetParent(d)) if (d is Tap) return null; else if (d is Border b && b.Tag is string s) return s; return null; }
        string DayAt(Point p) => Day.Add(_start, Math.Max(0, Math.Min(_weeks - 1, (int)(p.Y / _row))) * 7 + Math.Max(0, Math.Min(6, (int)(p.X / _cell))));

        void Build(Size z)
        {
            Children.Clear(); _cells.Clear(); _chips.Clear();
            _cell = z.Width / 7; _row = z.Height / _weeks;
            for (var w = 0; w < _weeks; w++) Week(w);
            Paint(_open);
        }
        void Put(FrameworkElement e, double x, double y, double w, double h) { SetLeft(e, x); SetTop(e, y); e.Width = Math.Max(1, w); e.Height = Math.Max(1, h); Children.Add(e); }

        void Week(int w)
        {
            var dates = Enumerable.Range(0, 7).Select(i => Day.Add(_start, w * 7 + i)).ToArray(); var days = dates.Select(d => _page.On(d, _ym)).ToArray(); var y0 = w * _row;
            for (var i = 0; i < 7; i++)
            {
                var date = dates[i]; bool today = date == Day.Today, dim = !date.StartsWith(_ym); var holiday = dim ? null : days[i]["holiday"].Text;
                var num = new Border { MinWidth = 22, Height = 22, CornerRadius = new CornerRadius(11), Background = today ? C.Brand : C.None, Child = U.Txt(Day.Num(date).ToString(), 12.5, today ? Look.W7 : Look.W5, today ? Brushes.White : i == 0 || holiday != null ? C.Red : i == 6 ? C.Sat : C.Ink).Mid2() };
                var add = U.IconBtn("AdmPlus", "일정 추가", () => _page.Create(date, null), 12, 22); add.Visibility = Visibility.Collapsed;
                var head = U.Cols(5, num, U.Txt(holiday ?? "", 11, Look.W5, C.Red).Star(), add).At(5, 5, 5); head.Height = 22; head.VerticalAlignment = VerticalAlignment.Top; if (dim) head.Opacity = .4;
                var cell = new Border { Tag = date, Background = C.None, BorderBrush = C.Line, BorderThickness = new Thickness(0, 0, i < 6 ? 1 : 0, 1), Child = head };
                cell.MouseEnter += (s, e) => { add.Visibility = Visibility.Visible; if (cell.Background == C.None) cell.Background = C.Hover; };
                cell.MouseLeave += (s, e) => { add.Visibility = Visibility.Collapsed; if (cell.Background == C.Hover) cell.Background = C.None; };
                cell.Menu(() => new[] { new Item("일정 추가", () => _page.Create(date, null)), _page.Food ? new Item("식단 추가", () => _page.Open("meal:0:" + date)) : null });
                System.Windows.Automation.AutomationProperties.SetName(cell, Day.Long(date));
                _cells[date] = cell; Put(cell, i * _cell, y0, _cell, _row);
            }

            // 띠 먼저, 그다음 하루짜리 — 빈 줄에 앉힌다
            var taken = new List<bool[]>();
            int Sit(int a, int b) { var l = 0; while (l < taken.Count && Enumerable.Range(a, b - a + 1).Any(i => taken[l][i])) l++; if (l == taken.Count) taken.Add(new bool[7]); for (var i = a; i <= b; i++) taken[l][i] = true; return l; }
            var all = new List<Seat>();
            bool Shown(J e) => !_off.Contains(e["category_id"].Int == 0 ? -1 : e["category_id"].Int);
            foreach (var e in days.SelectMany(d => d["events"].Arr).Where(e => e["end_date"].Text != null && Shown(e)).GroupBy(e => e.Id).Select(g => g.First()).OrderBy(e => e["event_date"].Str, StringComparer.Ordinal).ThenByDescending(e => e["end_date"].Str, StringComparer.Ordinal).ThenBy(e => e.Id))
            {
                var a = Math.Max(0, Day.Diff(dates[0], e["event_date"].Str)); var b = Math.Max(a, Math.Min(6, Day.Diff(dates[0], e["end_date"].Str)));
                all.Add(new Seat { E = e, From = a, To = b, Lane = Sit(a, b), Kind = "band", Head = !Day.Before(e["event_date"].Str, dates[0]), Tail = !Day.Before(dates[6], e["end_date"].Str) });
            }
            for (var i = 0; i < 7; i++)
            {
                foreach (var e in days[i]["events"].Arr.Where(e => e["end_date"].Text == null && Shown(e))) all.Add(new Seat { E = e, From = i, To = i, Lane = Sit(i, i), Kind = "event", Head = true, Tail = true });
                if (!_off.Contains(0)) foreach (var m in days[i]["meals"].Arr) all.Add(new Seat { E = m, From = i, To = i, Lane = Sit(i, i), Kind = "meal", Head = true, Tail = true });
                foreach (var t in days[i]["tasks"].Arr) all.Add(new Seat { E = t, From = i, To = i, Lane = Sit(i, i), Kind = "task", Head = true, Tail = true });
            }
            var room = Math.Max(1, (int)((_row - 31) / 24));
            var cut = Enumerable.Range(0, 7).Select(i => all.Where(s => s.From <= i && i <= s.To).Select(s => s.Lane).DefaultIfEmpty(-1).Max() >= room ? room - 1 : room).ToArray();
            bool Fits(Seat s) => s.Lane < Enumerable.Range(s.From, s.To - s.From + 1).Min(i => cut[i]);
            foreach (var s in all.Where(Fits))
            {
                double l = s.Head ? 4 : 1, r = s.Tail ? 5 : 0;
                Put(Chip(s, dates, l), s.From * _cell + l, y0 + 30 + s.Lane * 24, (s.To - s.From + 1) * _cell - l - r, 22);
            }
            for (var i = 0; i < 7; i++)
            {
                var n = all.Count(s => s.From <= i && i <= s.To && !Fits(s)); if (n == 0) continue; var date = dates[i];
                Put(U.RowBtn(U.Txt(n + "개 더", 11.5, Look.W5, C.Muted), () => _page.Open("day:" + date), false, 6, 20, new Thickness(6, 0, 6, 0)), i * _cell + 4, y0 + 30 + (room - 1) * 24, _cell - 9, 20);
            }
        }

        FrameworkElement Chip(Seat s, string[] dates, double left)
        {
            var e = s.E; var id = e.Id; var date = dates[s.From];
            var radius = new CornerRadius(s.Head ? 7 : 0, s.Tail ? 7 : 0, s.Tail ? 7 : 0, s.Head ? 7 : 0);
            if (s.Kind == "task")
            {
                var done = e["done"].Bool; var t = U.Txt(e["title"].Str, 12, Look.W5, C.Soft); if (done) { t.TextDecorations = TextDecorations.Strikethrough; t.Opacity = .6; }
                return new Tap(new Border { CornerRadius = radius, Background = C.Sheet, BorderBrush = C.Box, BorderThickness = new Thickness(1), Padding = new Thickness(5, 0, 5, 0), Child = U.Cols(5, U.Icon(done ? "AdmCheckCircle" : "AdmCircle", 11, done ? C.Brand : C.Muted), t.Star()) }, () => _page.Project(e["project_id"].Int), C.Soft1);
            }
            var meal = s.Kind == "meal"; var tone = Tone.Of(meal ? Meals.Of(e).tone : e["color"].Text); var key = (meal ? "meal:" + id + ":" + e["meal_date"].Str : "event:" + id);
            var side = meal ? Meals.Of(e).label : s.Head ? e["event_time"].Text : null; var wide = (s.To - s.From + 1) * _cell;
            var row = U.Cols(5, meal && e["image_url"].Text != null ? U.Photo(e["image_url"].Str, 3).W(14).Hi(14) : null, U.Txt(e["title"].Str, 12, Look.W5, tone.Text).Do(t => { if (!meal && s.Kind == "band") t.MaxWidth = Math.Max(20, wide - 60); else t.Star(); }), side == null || !meal && wide < 118 ? null : U.Txt(side, 12, Look.W5, tone.Text).Do(t => t.Opacity = .7));
            if (s.Kind == "band") row.HorizontalAlignment = HorizontalAlignment.Left;
            var face = new Border { CornerRadius = radius, Background = tone.Fill, Child = new Border { CornerRadius = radius, Background = C.H(tone.Rgb, .04), Padding = new Thickness(7, 0, 7, 0), Child = row } };
            var wash = (Border)face.Child;
            var tap = new Tap(face, () => _page.Open(key), tone.Fill) { ToolTip = s.Kind == "band" ? $"{e["title"].Str} · {Day.Short(e["event_date"].Str)} – {Day.Short(e["end_date"].Str)}" : e["title"].Str };
            System.Windows.Automation.AutomationProperties.SetName(tap, e["title"].Str);
            tap.MouseEnter += (x, a) => { if (_open != key) wash.Background = C.H(tone.Rgb, .14); }; tap.MouseLeave += (x, a) => { if (_open != key) wash.Background = C.H(tone.Rgb, .04); };
            _chips.Add((key, wash, tone));
            tap.From(a => meal ? "meal:" + id + ":" + e["meal_date"].Str : "event:" + id + ":" + dates[Math.Min(s.To, s.From + (int)((a.GetPosition(tap).X + left) / _cell))] + ":" + e["event_date"].Str);
            return tap.Menu(() => new[] { new Item("열기", () => _page.Open(key)), Item.Bar, new Item("삭제", () => { if (meal) _page.DropMeal(e); else _page.DropEvent(id, e["title"].Str); }, false, true) });
        }

        /// <summary>고른 날 · 끌고 있는 날 · 열린 일정 표시</summary>
        public void Paint(string open)
        {
            _open = open;
            foreach (var c in _cells)
            {
                var aimed = _from != null && !Day.Before(c.Key, _from) && !Day.Before(_to, c.Key);
                c.Value.Background = aimed || open == "day:" + c.Key ? C.On : c.Value.IsMouseOver ? C.Hover : C.None;
            }
            foreach (var c in _chips) c.face.Background = C.H(c.tone.Rgb, c.key == open ? .3 : .04);
        }
    }

    // ─────────── 일정 한 건(치면 저장)

    sealed class EventForm
    {
        public readonly int Id; readonly SchedulePage _page; J _e = J.None; readonly bool _fresh; bool _gone;
        readonly HashSet<string> _dirty = new HashSet<string>(); string _html; bool _sending; int _tries;
        readonly DispatcherTimer _wait = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(600) };
        Pane _pane; Field _title; Editor _body; readonly ContentControl _props = new ContentControl { Focusable = false };
        public EventForm(SchedulePage page, int id, bool fresh) { _page = page; Id = id; _fresh = fresh; _wait.Tick += (s, e) => Flush(); var _ = Load(); }
        public void Kill(int id) { if (id == Id) { _gone = true; _wait.Stop(); } }
        public Pane Pane => _pane ?? (_pane = Build());

        Pane Build()
        {
            _title = new Field(_e["title"].Str, "제목", true, 34, true, size: 24, weight: Look.W7).On(x =>
            {
                if (x.Contains("\n")) { x = x.Replace("\n", ""); _title.Box.Text = x; _title.Box.CaretIndex = x.Length; }
                Set("title", x);
            });
            _title.Box.SetValue(TextBlock.LineHeightProperty, 32.0); _title.Box.Margin = new Thickness(-2, 0, 0, 0); _title.Children.OfType<Border>().Last().Visibility = Visibility.Collapsed; _title.Children.OfType<TextBlock>().First().Margin = new Thickness(0);
            var v = new VBox(0, _title.At(0, 0, 0, 14), _props, U.Rule(14, 14));
            var host = new ContentControl { Focusable = false, Content = U.Loading(120) }; v.Children.Add(host); _host = host;
            var p = new Pane("일정", _e["updated_by"].Text, new[] { U.Bin("일정 삭제", () => _page.DropEvent(Id, _e["title"].Str)) }, v, null);
            p.Unloaded += (s, e) => Flush();
            if (_e.Has) Fill(p, true);
            return p;
        }
        ContentControl _host;
        void Fill(Pane p, bool body)
        {
            _title.Follow(_e["title"].Str); Props();
            if (!_dirty.Any() && p.State.Text != "저장됨") p.State.Text = _e["updated_by"].Str;
            p.State.Tag = p.State.Text;
            if (_body == null) { _body = new Editor(_e["body_html"].Str, h => { _html = h; Later(); }); _host.Content = _body; if (_fresh) U.Later(.5, () => { _title.Box.Focus(); _title.Box.SelectAll(); }); }
            else if (body && !_body.Typing) _body.Load(_e["body_html"].Str);
        }

        /// <summary>다른 사람이 고친 것은 내가 고치는 중이 아닐 때만 받아들인다</summary>
        public async Task Load()
        {
            try
            {
                var now = (await Api.Call("GET", "events/" + Id))["event"];
                if (_gone || _dirty.Count > 0 || _html != null || _sending || now.Same == _e.Same) return;
                var body = _e["body_html"].Str != now["body_html"].Str; _e = now;
                if (_pane != null) Fill(_pane, body);
            }
            catch (ApiError x) when (x.Status == 404) { _gone = true; if (_page.OpenKey == "event:" + Id) _page.Shut(); }
            catch (Exception x) { Shell.Now.Fail(x, _e.Has); }
        }
        void Later() { _wait.Stop(); _wait.Interval = TimeSpan.FromMilliseconds(600); _wait.Start(); }
        void Set(params object[] kv)
        {
            _e = _e.With(kv);
            if (_e["end_date"].Text is string end && !Day.Before(_e["event_date"].Str, end)) _e = _e.With("end_date", null);
            for (var i = 0; i < kv.Length; i += 2) _dirty.Add((string)kv[i]);
            Later();
        }

        async void Flush()
        {
            _wait.Stop();
            if (_gone || _sending || _dirty.Count == 0 && _html == null) return;
            _sending = true; var meta = _dirty.Count > 0; var html = _html; var kept = _dirty.ToArray(); _dirty.Clear(); _html = null;
            try
            {
                // 서버는 모든 칸을 한꺼번에 받는다
                if (meta) await Api.Call("PATCH", "events/" + Id, Make.D("title", _e["title"].Str, "event_date", _e["event_date"].Str, "end_date", _e["end_date"].Str, "event_time", _e["event_time"].Str, "category_id", _e["category_id"].Int, "leave_of", _e["leave_of"].Str));
                if (html != null) { await Api.Call("PUT", "events/" + Id + "/body", Make.D("html", html)); _e = _e.With("body_html", html); }
                _tries = 0; State("저장됨");
                if (meta) _page.Again();
            }
            catch (ApiError x) when (x.Status >= 400 && x.Status < 500) { _sending = false; if (!_gone) { Shell.Now.Fail(x); await Load(); } }
            catch (Exception x)
            {
                // 못 닿았다 — 고친 것을 쥐고 있다가 3초 뒤 다시
                foreach (var k in kept) _dirty.Add(k); if (_html == null) _html = html;
                if (_tries++ == 0) Shell.Now.Fail(x); State("저장 안 됨");
                if (_tries < 40) { _wait.Interval = TimeSpan.FromSeconds(3); _wait.Start(); }
                _sending = false; return;
            }
            _sending = false;
            if (_dirty.Count > 0 || _html != null) Later();
        }
        void State(string s) { if (_pane != null) { _pane.State.Text = s; _pane.State.Tag = s; } }

        void Props()
        {
            if (Menus.Up > 0) return;
            FrameworkElement One(string icon, string label, UIElement v) => U.Cols(8, U.Cols(8, U.Icon(icon, 15, C.Muted), U.Txt(label, 13.5, Look.W4, C.Muted).Star()).W(96), v.Star()).At(0, 4, 0, 4);
            var cats = new[] { ("0", "없음") }.Concat(_page.Categories.Select(c => (c.Id.ToString(), c["name"].Str)));
            var people = (Months.Leave(int.Parse((_e["event_date"].Text ?? Day.Today).Substring(0, 4))).Has ? Months.Leave(int.Parse((_e["event_date"].Text ?? Day.Today).Substring(0, 4))) : Months.Leave(int.Parse(Day.Today.Substring(0, 4))))["people"].Arr;
            var who = _e["leave_who"].Arr.Select(x => x.Str).ToList();
            _props.Content = new VBox(0,
                One("AdmCalendarCheck", "시작일", Boxes.Date(_e["event_date"].Text, d => { var end = _e["end_date"].Text; if (end != null) end = Day.Add(d, Day.Diff(_e["event_date"].Str, end)); Set("event_date", d, "end_date", end); Props(); }, clear: false)),
                One("AdmFlag", "종료일", Boxes.Date(_e["end_date"].Text, d => { Set("end_date", d); Props(); }, "없음", true, () => _e["event_date"].Str)),
                One("AdmClock", "시간", Boxes.Time(_e["event_time"].Text, t => Set("event_time", t))),
                One("AdmTag", "카테고리", Boxes.Select(cats, _e["category_id"].Int.ToString(), k => Set("category_id", int.Parse(k)))),
                people.Count == 0 ? null : One("AdmUserCheck", "휴가", new Tiles(6, 0, Math.Max(2, people.Count), people.Select(p => U.Pick(p["name"].Str, who.Contains(p["name"].Str), () =>
                {
                    // 휴가로 쓰기 · 다시 누르면 해제(여러 명 됨). 제목을 아직 안 고쳤으면 '이름 휴가'로 맞춘다
                    string Name(IEnumerable<string> w) => string.Join(" · ", w) + " 휴가";
                    var next = people.Select(x => x["name"].Str).Where(x => (x == p["name"].Str) != who.Contains(x)).ToList(); var t = _e["title"].Str;
                    var mine = next.Count > 0 && (t.Length == 0 || t == "새 일정" || t == Name(who));
                    Set("leave_who", next.ToArray(), "leave_of", next.Count == 0 ? "none" : string.Join(",", next)); if (mine) { Set("title", Name(next)); _title.Value = Name(next); }
                    Props();
                })))));
        }
    }

    // ─────────── 오른쪽 타임라인

    sealed class Timeline : Grid
    {
        readonly SchedulePage _page; J _meta = J.None; List<J> _list = new List<J>(); List<J> _past; bool _adding; string _who, _state; Field _new; readonly VBox _rows = new VBox(); readonly ContentControl _top = new ContentControl { Focusable = false };
        public Timeline(SchedulePage page)
        {
            _page = page; var g = U.TopFill(_top, U.Scroll(_rows, false)); g.Margin = new Thickness(14, 14, 18, 0); Children.Add(g);
            LostKeyboardFocus += (s, e) => Dispatcher.BeginInvoke(new Action(() => { if (_late && !Typing) Draw(); }), DispatcherPriority.Background);
            Top();
        }
        bool _late; bool Typing => IsKeyboardFocusWithin && Keyboard.FocusedElement is TextBox || Menus.Up > 0;
        public void Show(J meta) { _meta = meta; _list = meta["timelines"].Arr; if (Typing) _late = true; else Draw(); if (_past != null) Past(); }
        List<string> Admins => _meta["admins"].Arr.Select(x => x.Str).ToList();
        void Send(string method, string path, object body = null, Action then = null) => Shell.Now.Run(async () => { _list = (await Api.Call(method, path, body))["timelines"].Arr; then?.Invoke(); if (Typing) _late = true; else Draw(); });
        void Past() => Shell.Now.Run(async () => { _past = (await Api.Call("GET", "timelines?archived=1"))["timelines"].Arr; if (!Typing) Draw(); });

        void Top()
        {
            var v = new VBox(8, U.Cols(6, U.Txt("타임라인", 14, Look.W6), U.Space(), U.IconBtn(_adding ? "AdmX" : "AdmPlus", _adding ? "닫기" : "할 일 추가", () => { _adding = !_adding; Top(); if (_adding) U.Later(.05, () => _new.Box.Focus()); }, 14, 30, C.Soft, null, true)));
            if (_adding)
            {
                var old = _new?.Value ?? ""; Tap add = null;
                void Add() { var t = _new.Value; if (t.Length == 0) return; add.Off(true); Shell.Now.Run(async () => { _list = (await Api.Call("POST", "timelines", Make.D("title", t, "assignee", _who ?? "", "status", _state ?? "")))["timelines"].Arr; _new = null; _state = null; _adding = false; Top(); Draw(); }, () => add.Off(false)); }
                add = U.Btn("추가", Add, 44).Off(old.Length == 0); add.HorizontalAlignment = HorizontalAlignment.Stretch;
                _new = new Field(old, "할 일").On(x => add.Off(x.Length == 0)).Enter(Add);
                var tones = new[] { "purple", "blue", "green", "amber", "red" };
                v.Children.Add(U.Under(new VBox(10, _new, new Flow(5, Admins.Select((n, i) => U.Pill(n, _who == n, () => { _who = _who == n ? null : n; Top(); }, tones[i % 5]))), new Flow(5, _meta["statuses"].Arr.Select(s => U.Pill(s["label"].Str, _state == s["key"].Str, () => { _state = _state == s["key"].Str ? null : s["key"].Str; Top(); }, s["color"].Str))), add).At(0, 0, 0, 14)));
            }
            _top.Content = v;
        }

        List<Item> Tags(J t)
        {
            var p = "timelines/" + t.Id;
            var who = Admins.Select(n => new Item(n, () => Send("PATCH", p, Make.D("assignee", n)), t["assignee"].Str == n)).ToList(); who.Add(Item.Bar); who.Add(new Item("없음", () => Send("PATCH", p, Make.D("assignee", "")), t["assignee"].Text == null));
            var l = new List<Item> { new Item("담당자", null, false, false, null, who), Item.Bar };
            l.AddRange(_meta["statuses"].Arr.Select(s => new Item(s["label"].Str, () => Send("PATCH", p, Make.D("status", s["key"].Str)), t["status"].Str == s["key"].Str))); l.Add(new Item("상태 없음", () => Send("PATCH", p, Make.D("status", "")), t["status"].Text == null));
            return l;
        }
        void Draw()
        {
            _late = false; _rows.Children.Clear();
            if (_list.Count == 0 && _meta.Has && !_adding) _rows.Children.Add(U.Txt("할 일이 없어요", 14, Look.W4, C.Muted).Mid2().At(0, 40, 0, 40));
            foreach (var t in _list)
            {
                var done = t["status_is_done"].Bool; var p = "timelines/" + t.Id;
                var check = U.IconBtn(done ? "AdmCheckCircle" : "AdmCircle", done ? "완료 취소" : "완료", () => Send("POST", p + "/toggle"), 17, 28, done ? C.Brand : C.Muted, C.Brand);
                var bin = U.IconBtn("AdmBin", "삭제", () => Shell.Now.Delete("할 일을 지울까요?", t["title"].Str, () => Send("DELETE", p)), 14, 28, null, C.Red);
                bin.Visibility = Visibility.Collapsed; if (!done) check.Visibility = Visibility.Collapsed;
                var chips = new StackPanel { Orientation = Orientation.Horizontal };
                if (t["assignee"].Text != null) chips.Children.Add(U.Chip(t["assignee"].Str, t["color"].Str).At(0, 0, 5)); if (t["status_label"].Text != null) chips.Children.Add(U.Chip(t["status_label"].Str, t["status_color"].Str));
                if (chips.Children.Count == 0) chips.Children.Add(U.Chip("태그"));
                Tap tag = null; tag = new Tap(new Border { Background = C.None, Child = chips }, () => Menus.Pop(tag, Tags(t)), C.None) { HorizontalAlignment = HorizontalAlignment.Left }.Help("태그");
                var row = new Border { Background = C.None, BorderBrush = C.Line, BorderThickness = new Thickness(0, 0, 0, 1), Padding = new Thickness(0, 11, 0, 11), Opacity = done ? .55 : 1, Child = new VBox(4, U.Cols(2, new Field(t["title"].Str, "", false, 28, true).Auto(x => { if (x.Length > 0) Send("PATCH", p, Make.D("title", x)); }).At(-6).Star(), check, bin), tag) };
                row.MouseEnter += (s, e) => { check.Visibility = bin.Visibility = Visibility.Visible; }; row.MouseLeave += (s, e) => { bin.Visibility = Visibility.Collapsed; if (!done) check.Visibility = Visibility.Collapsed; };
                _rows.Children.Add(row.Menu(() => Tags(t)));
            }
            var turn = U.Icon("AdmChevron", 15, C.Muted); turn.RenderTransformOrigin = new Point(.5, .5); turn.RenderTransform = new RotateTransform(_past == null ? 0 : 90);
            _rows.Children.Add(U.RowBtn(U.Cols(5, turn, U.Txt("지난 기록", 12, Look.W4, C.Muted), _past == null ? null : U.Txt(_past.Count.ToString(), 12, Look.W4, C.Muted), U.Space()), () => { if (_past == null) Past(); else { _past = null; Draw(); } }, false, 12, 26, new Thickness(4, 0, 4, 0)).At(0, 10));
            foreach (var t in _past ?? new List<J>()) _rows.Children.Add(U.Cols(6, U.Txt(Day.Short(t["done_at"].Str.Split('T', ' ')[0]), 12, Look.W4, C.Muted), U.Txt(t["title"].Str, 12, Look.W4, C.Soft).Star(), U.Txt(t["assignee"].Str, 12, Look.W4, C.Muted)).Hi(24).At(4, 0, 4));
        }
    }

    // ─────────── 휴가 — 한 사람 1년 12개

    sealed class LeaveView
    {
        readonly SchedulePage _page; int _year; J _j = J.None; Pane _pane; readonly ContentControl _body = new ContentControl { Focusable = false }, _tool = new ContentControl { Focusable = false, VerticalAlignment = VerticalAlignment.Center };
        public LeaveView(SchedulePage page, int year) { _page = page; _year = year; _body.Content = U.Loading(160); var _ = Load(); }
        public Pane Pane
        {
            get
            {
                if (_pane == null) { _pane = new Pane("휴가", null, new UIElement[] { _tool }, _body, null); _body.SizeChanged += (s, e) => { if ((e.PreviousSize.Width >= 560) != (e.NewSize.Width >= 560) && _j.Has) Draw(); }; }
                return _pane;
            }
        }
        public async Task Load()
        {
            var want = _year;
            try { var now = (await Api.Call("GET", "schedule/report?year=" + want))["report"]; if (want != _year || now.Same == _j.Same) return; _j = now; Draw(); } catch (Exception e) { Shell.Now.Fail(e, _j.Has); }
        }
        static string Span(string a, string b) => a == b ? Day.Month(a) : Day.Month(a) + " – " + Day.Month(b);

        void Draw()
        {
            var years = _j["years"].Arr.Select(x => x.Int).ToList(); Tap pick = null;
            if (years.Count > 1) pick = U.Btn(_year + "년", () => Menus.Pop(pick, years.Select(y => new Item(y + "년", () => { _year = y; var _ = Load(); }, y == _year))));
            _tool.Content = pick;
            var people = _j["people"].Arr; int Top(string k) => Math.Max(1, people.SelectMany(p => p[k].Arr.Select(x => x.Int)).DefaultIfEmpty(0).Max()); int months = Top("months"), days = Top("weekdays"); var used = people.Any(p => p["months"].Arr.Any(x => x.Int > 0));
            int Notes(J p) => new[] { "longest", "last", "next" }.Count(k => p[k].Has); var most = people.Select(Notes).DefaultIfEmpty(0).Max(); var wide = _body.ActualWidth >= 560;
            var v = new VBox(28, new Tiles(32, 0, wide ? Math.Max(1, people.Count) : 1, people.Select(p => (UIElement)Person(p, months, days, used, wide ? (most - Notes(p)) * 42 : 0))));
            var both = _j["together"].Arr;
            if (both.Count > 0) v.Children.Add(U.Section("같이 쉰 날", both.Count, U.Txt(string.Join(", ", both.Select(d => $"{Day.Month(d.Str)} ({Day.Names[Day.Weekday(d.Str)]})")), 13.5, Look.W4, C.Soft).Wrap(22)));
            var kinds = _j["kinds"].Arr;
            if (kinds.Count > 0)
            {
                var top = Math.Max(1, kinds.Max(k => k["count"].Int)); var l = new VBox();
                foreach (var k in kinds) { var n = k["count"].Int; var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(n, GridUnitType.Star) }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(top * 1.12 - n, GridUnitType.Star) }); g.Children.Add(new Border { Height = 12, CornerRadius = new CornerRadius(0, 4, 4, 0), Background = C.Brand }); var t = U.Txt(n.ToString(), 13, Look.W6).At(8); Grid.SetColumn(t, 1); g.Children.Add(t); l.Children.Add(U.Cols(12, U.Txt(k["name"].Str, 13, Look.W4, C.Soft).W(84), g.Star()).Hi(28)); }
                v.Children.Add(U.Section("일정 종류", kinds.Sum(k => k["count"].Int), l));
            }
            _body.Content = v;
        }

        FrameworkElement Person(J p, int months, int days, bool used, double gap)
        {
            int left = p["left"].Int, total = p["total"].Int; var color = Tone.Of(p["color"].Str).Dot; var v = new VBox();
            v.Children.Add(U.Cols(4, U.Txt(p["name"].Str, 15, Look.W6), U.Space(), U.Txt(left.ToString(), 22, Look.W6, left < 0 ? C.Danger : C.Ink), U.Txt("/ " + total, 14, Look.W5, C.Muted).Do(t => t.VerticalAlignment = VerticalAlignment.Bottom).At(0, 0, 0, 3)));
            v.Children.Add(new Tiles(3, 0, Math.Max(1, total), Enumerable.Range(0, Math.Max(1, total)).Select(i => (UIElement)new Border { Height = 8, CornerRadius = new CornerRadius(4), Background = i < left ? color : C.Press })).At(0, 8, 0, 14));
            void Line(string label, string value, string note = null) => v.Children.Add(U.Cols(8, new VBox(1, U.Txt(label, 13.5, Look.W4, C.Soft), note == null ? null : U.Txt(note, 12, Look.W4, C.Muted)).Star(), U.Txt(value, 14, Look.W6).Do(t => t.VerticalAlignment = VerticalAlignment.Top)).Hi(note == null ? 26 : 42));
            var r = p["rested"]; int rest = r["total"].Int, worked = p["worked"].Int;
            if (rest + worked > 0) { Line("쉰 날", rest + "일", $"휴가 {r["leave"].Str} · 주말 {r["weekend"].Str} · 공휴일 {r["holiday"].Str}"); Line("일한 날", worked + "일"); }
            if (p["longest"].Has) Line("가장 길게 쉰 때", p["longest"]["days"].Int + "일", Span(p["longest"]["start"].Str, p["longest"]["end"].Str));
            if (p["last"].Has) Line("마지막 휴가", p["last"]["days"].Int == 0 ? "오늘" : p["last"]["days"].Int + "일 전", Day.Month(p["last"]["date"].Str));
            if (p["next"].Has) Line("다음 휴가", p["next"]["days"].Int + "일 뒤", Day.Month(p["next"]["date"].Str));
            if (gap > 0) v.Children.Add(new Border { Height = gap });
            if (used) { v.Children.Add(Columns("월별", Enumerable.Range(1, 12).Select(i => i.ToString()).ToArray(), "월", p["months"].Arr, months, color)); v.Children.Add(Columns("요일별", new[] { "월", "화", "수", "목", "금" }, "요일", p["weekdays"].Arr, days, color)); }
            if (p["uses"].Arr.Count > 0)
            {
                var l = new VBox();
                foreach (var u in p["uses"].Arr) l.Children.Add(U.RowBtn(U.Cols(8, U.Txt(u["title"].Str, 13.5).Star(), U.Txt(Span(u["start"].Str, u["end"].Text ?? u["start"].Str), 13.5, Look.W5, C.Muted), U.Txt(u["days"].Str + "개", 13.5).Do(t => { t.MinWidth = 28; t.TextAlignment = TextAlignment.Right; })), () => _page.Open("event:" + u.Id), false, 12, 38, new Thickness(8, 0, 8, 0)).At(-8, 0, -8));
                v.Children.Add(new Border { BorderBrush = C.Line, BorderThickness = new Thickness(0, 1, 0, 0), Padding = new Thickness(0, 8, 0, 0), Margin = new Thickness(0, 16, 0, 0), Child = l });
            }
            v.Children.Add(U.Btn("휴가 쓰기", () => _page.TakeLeave(p["name"].Str, _year)).Left().At(0, 12));
            return v;
        }

        static FrameworkElement Columns(string title, string[] labels, string unit, List<J> values, int top, Brush color)
        {
            var now = U.Txt("", 13, Look.W6);
            return new VBox(4, U.Cols(6, U.Txt(title, 13, Look.W4, C.Muted), U.Space(), now), new Tiles(0, 0, labels.Length, labels.Select((l, i) =>
            {
                var n = i < values.Count ? values[i].Int : 0; var bar = new Border { Width = 14, Height = 58.0 * n / top, CornerRadius = new CornerRadius(4, 4, 0, 0), Background = color, HorizontalAlignment = HorizontalAlignment.Center };
                var cell = new Border { Background = C.None, Child = new VBox(0, new Border { Height = 78, BorderBrush = C.Line, BorderThickness = new Thickness(0, 0, 0, 1), Child = new VBox(2, U.Txt(n > 0 ? n.ToString() : "", 12).Mid2(), bar) { VerticalAlignment = VerticalAlignment.Bottom } }, U.Txt(l, 11, Look.W4, C.Muted).Mid2().At(0, 3)) };
                cell.MouseEnter += (s, e) => now.Text = $"{l}{unit} {n}개"; cell.MouseLeave += (s, e) => now.Text = "";
                return (UIElement)cell;
            }))).At(0, 14);
        }
    }
}
