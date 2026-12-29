using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Threading;

namespace JaicyDesk
{
    /// <summary>서버 답 하나를 들고 있는 화면 자료</summary>
    sealed class Feed
    {
        static readonly Dictionary<string, J> Kept = new Dictionary<string, J>();
        public static void Forget() => Kept.Clear();
        public readonly string Path;
        public J J;
        public int Busy;
        int _turn;
        public Feed(string path) { Path = path; J = Kept.TryGetValue(path, out var j) ? j : J.None; }
        public bool Ready => J.Has;
        /// <summary>바뀐 것이 있으면 true</summary>
        public async Task<bool> Load()
        {
            var turn = ++_turn;
            var now = await Api.Call("GET", Path);
            // 저장을 보내는 중이거나 더 늦게 부른 것이 있으면 옛 답이다
            if (Busy > 0 || turn != _turn) return false;
            var same = Ready && now.Same == J.Same;
            J = Kept[Path] = now;
            return !same;
        }
        /// <summary>화면에 먼저 반영</summary>
        public void Put(J j) { J = Kept[Path] = j; }
    }

    /// <summary>오른쪽 상세: 머리 56 + 내용 + 아래 단추</summary>
    sealed class Pane : Grid
    {
        public readonly ScrollViewer Scroll;
        public readonly TextBlock State = U.Txt("", 12, Look.W4, C.Muted);
        public Pane(string title, string state, UIElement[] tools, UIElement content, UIElement[] foot)
        {
            Background = C.Sheet;
            RowDefinitions.Add(new RowDefinition { Height = new GridLength(56) }); RowDefinitions.Add(new RowDefinition()); RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            State.Text = state ?? "";
            var row = new List<UIElement> { U.Txt(title, 14, Look.W6), State.Star() };
            if (tools != null) row.AddRange(tools);
            row.Add(U.IconBtn("AdmX", "닫기", () => Shell.Now.Page?.Shut(), 13, 32, C.Soft, null, true));
            Children.Add(U.Cols(8, row.ToArray()).At(20, 0, 14));
            Scroll = U.Scroll(content); if (content is FrameworkElement f) f.Margin = new Thickness(20, 4, 20, 32);
            SetRow(Scroll, 1); Children.Add(Scroll);
            if (foot != null && foot.Any(x => x != null)) { var b = new Border { BorderBrush = C.Line, BorderThickness = new Thickness(0, 1, 0, 0), Padding = new Thickness(20, 12, 20, 16), Child = U.Cols(8, foot) }; SetRow(b, 2); Children.Add(b); }
        }
    }

    /// <summary>떠 있는 판 하나 = 머리 56(제목 · 밑줄 칸 · 단추) | 조절 칸 278 | 본문 | 오른쪽에서 나오는 상세</summary>
    abstract class Page : Border
    {
        public virtual string[] Tables => new string[0];
        public string OpenKey { get; private set; }
        protected string Tab = "all";
        protected bool First = true;
        protected virtual bool Railed => true;
        protected virtual double PaneWidth(string key) => 440;
        protected readonly Grid Head = new Grid(), Body = new Grid(), MainHost = new Grid();
        protected readonly StackPanel Tools = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        protected readonly VBox Rail = new VBox(34);
        readonly StackPanel _tabs = new StackPanel { Orientation = Orientation.Horizontal };
        readonly Border _line = new Border { Height = 2, Background = C.Ink, VerticalAlignment = VerticalAlignment.Bottom, HorizontalAlignment = HorizontalAlignment.Left, Width = 0 };
        readonly Border _rail, _pane = new Border { BorderBrush = C.Line, BorderThickness = new Thickness(1, 0, 0, 0), HorizontalAlignment = HorizontalAlignment.Right, Width = 0, ClipToBounds = true, Background = C.Sheet };
        protected readonly ContentControl Title = new ContentControl { Focusable = false, VerticalAlignment = VerticalAlignment.Center };
        Pane _now;
        int _sending;
        bool _lateMain, _latePane;
        /// <summary>찾기 칸(Ctrl+F)</summary>
        protected Field Seek;

