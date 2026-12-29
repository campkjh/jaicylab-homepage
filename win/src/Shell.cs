using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Windows.Shell;
using System.Windows.Threading;

namespace JaicyDesk
{
    sealed class Spot
    {
        public string Id, Title, Group; public uint Tint; public Func<Page> Make;
        public Spot(string id, string title, string group, uint tint, Func<Page> make) { Id = id; Title = title; Group = group; Tint = tint; Make = make; }
    }

    /// <summary>창 하나 — 왼쪽 메뉴 + 떠 있는 판 · 확인 창 · 알림글 · 실시간</summary>
    sealed class Shell : Window
    {
        public static Shell Now;
        public string Me = "", Position, Avatar;
        public bool Boss, Ready;
        /// <summary>전달받은 계정의 첫 자료(볼 수 있는 폴더 · 화면)</summary>
        public J Partner = J.None;
        public Page Page { get; private set; }
        public string At { get; private set; }
        /// <summary>다른 화면에서 열어 달라고 한 것</summary>
        public int OpenProject; public string OpenDay; public bool OpenLeave;

        readonly Grid _root = new Grid { Focusable = true, FocusVisualStyle = null }, _host = new Grid(), _over = new Grid(), _toast = new Grid { IsHitTestVisible = true };
        public UIElement Rest => _root;
        readonly Border _side = new Border();
        readonly DispatcherTimer _live = new DispatcherTimer { Interval = TimeSpan.FromSeconds(4) };
        Tap _max;

        public Shell()
        {
            Now = this;
            Title = "제이씨랩";
            Icon = BitmapFrame.Create(new Uri("pack://application:,,,/JaicyLab;component/app.ico"));
            FontFamily = Look.Font; FontSize = 14; Foreground = C.Ink; Background = C.Canvas;
            UseLayoutRounding = true; SnapsToDevicePixels = true;
            TextOptions.SetTextFormattingMode(this, TextFormattingMode.Ideal);
            MinWidth = 1080; MinHeight = 660;
            var area = SystemParameters.WorkArea;
            Width = Math.Min(Math.Max(MinWidth, Prefs.Get("width").Num is double w && w > 0 ? w : 1440), area.Width); Height = Math.Min(Math.Max(MinHeight, Prefs.Get("height").Num is double h && h > 0 ? h : 900), area.Height);
            WindowStartupLocation = WindowStartupLocation.CenterScreen;
            if (Prefs.Get("max").Bool) WindowState = WindowState.Maximized;
            WindowChrome.SetWindowChrome(this, new WindowChrome { CaptionHeight = 34, ResizeBorderThickness = new Thickness(6), GlassFrameThickness = new Thickness(0, 0, 0, 1), CornerRadius = new CornerRadius(0), UseAeroCaptionButtons = false });

            _root.Children.Add(_host); _root.Children.Add(_over); _root.Children.Add(_toast); _root.Children.Add(Caption());
            Content = _root;
            void Edge() { _root.Margin = WindowState == WindowState.Maximized ? new Thickness(SystemParameters.WindowResizeBorderThickness.Left + 3) : new Thickness(0); ((Path)_max.Face.Child).Data = Geometry.Parse(WindowState == WindowState.Maximized ? "M2.5,0.5 L9.5,0.5 L9.5,7.5 M0.5,2.5 L7.5,2.5 L7.5,9.5 L0.5,9.5 Z" : "M0.5,0.5 L9.5,0.5 L9.5,9.5 L0.5,9.5 Z"); }
            StateChanged += (s, e) => Edge();
            Edge();
            Closing += (s, e) => { U.Blur(); var b = RestoreBounds; if (!b.IsEmpty) { Prefs.Set("width", b.Width); Prefs.Set("height", b.Height); } Prefs.Set("max", WindowState == WindowState.Maximized); };
            PreviewKeyDown += Keys;
            PreviewMouseDown += (s, e) =>
            {
                if (Up(e.OriginalSource) != null || !Typing) return;
                // 단추를 눌렀으면 자판은 이미 그 단추로 갔다 — 거기서 또 빼앗으면 누른 것이 풀린다
                Dispatcher.BeginInvoke(new Action(() => { if (Typing) U.Blur(); }), DispatcherPriority.Input);
            };
            _live.Tick += async (s, e) => { _live.Stop(); await Pulse(); Pace(); };
            Activated += (s, e) => { if (Ready && _live.IsEnabled) Pace(1); };
            Loaded += async (s, e) => { if (Vault.Token == null) Login(); else { _host.Children.Clear(); _host.Children.Add(U.Loading()); await Enter(); } };
            Updater.Changed += () => { if (Ready) Side(); };
        }
        static bool Typing => Keyboard.FocusedElement is TextBoxBase || Keyboard.FocusedElement is PasswordBox;
        /// <summary>누른 곳이 글 칸 안인가 — 비밀번호 칸은 TextBoxBase 가 아니라 따로 본다</summary>
        static System.Windows.Controls.Control Up(object o) => o is DependencyObject d ? (System.Windows.Controls.Control)U.Up<TextBoxBase>(d) ?? (System.Windows.Controls.Control)U.Up<Secret>(d)?.Box ?? U.Up<Field>(d)?.Box : null;

        // ─────────── 창 단추

        UIElement Caption()
        {
            Tap One(string path, string name, Action act, Brush over, bool close = false)
            {
                var p = new Path { Data = Geometry.Parse(path), Stroke = C.Soft, StrokeThickness = 1, Width = 10, Height = 10, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, SnapsToDevicePixels = true };
                var t = new Tap(new Border { Width = 46, Height = 32, Background = C.None, Child = p }, act, over) { Focusable = false, Cursor = Cursors.Arrow };
                AutomationProperties.SetName(t, name);
                if (close) { t.MouseEnter += (s, e) => p.Stroke = Brushes.White; t.MouseLeave += (s, e) => p.Stroke = C.Soft; }
                WindowChrome.SetIsHitTestVisibleInChrome(t, true);
                return t;
            }
            _max = One("M0.5,0.5 L9.5,0.5 L9.5,9.5 L0.5,9.5 Z", "최대화", () => WindowState = WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized, C.Press);
            var g = U.Cols(0, One("M0,5 L10,5", "최소화", () => WindowState = WindowState.Minimized, C.Press), _max, One("M0.5,0.5 L9.5,9.5 M9.5,0.5 L0.5,9.5", "닫기", Close, C.H(0xE81123), true));
            g.HorizontalAlignment = HorizontalAlignment.Right; g.VerticalAlignment = VerticalAlignment.Top;
            return g;
        }

        public void Front()
        {
            if (WindowState == WindowState.Minimized) WindowState = WindowState.Normal;
            Show(); Activate(); Topmost = true; Topmost = false; Focus();
        }

        // ─────────── 자판

        void Keys(object s, KeyEventArgs e)
        {
            var key = e.Key == Key.System ? e.SystemKey : e.Key;
            if (key == Key.ImeProcessed) return;
            if (key == Key.Escape) { if (_ask != null) { _ask(); e.Handled = true; } else if (Page != null && Page.Back()) e.Handled = true; return; }
            if (_ask != null || Page == null || !Ready) return;
            if (key == Key.F5) { Refresh(); e.Handled = true; return; }
            if (Keyboard.Modifiers != ModifierKeys.Control) return;
            var n = key >= Key.D1 && key <= Key.D9 ? key - Key.D1 : key >= Key.NumPad1 && key <= Key.NumPad9 ? key - Key.NumPad1 : -1;
            if (n >= 0) { var all = Spots; if (n < all.Count) Go(all[n].Id); e.Handled = true; }
            else if (key == Key.N) { Page.New(); e.Handled = true; }
            else if (key == Key.F) { Page.Find(); e.Handled = true; }
            else if (key == Key.R) { Refresh(); e.Handled = true; }
            else if (key == Key.OemComma && !Vault.Partner) { Go("settings"); e.Handled = true; }
        }
        public void Refresh() { Page?.Reload(); if (!Vault.Partner) Pulse(); }

        // ─────────── 로그인

        public void Login() { Ready = false; _live.Stop(); Page = null; At = null; _host.Children.Clear(); _host.Children.Add(new LoginView()); }