        protected Page(string title)
        {
            CornerRadius = new CornerRadius(20); Background = C.Sheet; BorderBrush = C.Line; BorderThickness = new Thickness(1);
            Title.Content = U.Txt(title, 20, Look.W7);
            var tabs = new Grid { Height = 55 }; tabs.Children.Add(_tabs); tabs.Children.Add(_line);
            Head.Children.Add(U.Cols(22, Title, tabs, U.Space(), Tools).At(22, 0, 14));
            Head.Height = 55;
            Body.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto }); Body.ColumnDefinitions.Add(new ColumnDefinition()); Body.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var s = U.Scroll(Rail.At(22, 24, 22, 40), false);
            _rail = new Border { Width = 278, BorderBrush = C.Line, BorderThickness = new Thickness(0, 0, 1, 0), Child = s, Visibility = Railed ? Visibility.Visible : Visibility.Collapsed };
            Body.Children.Add(_rail);
            Grid.SetColumn(MainHost, 1); Body.Children.Add(MainHost);
            // 상세가 떠 있다는 옅은 그늘
            _shade = new Border { Width = 14, HorizontalAlignment = HorizontalAlignment.Right, IsHitTestVisible = false, Opacity = 0, Background = new LinearGradientBrush(C.Hue(0x14183C, 0), C.Hue(0x14183C, .05), 0) };
            Grid.SetColumn(_shade, 1); Body.Children.Add(_shade);
            Grid.SetColumn(_pane, 2); Body.Children.Add(_pane);
            Child = U.TopFill(U.Under(Head, 56), Body);
            SizeChanged += (o, e) => { ((UIElement)Child).Clip = new RectangleGeometry(new Rect(0, 0, Math.Max(0, ActualWidth - 2), Math.Max(0, ActualHeight - 2)), 19, 19); Fold(); if (OpenKey != null) { _pane.BeginAnimation(WidthProperty, null); _pane.Width = Wide(OpenKey); if (_now != null) _now.Width = _pane.Width - 1; } };
            LostKeyboardFocus += (o, e) => Dispatcher.BeginInvoke(new Action(Settle), DispatcherPriority.Background);
            PreviewMouseLeftButtonUp += (o, e) => Dispatcher.BeginInvoke(new Action(Settle), DispatcherPriority.Background);
        }
        readonly Border _shade;
        double Wide(string key) => Math.Max(300, Math.Min(PaneWidth(key), Math.Max(300, ActualWidth - 40) * (PaneWidth(key) > 440 ? .64 : 1)));
        /// <summary>좁은 창에서 상세가 열리면 조절 칸은 접는다</summary>
        bool _railOn = true;
        protected void ShowRail(bool on) { _railOn = on; Fold(); }
        void Fold() => _rail.Visibility = Railed && _railOn && (OpenKey == null || ActualWidth >= 1000) ? Visibility.Visible : Visibility.Collapsed;

        // ─────────── 자료

        protected abstract Task<bool> Fetch();
        protected abstract void Draw();
        protected virtual Pane Detail(string key) => null;
        public virtual void New() { }
        public virtual void Find() { if (Seek != null) { Seek.Box.Focus(); Seek.Box.SelectAll(); } }
        /// <summary>이미 이 화면일 때 다시 불렸다(다른 화면에서 넘어온 일)</summary>
        public virtual void Arrive() { }

        /// <summary>Esc — 한 겹 닫는다</summary>
        public virtual bool Back() { if (OpenKey == null) return false; Shut(); return true; }

        public void Start() { Draw(); Reload(); }
        public async void Reload()
        {
            try
            {
                var news = await Fetch();
                if (Shell.Now.Page != this) return;
                if (news || First) { First = false; Redraw(); Arrive(); }
            }
            catch (Exception e) { if (Shell.Now.Page == this) Shell.Now.Fail(e, !First); }
        }

        static bool Held(FrameworkElement host) =>
            Menus.Up > 0 || (host.IsMouseOver && Mouse.LeftButton == MouseButtonState.Pressed) || Mouse.Captured is FrameworkElement c && c.IsDescendantOf(host)
            || Keyboard.FocusedElement is TextBoxBase t && !t.IsReadOnly && t.IsDescendantOf(host) && !(t is TextBox b && b.Uid == Field.QuickMark && b.Text.Length == 0);
        string _drawnTab;
        /// <summary>다시 그려도 '넣기' 칸(할 일 · 메모 · 이름)에 치던 글과 커서는 새 칸으로 옮긴다</summary>
        void Keep(FrameworkElement host, bool same, Action draw)
        {
            var old = same ? Quick(host).Where(b => b.Text.Length > 0 || b.IsKeyboardFocused).Select(b => (name: AutomationProperties.GetName(b), text: b.Text, on: b.IsKeyboardFocused)).ToList() : null;
            draw();
            if (old == null || old.Count == 0) return;
            Dispatcher.BeginInvoke(new Action(() =>
            {
                foreach (var o in old)
                {
                    var now = Quick(host).FirstOrDefault(b => AutomationProperties.GetName(b) == o.name); if (now == null) continue;
                    if (now.Text.Length == 0 && o.text.Length > 0) { now.Text = o.text; now.CaretIndex = o.text.Length; }
                    if (o.on && !(Keyboard.FocusedElement is TextBoxBase f && PresentationSource.FromVisual(f) != null)) now.Focus(); // 떼어 낸 옛 칸은 잠시 더 커서가 있는 것으로 나온다
                }
            }), System.Windows.Threading.DispatcherPriority.Loaded);
        }
        static IEnumerable<TextBox> Quick(DependencyObject d)
        {
            for (int i = 0, n = VisualTreeHelper.GetChildrenCount(d); i < n; i++) { var c = VisualTreeHelper.GetChild(d, i); if (c is TextBox b) { if (b.Uid == Field.QuickMark) yield return b; } else foreach (var x in Quick(c)) yield return x; }
        }
        void DrawKept() { _lateMain = false; Keep(MainHost, _drawnTab == Tab, Draw); _drawnTab = Tab; }
        /// <summary>다시 그리기 — 치고 있거나 메뉴가 떠 있는 쪽은 끝난 다음에</summary>
        public void Redraw()
        {
            if (Held(MainHost)) _lateMain = true; else DrawKept();
            if (OpenKey != null) { if (Held(_pane)) _latePane = true; else Repane(); }
        }
        public void Settle()
        {
            if (_lateMain && !Held(MainHost)) DrawKept();
            if (_latePane && OpenKey != null && !Held(_pane)) Repane();
        }

        /// <summary>보내고 다시 받는다</summary>
        protected void Send(string method, string path, object body = null, Action<J> then = null, Action failed = null)
        {
            var f = Busy; _sending++; foreach (var x in f) x.Busy++;
            State();
            Go();
            async void Go()
            {
                J j = null; Exception bad = null;
                try { j = await Api.Call(method, path, body); } catch (Exception e) { bad = e; }
                _sending--; foreach (var x in f) x.Busy--;
                if (bad != null) { Shell.Now.Fail(bad); failed?.Invoke(); }
                else then?.Invoke(j);
                State();
                if (_sending == 0 && Shell.Now.Page == this) { First = First || bad != null; Reload(); }
            }
        }
        /// <summary>보내는 동안 옛 목록으로 덮지 않을 자료들</summary>
        protected virtual Feed[] Busy => new Feed[0];
        void State() { if (_now != null && OpenKey != null && !OpenKey.StartsWith("new")) _now.State.Text = _sending > 0 ? "저장 중" : _now.State.Tag as string ?? ""; }

        // ─────────── 머리

        protected void Tabs(params (string id, string label, int count)[] all)
        {
            _tabs.Children.Clear();
            FrameworkElement on = null;
            foreach (var t in all)
            {
                var now = t.id == Tab;
                var row = U.Cols(5, U.Txt(t.label, 16, now ? Look.W6 : Look.W5, now ? C.Ink : C.Muted), t.count > 0 ? U.Txt(t.count.ToString(), 16, Look.W6, C.BrandInk) : null);
                var b = new Tap(new Border { Height = 55, Background = C.None, Child = row }, () => { if (Tab == t.id) return; PickTab(t.id); }, C.None) { Margin = new Thickness(_tabs.Children.Count > 0 ? 22 : 0, 0, 0, 0) };
                System.Windows.Automation.AutomationProperties.SetName(b, t.label);
                if (now) on = b;
                _tabs.Children.Add(b);
            }
            if (on == null) { _line.Width = 0; return; }
            _tabs.UpdateLayout();
            Dispatcher.BeginInvoke(new Action(() =>
            {
                if (!on.IsDescendantOf(_tabs)) return;
                var x = on.TranslatePoint(new Point(0, 0), _tabs).X;
                if (_line.Width == 0 || double.IsNaN(_line.Width)) { _line.BeginAnimation(WidthProperty, null); _line.BeginAnimation(MarginProperty, null); _line.Width = on.ActualWidth; _line.Margin = new Thickness(x, 0, 0, 0); return; }
                _line.BeginAnimation(WidthProperty, U.To(on.ActualWidth, .32));
                _line.BeginAnimation(MarginProperty, new ThicknessAnimation(new Thickness(x, 0, 0, 0), TimeSpan.FromSeconds(.32)) { EasingFunction = U.Ease });
            }), DispatcherPriority.Loaded);
        }
        protected virtual void PickTab(string id) { Tab = id; Shut(); Draw(); }
        protected void Buttons(params UIElement[] all) { Tools.Children.Clear(); foreach (var b in all) if (b != null) { if (Tools.Children.Count > 0) ((FrameworkElement)b).Margin = new Thickness(8, 0, 0, 0); Tools.Children.Add(b); } }
        protected static VBox Group(string title, IEnumerable<UIElement> rows, UIElement side = null) { var v = new VBox(6, U.Cols(0, U.Txt(title, 14, Look.W6).Star(), side).At(0, 0, 0, 3)); foreach (var r in rows) if (r != null) v.Children.Add(r); return v; }

        // ─────────── 본문

        ScrollViewer _scroll;
        /// <summary>본문 — 다시 그려도 보던 자리를 지킨다</summary>
        protected void Main(UIElement content, bool pad = true)
        {
            if (content is FrameworkElement f && pad) f.Margin = new Thickness(24, 14, 24, 32);
            if (_scroll == null || !MainHost.Children.Contains(_scroll)) { MainHost.Children.Clear(); MainHost.Children.Insert(0, _scroll = U.Scroll(content)); } else _scroll.Content = content;
        }
        protected void MainRaw(UIElement e) { _scroll = null; MainHost.Children.Clear(); MainHost.Children.Add(e); }
        protected static FrameworkElement Count(int n, string noun = null, params UIElement[] tools)
        {
            var t = U.Txt("", 13, Look.W5, C.Muted);
            t.Inlines.Clear();
            if (noun != null) t.Inlines.Add(noun + " ");
            t.Inlines.Add(new System.Windows.Documents.Run(n.ToString()) { FontWeight = Look.W7, Foreground = C.Ink });
            if (noun == null) t.Inlines.Add("개");
            var all = new List<UIElement> { t, U.Space() }; all.AddRange(tools);
            return U.Cols(8, all.ToArray()).Hi(38);
        }

        // ─────────── 상세

        public void Toggle(string key) { if (OpenKey == key) Shut(); else Open(key); }
        public void Open(string key)
        {
            if (OpenKey != null) U.Blur();
            var was = OpenKey;
            OpenKey = key;
            _now = null; _latePane = false;
            Repane();
            if (OpenKey == null) return;
            Fold();
            var w = Wide(key);
            if (was == null || Math.Abs(_pane.ActualWidth - w) > 1) { _pane.BeginAnimation(WidthProperty, U.To(w, .44, _pane.ActualWidth)); _shade.BeginAnimation(OpacityProperty, U.To(1, .3)); }
            Picked(key);
        }
        public void Shut()
        {
            if (OpenKey == null) return;
            U.Blur();
            OpenKey = null; _now = null; _latePane = false;
            Picked(null);
            var a = U.To(0, .34, _pane.ActualWidth); a.Completed += (s, e) => { if (OpenKey == null) { _pane.Child = null; Fold(); } };
            _pane.BeginAnimation(WidthProperty, a); _shade.BeginAnimation(OpacityProperty, U.To(0, .2));
        }
        protected virtual void Picked(string key) { }
        void Repane()
        {
            _latePane = false;
            var at = _now?.Scroll.VerticalOffset ?? 0;
            var p = Detail(OpenKey);
            if (p == null) { if (!First) Shut(); else _pane.Child = U.Loading(160); return; }
            p.Width = Wide(OpenKey) - 1; p.HorizontalAlignment = HorizontalAlignment.Left;
            p.State.Tag = p.State.Text;
            Keep(_pane, _now != null, () => { _now = p; _pane.Child = p; });
            if (at > 0) p.Scroll.ScrollToVerticalOffset(at);
            State();
        }
        protected void RedrawPane() { if (OpenKey != null) Repane(); }
    }
}