        public async Task Enter()
        {
            try
            {
                if (Vault.Partner)
                {
                    Partner = await Api.Call("GET", "/api/partner/home");
                    Me = Partner["me"]["name"].Str; Boss = false; Position = Avatar = null;
                }
                else
                {
                    var m = await Api.Call("GET", "/api/admin/me");
                    Me = m["name"].Str; Position = m["position"].Text; Avatar = m["avatarUrl"].Text; Boss = m["owner"].Bool; Partner = J.None;
                }
                Ready = true;
                Frame();
                Go(Spots.Any(x => x.Id == Prefs.Get("page").Str) ? Prefs.Get("page").Str : Vault.Partner ? Spots[0].Id : "schedule");
                _rev = null; News.Reset(Me);
                Pace(1);
            }
            catch (ApiError e) when (e.Status == 401) { Leave(); }
            catch (Exception e)
            {
                Fail(e);
                // 인터넷이 없으면 로그인은 두고 다시 해 본다
                if (!Ready && Vault.Token != null) U.Later(4, async () => { if (!Ready && Vault.Token != null) await Enter(); });
            }
        }
        public void Leave()
        {
            if (Vault.Partner && Vault.Token != null) { var _ = Quiet(Api.Call("POST", "/api/partner/logout", Make.D())); }
            Vault.Clear(); Feed.Forget(); WorkPage.Forget(); CollabPage.Forget(); Months.Forget(); News.Close(); Me = ""; Avatar = Position = null; Partner = J.None;
            Drop();
            Login();
        }
        static async Task Quiet(Task t) { try { await t; } catch (Exception) { } }

        // ─────────── 틀

        static readonly List<Spot> Staff = new List<Spot>
        {
            new Spot("home", "대시보드", null, 0xE8F1FF, () => new HomePage()),
            new Spot("schedule", "스케줄", "일정 · 작업", 0xE3F2FF, () => new SchedulePage()), new Spot("projects", "프로젝트", "일정 · 작업", 0xFFF4D9, () => new ProjectsPage()), new Spot("collab", "협업", "일정 · 작업", 0xE6F7EC, () => new CollabPage(null)),
            new Spot("accounts", "계정", "고객 · 계약", 0xFFF0DC, () => new AccountsPage()), new Spot("quotes", "견적함", "고객 · 계약", 0xE1F6F5, () => new QuotesPage()), new Spot("contracts", "계약서", "고객 · 계약", 0xF0EBFF, () => new ContractsPage()),
            new Spot("phrases", "자주쓰는말", "도구", 0xE4F5FF, () => new PhrasesPage()), new Spot("settings", "설정", "도구", 0xEFF1F5, () => new SettingsPage()),
        };
        public static readonly (string key, string label, string icon, uint tint)[] Sections = { ("accounts", "계정", "accounts", 0xFFF0DC), ("calendar", "캘린더", "schedule", 0xE3F2FF), ("reports", "진행 보고", "projects", 0xFFF4D9), ("handover", "인수인계", "contracts", 0xF0EBFF) };
        public List<Spot> Spots
        {
            get
            {
                if (!Vault.Partner) return Staff;
                var can = Partner["me"]["can"];
                var l = Sections.Where(s => can[s.key].Bool).Select(s => new Spot(s.key, s.label, null, s.tint, () => new CollabPage(s.key))).ToList();
                return l.Count > 0 ? l : new List<Spot> { new Spot("none", "협업", null, 0xE6F7EC, () => new CollabPage("none")) };
            }
        }

        void Frame()
        {
            _host.Children.Clear();
            var g = new Grid();
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(242) }); g.ColumnDefinitions.Add(new ColumnDefinition());
            g.Children.Add(_side);
            var body = new Grid { Margin = new Thickness(0, 34, 13, 13) };
            body.Name = "body"; Grid.SetColumn(body, 1); g.Children.Add(body);
            _body = body;
            _host.Children.Add(g);
            Side();
        }
        Grid _body;

        public void Side()
        {
            var list = new VBox(18);
            foreach (var g in Spots.GroupBy(x => x.Group))
            {
                var v = new VBox(2);
                if (g.Key != null) v.Children.Add(U.Txt(g.Key, 12, Look.W5, C.Muted).At(8, 0, 0, 4));
                foreach (var p in g)
                {
                    var on = p.Id == At;
                    var icon = Vault.Partner ? Sections.FirstOrDefault(s => s.key == p.Id).icon ?? "collab" : p.Id;
                    var art = new Image { Source = Look.Asset("menu-" + icon), Width = 18, Height = 18 };
                    RenderOptions.SetBitmapScalingMode(art, BitmapScalingMode.HighQuality);
                    var row = U.RowBtn(U.Cols(10, new Border { Width = 28, Height = 28, CornerRadius = new CornerRadius(7), Background = C.H(p.Tint), Child = art }.Mid(), U.Txt(p.Title, 14, on ? Look.W6 : Look.W5, on ? C.Ink : C.Soft).Star()), () => Go(p.Id), on, 12, 38, new Thickness(6, 0, 8, 0));
                    AutomationProperties.SetName(row, p.Title);
                    v.Children.Add(row);
                }
                list.Children.Add(v);
            }
            var foot = new VBox(10);
            if (Updater.Text is string say) foot.Children.Add(U.Btn(say, Updater.Press, 36).Do(b => b.HorizontalAlignment = HorizontalAlignment.Stretch));
            var who = U.Cols(10, U.Avatar(Me, Avatar, 32), new VBox(1, U.Txt(Me, 14, Look.W6), Position != null ? U.Txt(Position, 12, Look.W4, C.Muted) : null).Mid().Star());
            foot.Children.Add(U.Cols(10, (Vault.Partner ? (UIElement)who : new Tap(new Border { Background = C.None, Child = who }, () => Go("settings"), C.None)).Star(),
                U.IconBtn("AdmExit", "로그아웃", () => Ask("로그아웃할까요?", null, "로그아웃", false, Leave), 16, 32, C.Soft, null, true)).At(6, 0, 6));
            var d = new DockPanel { Margin = new Thickness(16, 0, 14, 14) };
            var mark = U.Wordmark(18).Left().At(8, 30, 0, 22); DockPanel.SetDock(mark, Dock.Top); d.Children.Add(mark);
            DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot);
            d.Children.Add(U.Scroll(list, false));
            _side.Child = d;
        }

        public void Go(string id)
        {
            var spot = Spots.FirstOrDefault(x => x.Id == id);
            if (spot == null || _body == null) return;
            U.Blur();
            if (At == id && Page != null) { Page.Arrive(); return; }
            At = id;
            Prefs.Set("page", id);
            Side();
            Swap(spot.Make());
        }
        /// <summary>같은 메뉴 안에서 판만 바꾼다(계약서 목록 ↔ 한 건)</summary>
        public void Swap(Page p)
        {
            U.Blur();
            Page = p;
            _body.Children.Clear();
            _body.Children.Add(p);
            p.BeginAnimation(OpacityProperty, U.To(1, .2, .3));
            p.Start();
        }

        // ─────────── 확인 창 · 알림글

        Action _ask;
        public bool Asking => _ask != null;
        void Drop() { _ask = null; _over.Children.Clear(); }

        /// <summary>창 안 팝업 — build 는 닫는 일을 받아 내용을 만든다</summary>
        public void Popup(double width, Func<Action, UIElement> build)
        {
            U.Blur();
            Action close = () => { Drop(); Page?.Settle(); };
            _ask = close;
            var dim = new Border { Background = C.Dim };
            dim.MouseLeftButtonUp += (s, e) => close();
            var shade = new Border { CornerRadius = new CornerRadius(26), Background = C.Sheet, Effect = new DropShadowEffect { BlurRadius = 50, ShadowDepth = 14, Direction = 270, Opacity = .18, Color = Colors.Black } };
            var face = U.Layers(shade, new Border { CornerRadius = new CornerRadius(26), Background = C.Sheet, Padding = new Thickness(22), Child = build(close) });
            face.Width = width; face.HorizontalAlignment = HorizontalAlignment.Center; face.VerticalAlignment = VerticalAlignment.Center;
            var z = new ScaleTransform(1, 1); face.RenderTransform = z; face.RenderTransformOrigin = new Point(.5, .5);
            _over.Children.Clear(); _over.Children.Add(dim); _over.Children.Add(face);
            KeyboardNavigation.SetTabNavigation(face, KeyboardNavigationMode.Cycle);
            _over.BeginAnimation(OpacityProperty, U.To(1, .18, 0)); z.BeginAnimation(ScaleTransform.ScaleXProperty, U.To(1, .25, .95)); z.BeginAnimation(ScaleTransform.ScaleYProperty, U.To(1, .25, .95));
        }
        public void Ask(string title, string message, string yes, bool danger, Action act) => Popup(380, close =>
        {
            var ok = U.Btn(yes, () => { close(); act(); }, 36, danger);
            U.Later(.05, () => ok.Focus());
            return new VBox(0, U.Txt(title, 17, Look.W6).Wrap(), message == null ? null : U.Txt(message, 14, Look.W4, C.Soft).Wrap(21).At(0, 8), U.Cols(8, U.Space(), U.Btn("취소", close, 36), ok).At(0, 20));
        });
        public void Delete(string title, string message, Action act) => Ask(title, message, "삭제", true, act);
        public void Prompt(string title, (string hint, string value)[] fields, string yes, Action<string[]> act) => Popup(380, close =>
        {
            var all = fields.Select(f => new Field(f.value, f.hint)).ToArray();
            void Go() { var v = all.Select(f => f.Value).ToArray(); close(); act(v); }
            for (var i = 0; i < all.Length; i++) { var n = i; all[i].Submit = () => { if (n + 1 < all.Length) all[n + 1].Box.Focus(); else Go(); }; }
            U.Later(.05, () => { all[0].Box.Focus(); all[0].Box.SelectAll(); });
            return new VBox(0, U.Txt(title, 17, Look.W6), new VBox(8, all).At(0, 16), U.Cols(8, U.Space(), U.Btn("취소", close, 36), U.Btn(yes, Go, 36)).At(0, 20));
        });

        int _say;
        public string Said { get; private set; }
        public void Say(string text, bool bad = false, Action undo = null)
        {
            Said = text;
            var n = ++_say;
            void Gone() { if (n == _say) _toast.Children.Clear(); }
            var row = U.Cols(8, U.Icon(bad ? "AdmInfo" : "AdmCheckCircle", 16, bad ? C.Red : C.Brand), U.Txt(text), undo == null ? null : U.Link("되돌리기", () => { Gone(); undo(); }, 14, C.Ink).At(8));
            var r = new CornerRadius(22);
            var box = U.Layers(new Border { CornerRadius = r, Background = C.Sheet, Effect = new DropShadowEffect { BlurRadius = 24, ShadowDepth = 5, Direction = 270, Opacity = .14, Color = C.Hue(0x14183C) } }, new Border { CornerRadius = r, Background = C.Sheet, BorderBrush = C.Box, BorderThickness = new Thickness(1), Padding = new Thickness(18, 0, 18, 0), Child = row });
            box.Height = 44; box.MaxWidth = 640; box.HorizontalAlignment = HorizontalAlignment.Center; box.VerticalAlignment = VerticalAlignment.Top; box.Margin = new Thickness(0, 20, 0, 0); box.IsHitTestVisible = undo != null;
            var m = new TranslateTransform(); box.RenderTransform = m;
            WindowChrome.SetIsHitTestVisibleInChrome(box, true);
            AutomationProperties.SetLiveSetting(box, AutomationLiveSetting.Polite);
            _toast.Children.Clear(); _toast.Children.Add(box);
            m.BeginAnimation(TranslateTransform.YProperty, U.To(0, .35, -50)); box.BeginAnimation(OpacityProperty, U.To(1, .2, 0));
            U.Later(undo != null ? 9 : bad ? 3.5 : 1.8, () => { if (n != _say) return; var a = U.To(0, .2); a.Completed += (s, e) => Gone(); box.BeginAnimation(OpacityProperty, a); });
        }

        [DllImport("user32.dll")] static extern uint GetClipboardSequenceNumber();
        public void Copy(string text, string what, bool secret = false)
        {
            if (string.IsNullOrEmpty(text)) { Say(what + " 없음", true); return; }
            try
            {
                var d = new DataObject();
                d.SetText(text.Replace("\r\n", "\n").Replace("\n", "\r\n"));
                // 비밀번호는 윈도우 클립보드 기록(Win+V)과 다른 기기에 남지 않게 표시하고 2분 뒤 지운다
                if (secret)
                {
                    d.SetData("ExcludeClipboardContentFromMonitorProcessing", new System.IO.MemoryStream(new byte[4]));
                    d.SetData("CanIncludeInClipboardHistory", new System.IO.MemoryStream(new byte[4])); d.SetData("CanUploadToCloudClipboard", new System.IO.MemoryStream(new byte[4]));
                }
                Clipboard.SetDataObject(d, true);
                var n = GetClipboardSequenceNumber();
                if (secret) U.Later(120, () => { if (GetClipboardSequenceNumber() == n) try { Clipboard.Clear(); } catch (Exception) { } });
                Say(what + " 복사됨");
            }
            catch (Exception) { Say("복사하지 못했어요. 다시 해 주세요.", true); }
        }

        // ─────────── 서버 일

        /// <summary>서버 일 하나 — 실패하면 알리고, 로그인이 풀렸으면 로그인 화면으로</summary>
        public async void Run(Func<Task> work, Action failed = null) { try { await work(); } catch (Exception e) { Fail(e); failed?.Invoke(); } }
        public void Fail(Exception e, bool quiet = false)
        {
            var a = e as ApiError;
            if (a == null) Home.Log(e.ToString());
            if (a != null && (a.Status == 0 || a.Status >= 502)) _lost = true;
            if (a != null && a.Status == 401 && Ready) { Leave(); Say("로그인이 풀렸어요", true); }
            else if (!quiet) Say(a?.Message ?? "처리하지 못했어요.", true);
        }

        // ─────────── 실시간 — 표마다 '바뀜 번호'를 보고 바뀐 화면만 다시 받는다

        Dictionary<string, object> _rev;
        bool _lost, _pulsing;
        void Pace(double sec = 0) { _live.Stop(); if (!Ready) return; _live.Interval = TimeSpan.FromSeconds(sec > 0 ? sec : Vault.Partner ? (IsActive ? 20 : 120) : _lost ? 3 : IsActive ? 4 : 15); _live.Start(); }
        async Task Pulse()
        {
            if (!Ready || _pulsing) return;
            _pulsing = true;
            try
            {
                if (Vault.Partner)
                {
                    var h = await Api.Call("GET", "/api/partner/home");
                    if (h.Same != Partner.Same) { Partner = h; Me = h["me"]["name"].Str; Side(); if (Spots.All(x => x.Id != At)) Go(Spots[0].Id); }
                    _lost = false;
                    Page?.Reload();
                    return;
                }
                var now = (await Api.Call("GET", "pulse"))["rev"].Obj;
                var old = _rev; _rev = now;
                if (old == null) { if (_lost) { _lost = false; Page?.Reload(); } await News.Check(new[] { "schedule_events", "meal_entries", "medinity_quotes" }); return; }
                var changed = now.Where(x => !old.TryGetValue(x.Key, out var v) || new J(v).Str != new J(x.Value).Str).Select(x => x.Key).ToArray();
                if (_lost) { _lost = false; Months.Stale(); Page?.Reload(); }
                else if (changed.Length > 0) Touch(changed);
                await News.Check(changed);
            }
            catch (Exception e) { Fail(e, true); }
            finally { _pulsing = false; }
        }
        /// <summary>이 표들이 바뀌었다 — 떠 있는 화면이 쓰는 표면 다시 받는다</summary>
        public void Touch(params string[] tables)
        {
            if (tables.Intersect(Months.Tables).Any()) Months.Stale();
            if (Page != null && Page.Tables.Intersect(tables).Any()) Page.Reload();
        }
    }

    // ─────────── 로그인 화면

    sealed class LoginView : Grid
    {
        public LoginView()
        {
            var signing = false; var busy = false;
            var name = new Field("", "이름"); var id = new Field("", "아이디");
            Tap go = null, flip = null;
            Secret pw = null;
            async void Go()
            {
                if (busy || pw.Box.Password.Length == 0 || (signing && (id.Value.Length == 0 || name.Value.Length == 0))) return;
                busy = true; go.Off(true); go.Label.Text = signing ? "신청하는 중" : "로그인하는 중";
                try
                {
                    if (signing) { await Api.SignUp(id.Value, pw.Box.Password, name.Value); signing = false; pw.Box.Clear(); Shell.Now.Say("신청했어요. 승인되면 로그인할 수 있어요"); }
                    else { await Api.Login(id.Value, pw.Box.Password); pw.Box.Clear(); await Shell.Now.Enter(); }
                }
                catch (Exception e) { Shell.Now.Fail(e); }
                busy = false; go.Off(false); Draw();
            }
            void Draw() { name.Visibility = signing ? Visibility.Visible : Visibility.Collapsed; go.Label.Text = signing ? "가입 신청" : "로그인"; ((TextBlock)flip.Face.Child).Text = signing ? "로그인으로" : "가입 신청"; }
            pw = new Secret("비밀번호", Go);
            name.Submit = () => id.Box.Focus(); id.Submit = () => pw.Box.Focus();
            go = U.Btn("로그인", Go, 48).Do(b => b.HorizontalAlignment = HorizontalAlignment.Stretch).At(0, 6);
            flip = U.Link("가입 신청", () => { signing = !signing; Draw(); }).Do(b => b.HorizontalAlignment = HorizontalAlignment.Center).At(0, 20);
            Children.Add(new VBox(0, U.Wordmark(26).At(0, 0, 0, 32), new VBox(10, name, id, pw, go), flip) { Width = 320, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 0, 0, 60) });
            Draw();
            Loaded += (s, e) => id.Box.Focus();
        }
    }
}
