using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Data;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Windows.Threading;

namespace JaicyDesk
{
    // ─────────── 자리 잡기

    /// <summary>위에서 아래로, 사이 간격</summary>
    class VBox : Panel
    {
        public double Gap;
        public VBox(double gap = 0, params UIElement[] kids) { Gap = gap; foreach (var k in kids) if (k != null) Children.Add(k); }
        protected override Size MeasureOverride(Size s)
        {
            double w = 0, h = 0; var n = 0;
            foreach (UIElement c in Children) { c.Measure(new Size(s.Width, double.PositiveInfinity)); if (c.Visibility == Visibility.Collapsed) continue; w = Math.Max(w, c.DesiredSize.Width); h += c.DesiredSize.Height + (n++ > 0 ? Gap : 0); }
            return new Size(double.IsInfinity(s.Width) ? w : Math.Min(w, s.Width), h);
        }
        protected override Size ArrangeOverride(Size s)
        {
            double y = 0;
            foreach (UIElement c in Children) { if (c.Visibility == Visibility.Collapsed) { c.Arrange(new Rect()); continue; } c.Arrange(new Rect(0, y, s.Width, c.DesiredSize.Height)); y += c.DesiredSize.Height + Gap; }
            return s;
        }
    }

    /// <summary>옆으로 늘어놓다 넘치면 다음 줄</summary>
    class Flow : Panel
    {
        readonly double _gap;
        public Flow(double gap, IEnumerable<UIElement> kids) { _gap = gap; foreach (var k in kids) if (k != null) Children.Add(k); }
        Size Go(double width, bool put)
        {
            double x = 0, y = 0, h = 0, wide = 0;
            foreach (UIElement c in Children)
            {
                var z = c.DesiredSize;
                if (x > 0 && x + z.Width > width + 0.1) { x = 0; y += h + _gap; h = 0; }
                if (put) c.Arrange(new Rect(x, y, z.Width, z.Height));
                x += z.Width + _gap; h = Math.Max(h, z.Height); wide = Math.Max(wide, x - _gap);
            }
            return new Size(wide, y + h);
        }
        protected override Size MeasureOverride(Size s) { foreach (UIElement c in Children) c.Measure(new Size(s.Width, double.PositiveInfinity)); return Go(s.Width, false); }
        protected override Size ArrangeOverride(Size s) { Go(s.Width, true); return s; }
    }

    /// <summary>같은 폭 여러 칸 — 최소 폭으로 칸 수를 정하거나(min) 칸 수를 못 박는다(cols)</summary>
    class Tiles : Panel
    {
        readonly double _gap, _min; readonly int _cols;
        public Tiles(double gap, double min, int cols, IEnumerable<UIElement> kids) { _gap = gap; _min = min; _cols = cols; foreach (var k in kids) if (k != null) Children.Add(k); }
        int N(double w) => _cols > 0 ? _cols : Math.Max(1, (int)((w + _gap) / (_min + _gap)));
        protected override Size MeasureOverride(Size s)
        {
            var w = double.IsInfinity(s.Width) ? 900 : s.Width; var n = N(w); var cell = Math.Max(0, (w - _gap * (n - 1)) / n);
            double h = 0;
            for (var i = 0; i < Children.Count; i += n) { double r = 0; for (var k = i; k < Math.Min(i + n, Children.Count); k++) { Children[k].Measure(new Size(cell, double.PositiveInfinity)); r = Math.Max(r, Children[k].DesiredSize.Height); } h += r + (i > 0 ? _gap : 0); }
            return new Size(w, h);
        }
        protected override Size ArrangeOverride(Size s)
        {
            var n = N(s.Width); var cell = Math.Max(0, (s.Width - _gap * (n - 1)) / n); double y = 0;
            for (var i = 0; i < Children.Count; i += n)
            {
                double r = 0;
                for (var k = i; k < Math.Min(i + n, Children.Count); k++) r = Math.Max(r, Children[k].DesiredSize.Height);
                for (var k = i; k < Math.Min(i + n, Children.Count); k++) Children[k].Arrange(new Rect((k - i) * (cell + _gap), y, cell, r));
                y += r + _gap;
            }
            return s;
        }
    }

    static class U
    {
        public static readonly DependencyProperty StarProperty = DependencyProperty.RegisterAttached("Star", typeof(double), typeof(U), new PropertyMetadata(0.0));
        /// <summary>Cols 안에서 남는 폭을 차지한다</summary>
        public static T Star<T>(this T e, double n = 1) where T : UIElement { e.SetValue(StarProperty, n); return e; }
        public static T At<T>(this T e, double l = 0, double t = 0, double r = 0, double b = 0) where T : FrameworkElement { e.Margin = new Thickness(l, t, r, b); return e; }
        public static T W<T>(this T e, double w) where T : FrameworkElement { e.Width = w; return e; }
        public static T Hi<T>(this T e, double h) where T : FrameworkElement { e.Height = h; return e; }
        public static T Left<T>(this T e) where T : FrameworkElement { e.HorizontalAlignment = HorizontalAlignment.Left; return e; }
        public static T Right<T>(this T e) where T : FrameworkElement { e.HorizontalAlignment = HorizontalAlignment.Right; return e; }
        public static T Mid<T>(this T e) where T : FrameworkElement { e.VerticalAlignment = VerticalAlignment.Center; return e; }
        public static T Top<T>(this T e) where T : FrameworkElement { e.VerticalAlignment = VerticalAlignment.Top; return e; }
        public static T Mid2<T>(this T e) where T : FrameworkElement { e.VerticalAlignment = VerticalAlignment.Center; e.HorizontalAlignment = HorizontalAlignment.Center; return e; }
        public static T Do<T>(this T e, Action<T> f) { f(e); return e; }
        public static T Help<T>(this T e, string s) where T : FrameworkElement { if (!string.IsNullOrEmpty(s)) { e.ToolTip = s; AutomationProperties.SetName(e, s); } return e; }
        public static T Off<T>(this T e, bool off) where T : UIElement { e.IsEnabled = !off; e.Opacity = off ? 0.4 : 1; return e; }

        /// <summary>한 줄: Star() 는 남는 폭, 나머지는 제 폭</summary>
        public static Grid Cols(double gap, params UIElement[] kids)
        {
            var g = new Grid();
            foreach (var k in kids)
            {
                if (k == null) continue;
                if (g.Children.Count > 0 && gap > 0) g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(gap) });
                var s = (double)k.GetValue(StarProperty);
                g.ColumnDefinitions.Add(new ColumnDefinition { Width = s > 0 ? new GridLength(s, GridUnitType.Star) : GridLength.Auto });
                Grid.SetColumn(k, g.ColumnDefinitions.Count - 1);
                g.Children.Add(k);
            }
            return g;
        }
        public static UIElement Space() => new Border().Star();
        public static Grid Layers(params UIElement[] kids) { var g = new Grid(); foreach (var k in kids) if (k != null) g.Children.Add(k); return g; }
        /// <summary>위 고정 + 아래 꽉</summary>
        public static Grid TopFill(UIElement top, UIElement rest)
        {
            var g = new Grid();
            g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); g.RowDefinitions.Add(new RowDefinition());
            g.Children.Add(top); Grid.SetRow(rest, 1); g.Children.Add(rest);
            return g;
        }
        public static Border Rule(double top = 0, double bottom = 0) => new Border { Height = 1, Background = C.Line, Margin = new Thickness(0, top, 0, bottom), SnapsToDevicePixels = true };
        /// <summary>아래 줄이 있는 칸</summary>
        public static Border Under(UIElement e, double h = double.NaN) => new Border { Child = e, BorderBrush = C.Line, BorderThickness = new Thickness(0, 0, 0, 1), Height = h };

        public static TextBlock Txt(string s, double size = 14, FontWeight? w = null, Brush c = null)
            => new TextBlock { Text = s ?? "", FontSize = size, FontWeight = w ?? Look.W5, Foreground = c ?? C.Ink, TextTrimming = TextTrimming.CharacterEllipsis, VerticalAlignment = VerticalAlignment.Center };
        /// <summary>여러 줄 글(골라서 복사할 수 있다)</summary>
        public static FrameworkElement Long(string s, double size = 13.5, Brush c = null)
        {
            var t = new TextBox { Text = s ?? "", IsReadOnly = true, TextWrapping = TextWrapping.Wrap, FontSize = size, Foreground = c ?? C.Ink, Background = C.None, BorderThickness = new Thickness(0), Padding = new Thickness(-2, 0, -2, 0), IsTabStop = false, FontWeight = Look.W4, Cursor = Cursors.IBeam, Tag = "read", VerticalScrollBarVisibility = ScrollBarVisibility.Disabled };
            t.SetValue(TextBlock.LineHeightProperty, size * 1.6);
            PassWheel(t);
            return t;
        }
        public static TextBlock Wrap(this TextBlock t, double line = 0, int max = 0) { t.TextWrapping = TextWrapping.Wrap; if (line > 0) { t.LineHeight = line; t.LineStackingStrategy = LineStackingStrategy.BlockLineHeight; } if (max > 0) t.MaxHeight = (line > 0 ? line : t.FontSize * 1.5) * max + 1; return t; }

        public static FrameworkElement Icon(string name, double size = 16, Brush c = null)
        {
            var m = new ImageBrush(Look.Asset(name)) { Stretch = Stretch.Uniform };
            RenderOptions.SetBitmapScalingMode(m, BitmapScalingMode.HighQuality);
            return new Rectangle { Width = size, Height = size, Fill = c ?? C.Ink, OpacityMask = m, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center, IsHitTestVisible = false };
        }
        public static FrameworkElement Wordmark(double h)
        {
            var i = Look.Asset("wordmark"); var m = new ImageBrush(i) { Stretch = Stretch.Uniform };
            RenderOptions.SetBitmapScalingMode(m, BitmapScalingMode.HighQuality);
            return new Rectangle { Height = h, Width = h * i.PixelWidth / i.PixelHeight, Fill = C.Ink, OpacityMask = m };
        }

        public static Border Chip(string s, string tone = "gray")
        {
            var t = Tone.Of(tone);
            return new Border { Height = 22, CornerRadius = new CornerRadius(7), Background = t.Fill, Padding = new Thickness(7, 0, 7, 0), Child = Txt(s, 12, Look.W6, t.Text), HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center };
        }
        public static FrameworkElement Empty(string s) => new TextBlock { Text = s, FontSize = 14, Foreground = C.Muted, HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 72, 0, 72) };
        public static FrameworkElement Loading(double size = 18)
        {
            var p = new Path { Data = Geometry.Parse("M9,1.5 A7.5,7.5 0 1 1 1.5,9"), Stroke = C.Muted, StrokeThickness = 2, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round, Width = 18, Height = 18, RenderTransformOrigin = new Point(.5, .5), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
            var r = new RotateTransform(); p.RenderTransform = r;
            p.IsVisibleChanged += (s, e) => r.BeginAnimation(RotateTransform.AngleProperty, p.IsVisible ? new DoubleAnimation(0, 360, TimeSpan.FromSeconds(0.9)) { RepeatBehavior = RepeatBehavior.Forever } : null);
            return size > 18 ? new Grid { MinHeight = size, Children = { p } } : (FrameworkElement)p;
        }

        /// <summary>사진 · 이모지 한 글자 · 이름 첫 글자 동그라미</summary>
        public static FrameworkElement Avatar(string name, string url, double size = 36)
        {
            var g = new Grid { Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center };
            g.Children.Add(new Ellipse { Fill = C.Fill });
            var one = !string.IsNullOrEmpty(url) && !url.Contains("/") && new StringInfo(url).LengthInTextElements <= 2;
            if (one)
            {
                var d = Emoji.Draw(url);
                g.Children.Add(d != null ? (UIElement)new Image { Source = new DrawingImage(d), Width = size * .54, Height = size * .54 } : Txt(url, size * .5).Mid2());
            }
            else
            {
                var first = string.IsNullOrWhiteSpace(name) ? "" : StringInfo.GetNextTextElement(name.Trim());
                g.Children.Add(Txt(first, size * .36, Look.W6, C.Soft).Mid2());
                if (!string.IsNullOrEmpty(url)) Show(g, url, size);
            }
            return g;
        }
        static async void Show(Grid g, string url, double size)
        {
            var i = await Pic.Load(url, (int)Math.Max(96, size * 2));
            if (i != null) g.Children.Add(new Ellipse { Fill = new ImageBrush(i) { Stretch = Stretch.UniformToFill } });
        }
        public static Border Photo(string url, double radius)
        {
            var b = new Border { CornerRadius = new CornerRadius(radius), Background = C.Fill };
            Paint(b, url);
            return b;
        }
        static async void Paint(Border b, string url) { var i = await Pic.Load(url, 960); if (i != null) b.Background = new ImageBrush(i) { Stretch = Stretch.UniformToFill }; }

        // ─────────── 단추

        /// <summary>단추는 전부 물들이지 않은 옅은 유리 하나(지우기만 빨간 글자)</summary>
        public static Tap Btn(string label, Action act, double height = 32, bool danger = false)
        {
            var big = height >= 48;
            var t = Txt(label, big ? 17 : height < 30 ? 12.5 : 13.5, Look.W6, danger ? C.Danger : C.Ink).Mid2();
            var b = new Border { Height = height, CornerRadius = new CornerRadius(height / 2), Background = C.Glass, BorderBrush = C.Box, BorderThickness = new Thickness(1), Padding = new Thickness(big ? 16 : 13, 0, big ? 16 : 13, 0), Child = t, RenderTransformOrigin = new Point(.5, .5) };
            return new Tap(b, act, C.GlassOver) { VerticalAlignment = VerticalAlignment.Center, Label = t };
        }
        public static Tap Foot(string label, Action act, bool off = false) => Btn(label, act, 48).Star().Off(off);
        public static Tap IconBtn(string icon, string help, Action act, double size = 15, double box = 28, Brush tint = null, Brush over = null, bool glass = false)
        {
            var i = (Rectangle)Icon(icon, size, tint ?? C.Muted);
            var b = new Border { Width = box, Height = box, CornerRadius = new CornerRadius(box / 2), Background = glass ? C.Glass : C.None, BorderBrush = C.Box, BorderThickness = new Thickness(glass ? 1 : 0), Child = i };
            var t = new Tap(b, act, glass ? C.GlassOver : C.Hover) { VerticalAlignment = VerticalAlignment.Center }.Help(help);
            t.MouseEnter += (s, e) => i.Fill = over ?? C.Ink;
            t.MouseLeave += (s, e) => i.Fill = tint ?? C.Muted;
            return t;
        }
        public static Tap Bin(string help, Action act) => IconBtn("AdmBin", help, act, 15, 32, C.Soft, C.Red, true);
        /// <summary>누르는 줄(올리면 옅은 바탕)</summary>
        public static Tap RowBtn(UIElement content, Action act, bool on = false, double radius = 12, double height = double.NaN, Thickness? pad = null)
            => new Tap(new Border { Child = content, CornerRadius = new CornerRadius(radius), Background = on ? C.On : C.None, Height = height, Padding = pad ?? new Thickness(0) }, act, on ? C.On : C.Hover);
        public static Tap Link(string s, Action act, double size = 13, Brush c = null)
        {
            var t = Txt(s, size, Look.W5, c ?? C.Muted);
            var b = new Tap(new Border { Background = C.None, Child = t }, act, C.None) { VerticalAlignment = VerticalAlignment.Center };
            b.MouseEnter += (x, e) => t.Foreground = C.Ink; b.MouseLeave += (x, e) => t.Foreground = c ?? C.Muted;
            return b;
        }
        /// <summary>눌러서 복사되는 글</summary>
        public static Tap CopyText(string s, string what, double size = 14, FontWeight? w = null, Brush c = null, bool mono = false, bool secret = false)
        {
            var t = Txt(string.IsNullOrEmpty(s) ? "—" : s, size, w, string.IsNullOrEmpty(s) ? C.Muted : c);
            if (mono) t.FontFamily = Look.Mono;
            var b = new Tap(new Border { Background = C.None, Child = t }, () => { if (!string.IsNullOrEmpty(s)) Shell.Now.Copy(s, what, secret); }, C.None) { HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center };
            if (!string.IsNullOrEmpty(s)) { b.MouseEnter += (x, e) => t.TextDecorations = TextDecorations.Underline; b.MouseLeave += (x, e) => t.TextDecorations = null; b.ToolTip = "복사"; }
            return b;
        }
        /// <summary>고르기 줄(40 · 14) — 고르면 진한 테두리</summary>
        public static Tap Pick(string label, bool on, Action act, int? count = null, string mark = null, bool marked = false)
        {
            var row = Cols(9, Icon("AdmCheck", 14, on ? C.Ink : C.Muted).Do(i => i.Opacity = on ? 1 : .45), marked ? Avatar(label, mark, 24) : null, Txt(label, 14, on ? Look.W6 : Look.W5, on ? C.Ink : C.Soft).Star(), count != null ? Txt(count.ToString(), 12.5, Look.W5, C.Muted) : null);
            var b = new Border { Height = 40, CornerRadius = new CornerRadius(14), Background = C.Glass, BorderBrush = on ? C.Dark : C.Box, BorderThickness = new Thickness(on ? 1.5 : 1), Padding = new Thickness(on ? 13 : 13.5, 0, on ? 13 : 13.5, 0), Child = row };
            return new Tap(b, act, C.GlassOver).Do(t => { AutomationProperties.SetName(t, label); AutomationProperties.SetItemStatus(t, on ? "고름" : ""); });
        }
        /// <summary>글자 폭만큼만 차지하는 고르기 알약</summary>
        public static Tap Pill(string label, bool on, Action act, string tone = null)
        {
            var t = Tone.Of(tone);
            var b = new Border { Height = 28, CornerRadius = new CornerRadius(14), Background = on ? (tone == null ? C.On : t.Fill) : C.Fill, Padding = new Thickness(10, 0, 10, 0), Child = Txt(label, 12.5, Look.W6, on ? (tone == null ? C.Ink : t.Text) : C.Muted) };
            return new Tap(b, act, b.Background);
        }
        /// <summary>켜고 끄기</summary>
        public static Tap Switch(bool on, Action<bool> set)
        {
            var knob = new Border { Width = 18, Height = 18, CornerRadius = new CornerRadius(9), Background = Brushes.White, HorizontalAlignment = on ? HorizontalAlignment.Right : HorizontalAlignment.Left, Margin = new Thickness(3) };
            var b = new Border { Width = 40, Height = 24, CornerRadius = new CornerRadius(12), Background = on ? C.Dark : C.H(0xD5D5DC), Child = knob };
            return new Tap(b, () => set(!on), b.Background) { VerticalAlignment = VerticalAlignment.Center };
        }

        public static FrameworkElement Labeled(string label, UIElement e) => new VBox(6, Txt(label, 13, Look.W5, C.Muted), e);
        public static Grid Pair(UIElement a, UIElement b) => Cols(8, a.Star(), b?.Star() ?? Space());
        public static FrameworkElement Two(string title, string sub)
            => new VBox(2, Txt(title, 14, Look.W6), string.IsNullOrEmpty(sub) ? null : Txt(sub, 12.5, Look.W4, C.Muted)).Mid();
        public static FrameworkElement Bar(int v)
        {
            var g = new Grid { Height = 6, VerticalAlignment = VerticalAlignment.Center };
            v = Math.Max(0, Math.Min(100, v));
            g.Children.Add(new Border { Background = C.Press, CornerRadius = new CornerRadius(3) });
            var f = new Grid();
            f.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(v, GridUnitType.Star) }); f.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(100 - v, GridUnitType.Star) });
            if (v > 0) f.Children.Add(new Border { Background = C.Brand, CornerRadius = new CornerRadius(3) });
            g.Children.Add(f);
            return g;
        }
        public static FrameworkElement Info(string name, string value, Action link = null)
            => Cols(0, Txt(name, 13.5, Look.W4, C.Muted).W(92).Top().At(0, 1), (link != null ? Link(value, link, 14, C.BrandInk).Left() : Long(value, 14)).Star()).At(0, 3, 0, 3);
        public static FrameworkElement Section(string title, int? count, params UIElement[] kids)
        {
            var v = new VBox(10, Cols(6, Txt(title, 14, Look.W6), count != null ? Txt(count.ToString(), 13, Look.W5, C.Muted) : null, Space()));
            foreach (var k in kids) if (k != null) v.Children.Add(k);
            return new Border { BorderBrush = C.Line, BorderThickness = new Thickness(0, 1, 0, 0), Padding = new Thickness(0, 18, 0, 0), Margin = new Thickness(0, 4, 0, 0), Child = v };
        }

        // ─────────── 움직임 · 스크롤

        public static readonly IEasingFunction Ease = new QuinticEase { EasingMode = EasingMode.EaseOut };
        public static DoubleAnimation To(double v, double sec = .44, double? from = null, double delay = 0) => new DoubleAnimation { To = v, From = from, Duration = TimeSpan.FromSeconds(sec), EasingFunction = Ease, BeginTime = TimeSpan.FromSeconds(delay) };
        /// <summary>처음 뜰 때 아래에서 8 위로, 30ms 차례로</summary>
        public static T Rise<T>(this T e, int order) where T : FrameworkElement
        {
            if (order > 16 || !SystemParameters.ClientAreaAnimation) return e;
            var m = new TranslateTransform(0, 8); e.RenderTransform = m; e.Opacity = 0;
            e.BeginAnimation(UIElement.OpacityProperty, To(1, .34, 0, order * .03)); m.BeginAnimation(TranslateTransform.YProperty, To(0, .44, 8, order * .03));
            return e;
        }
        public static ScrollViewer Scroll(UIElement e, bool bar = true) => new ScrollViewer { Content = e, VerticalScrollBarVisibility = bar ? ScrollBarVisibility.Auto : ScrollBarVisibility.Hidden, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false, PanningMode = PanningMode.VerticalOnly };
        /// <summary>안쪽 글 칸이 휠을 먹지 않게 바깥으로 넘긴다</summary>
        public static void PassWheel(UIElement e) => e.PreviewMouseWheel += (s, a) =>
        {
            if (a.Handled) return;
            a.Handled = true;
            (VisualTreeHelper.GetParent((DependencyObject)s) as UIElement)?.RaiseEvent(new MouseWheelEventArgs(a.MouseDevice, a.Timestamp, a.Delta) { RoutedEvent = UIElement.MouseWheelEvent, Source = s });
        };
        public static void Open(string link)
        {
            var s = link.Contains("://") || link.StartsWith("tel:") || link.StartsWith("mailto:") ? link : "https://" + link;
            if (!Uri.TryCreate(s, UriKind.Absolute, out var u) || Array.IndexOf(new[] { "http", "https", "tel", "mailto" }, u.Scheme) < 0) return;
            try { Process.Start(new ProcessStartInfo(u.AbsoluteUri) { UseShellExecute = true }); } catch (Exception) { Shell.Now.Say("열 수 있는 프로그램이 없어요.", true); }
        }
        public static void Later(double sec, Action f) { var t = new DispatcherTimer { Interval = TimeSpan.FromSeconds(sec) }; t.Tick += (s, e) => { t.Stop(); f(); }; t.Start(); }
        public static bool Has(string all, string q) => all.IndexOf(q, StringComparison.CurrentCultureIgnoreCase) >= 0;
        /// <summary>글 칸에서 손을 뗀다 — 아무 데도 두지 않으면 창이 자판을 못 받으므로 바탕에 둔다</summary>
        public static void Blur() { if (Shell.Now?.Rest is UIElement r && r.IsVisible) Keyboard.Focus(r); else Keyboard.ClearFocus(); }
        public static T Up<T>(DependencyObject d) where T : class
        {
            while (d != null && !(d is T)) d = d is Visual ? VisualTreeHelper.GetParent(d) ?? LogicalTreeHelper.GetParent(d) : LogicalTreeHelper.GetParent(d);
            return d as T;
        }
    }

    /// <summary>모양은 안에서 정하는 누르는 것(키보드 Enter · Space 도 된다)</summary>
    class Tap : Button
    {
        static readonly ControlTemplate Bare = (ControlTemplate)XamlReader.Parse("<ControlTemplate TargetType='Button' xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation'><Border Background='Transparent'><ContentPresenter/></Border></ControlTemplate>");
        public TextBlock Label;
        public readonly Border Face;
        readonly Brush _rest;
        public Tap(Border face, Action act, Brush over)
        {
            Template = Bare; FocusVisualStyle = null; Cursor = Cursors.Hand; Content = Face = face; _rest = face.Background;
            MouseEnter += (s, e) => Face.Background = over;
            MouseLeave += (s, e) => Face.Background = _rest;
            Click += (s, e) => { e.Handled = true; act?.Invoke(); };
            GotKeyboardFocus += (s, e) => { if (InputManager.Current.MostRecentInputDevice is KeyboardDevice) Opacity = .7; };
            LostKeyboardFocus += (s, e) => { if (IsEnabled) Opacity = 1; };
            var z = new ScaleTransform(1, 1);
            if (face.RenderTransformOrigin.X > 0) { face.RenderTransform = z; }
            PreviewMouseLeftButtonDown += (s, e) => { z.ScaleX = z.ScaleY = .97; };
            PreviewMouseLeftButtonUp += (s, e) => { z.ScaleX = z.ScaleY = 1; };
            LostMouseCapture += (s, e) => { z.ScaleX = z.ScaleY = 1; };
        }
    }

    // ─────────── 메뉴

    sealed class Item
    {
        public string Title; public Brush Swatch; public bool On, Danger, Line; public List<Item> Kids; public Action Act;
        public Item(string title, Action act = null, bool on = false, bool danger = false, Brush swatch = null, List<Item> kids = null) { Title = title; Act = act; On = on; Danger = danger; Swatch = swatch; Kids = kids; }
        public static Item Bar => new Item("") { Line = true };
    }

    static class Menus
    {
        /// <summary>떠 있는 말풍선·메뉴 수 — 떠 있는 동안에는 화면을 갈아 끼우지 않는다</summary>
        public static int Up;
        static void Fill(ItemsControl m, IEnumerable<Item> items)
        {
            foreach (var i in items)
            {
                if (i == null) continue;
                if (i.Line) { m.Items.Add(new Separator()); continue; }
                var t = U.Txt(i.Title, 14, Look.W5, i.Danger ? C.Danger : C.Ink);
                var x = new MenuItem { IsChecked = i.On, Header = i.Swatch == null ? (object)t : U.Cols(8, new Border { Width = 14, Height = 14, CornerRadius = new CornerRadius(5), Background = i.Swatch, VerticalAlignment = VerticalAlignment.Center }, t) };
                AutomationProperties.SetName(x, i.Title);
                if (i.Kids != null) Fill(x, i.Kids); else x.Click += (s, e) => { e.Handled = true; i.Act?.Invoke(); };
                m.Items.Add(x);
            }
        }
        static ContextMenu Build(IEnumerable<Item> items)
        {
            var m = new ContextMenu { FontFamily = Look.Font };
            Fill(m, items);
            m.Opened += (s, e) => Up++; m.Closed += (s, e) => { Up = Math.Max(0, Up - 1); Shell.Now?.Page?.Settle(); };
            return m;
        }
        public static void Pop(FrameworkElement under, IEnumerable<Item> items)
        {
            var m = Build(items);
            m.PlacementTarget = under; m.Placement = PlacementMode.Bottom; m.HorizontalOffset = -12; m.VerticalOffset = -1; m.MinWidth = under.ActualWidth + 24;
            m.IsOpen = true;
        }
        /// <summary>오른쪽 누르기</summary>
        public static T Menu<T>(this T e, Func<IEnumerable<Item>> items) where T : FrameworkElement
        {
            e.MouseRightButtonUp += (s, a) => { a.Handled = true; var m = Build(items()); m.PlacementTarget = e; m.Placement = PlacementMode.MousePoint; m.HorizontalOffset = -8; m.IsOpen = true; };
            return e;
        }

        /// <summary>말풍선</summary>
        public static Popup Bubble(FrameworkElement under, UIElement content)
        {
            var face = new Border { CornerRadius = new CornerRadius(18), Background = C.Sheet, BorderBrush = C.Box, BorderThickness = new Thickness(1), Padding = new Thickness(14), Child = content };
            var shade = new Border { CornerRadius = new CornerRadius(18), Background = C.Sheet, Effect = new DropShadowEffect { BlurRadius = 24, ShadowDepth = 6, Direction = 270, Opacity = .14, Color = C.Hue(0x14183C) } };
            var g = U.Layers(shade, face); g.Margin = new Thickness(14, 6, 14, 20);
            var p = new Popup { PlacementTarget = under, Placement = PlacementMode.Bottom, HorizontalOffset = -14, AllowsTransparency = true, StaysOpen = false, PopupAnimation = PopupAnimation.Fade, Child = g };
            TextElement.SetFontFamily(g, Look.Font);
            p.Opened += (s, e) => Up++; p.Closed += (s, e) => { Up = Math.Max(0, Up - 1); Shell.Now?.Page?.Settle(); };
            g.PreviewKeyDown += (s, e) => { if (e.Key == Key.Escape) { p.IsOpen = false; e.Handled = true; } };
            p.IsOpen = true;
            return p;
        }
    }

    // ─────────── 입력 칸

    /// <summary>글 치는 칸. Save 를 주면 멈출 때 · 나갈 때 저절로 저장한다</summary>
    sealed class Field : Grid
    {
        static readonly ControlTemplate Bare = (ControlTemplate)XamlReader.Parse("<ControlTemplate TargetType='TextBox' xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'><ScrollViewer x:Name='PART_ContentHost' Focusable='False' Background='Transparent' VerticalAlignment='{TemplateBinding VerticalContentAlignment}'/></ControlTemplate>");
        public readonly TextBox Box;
        public Action<string> Save, Changed;
        public Action Submit;
        readonly TextBlock _hint;
        readonly Border _ring, _face;
        readonly bool _number;
        string _saved;
        readonly DispatcherTimer _wait = new DispatcherTimer();

        public const string QuickMark = "quick";
        /// <summary>넣고 비우는 칸 — 비어 있으면 커서가 있어도 화면을 다시 그린다</summary>
        public Field Quick() { Box.Uid = QuickMark; return this; }

        public Field(string text = "", string hint = "", bool multi = false, double height = 44, bool bare = false, bool mono = false, bool right = false, bool number = false, double size = 14, FontWeight? weight = null, string icon = null)
        {
            _number = number;
            _saved = text ?? "";
            var r = new CornerRadius(bare ? 8 : 14);
            _face = new Border { CornerRadius = r, Background = bare ? C.None : C.Glass, BorderBrush = C.Box, BorderThickness = new Thickness(bare ? 0 : 1) };
            _ring = new Border { CornerRadius = r, BorderBrush = C.Dark, BorderThickness = new Thickness(1.5), Opacity = 0, IsHitTestVisible = false };
            double side = bare ? 4 : 12;
            var pad = new Thickness(side + (icon != null ? 24 : 0), multi ? 11 : 0, side, multi ? 11 : 0);
            Box = new TextBox
            {
                Template = Bare, Text = Shown(_saved), FontFamily = mono ? Look.Mono : Look.Font, FontSize = size, FontWeight = weight ?? (multi ? Look.W4 : Look.W5), Foreground = C.Ink, CaretBrush = C.Ink, Background = C.None, BorderThickness = new Thickness(0), SelectionBrush = C.Brand, SelectionOpacity = .25,
                Margin = pad, TextAlignment = right ? TextAlignment.Right : TextAlignment.Left, VerticalContentAlignment = multi ? VerticalAlignment.Top : VerticalAlignment.Center, AcceptsReturn = multi, TextWrapping = multi ? TextWrapping.Wrap : TextWrapping.NoWrap,
                VerticalScrollBarVisibility = multi ? ScrollBarVisibility.Disabled : ScrollBarVisibility.Hidden, HorizontalScrollBarVisibility = multi ? ScrollBarVisibility.Disabled : ScrollBarVisibility.Hidden, FocusVisualStyle = null,
            };
            if (multi) { Box.SetValue(TextBlock.LineHeightProperty, size * 1.6); MinHeight = height; } else Height = height;
            if (multi || bare) U.PassWheel(Box);
            _hint = new TextBlock { Text = hint, FontSize = size, FontWeight = Box.FontWeight, Foreground = C.Faint, Margin = new Thickness(pad.Left + 2, pad.Top, pad.Right, pad.Bottom), IsHitTestVisible = false, VerticalAlignment = multi ? VerticalAlignment.Top : VerticalAlignment.Center, TextAlignment = Box.TextAlignment, TextTrimming = TextTrimming.CharacterEllipsis };
            if (hint.Length > 0) AutomationProperties.SetName(Box, hint);
            Children.Add(_face);
            if (icon != null) Children.Add(U.Icon(icon, 15, C.Muted).Left().At(14));
            Children.Add(_hint); Children.Add(Box); Children.Add(_ring);
            Cursor = Cursors.IBeam;
            Background = C.None;
            _saved = Value;
            void Hint() => _hint.Visibility = Box.Text.Length == 0 ? Visibility.Visible : Visibility.Collapsed;
            Hint();
            MouseLeftButtonDown += (s, e) => { if (!Box.IsKeyboardFocused) { Box.Focus(); e.Handled = true; } };
            if (bare) { MouseEnter += (s, e) => _face.Background = C.Hover; MouseLeave += (s, e) => { if (!Box.IsKeyboardFocused) _face.Background = C.None; }; }
            Box.GotKeyboardFocus += (s, e) => { _ring.BeginAnimation(OpacityProperty, U.To(1, .14)); if (_number) { Box.Text = Clean == "0" ? "" : Clean; Box.SelectAll(); } };
            Box.LostKeyboardFocus += (s, e) => { _ring.BeginAnimation(OpacityProperty, U.To(0, .14)); if (bare) _face.Background = C.None; Flush(); if (_number) Box.Text = Shown(Clean); };
            Box.TextChanged += (s, e) =>
            {
                Hint();
                if (!Box.IsKeyboardFocused) return;
                Changed?.Invoke(Value);
                if (Save == null) return;
                _wait.Stop(); _wait.Interval = TimeSpan.FromMilliseconds(multi ? 800 : 700); _wait.Start();
            };
            _wait.Tick += (s, e) => { if (Menus.Up == 0) Flush(); };
            if (!multi) Box.KeyDown += (s, e) => { if (e.Key != Key.Enter) return; e.Handled = true; Flush(); if (Submit != null) Submit(); else if (Save != null) U.Blur(); };
            Unloaded += (s, e) => Flush();
        }
        string Clean => _number ? new string(Box.Text.Where(char.IsDigit).Take(12).ToArray()) : Box.Text.Trim();
        string Shown(string v) => _number ? (long.TryParse(v, out var n) ? (n == 0 ? "" : n.ToString("#,0")) : "") : v;
        public string Value { get => _number ? (Clean.Length == 0 ? "0" : Clean) : Box.AcceptsReturn ? Box.Text.Replace("\r\n", "\n") : Clean; set { Box.Text = Shown(value ?? ""); _saved = Value; } }
        public bool Typing => Box.IsKeyboardFocused;
        public void Flush()
        {
            _wait.Stop();
            if (Save == null || Value == _saved || (_number && long.TryParse(_saved, out var o) && o.ToString() == Value)) return;
            _saved = Value;
            Save(Value);
        }
        /// <summary>밖에서 바뀐 값 — 치고 있지 않을 때만 따라간다</summary>
        public void Follow(string v) { if (!Typing && v != Value) Value = v; }
        public Field Auto(Action<string> save) { Save = save; return this; }
        public Field On(Action<string> f) { Changed = f; return this; }
        public Field Enter(Action f) { Submit = f; return this; }
    }

    /// <summary>비밀번호 치는 칸(로그인 화면만)</summary>
    sealed class Secret : Grid
    {
        static readonly ControlTemplate Bare = (ControlTemplate)XamlReader.Parse("<ControlTemplate TargetType='PasswordBox' xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'><ScrollViewer x:Name='PART_ContentHost' Focusable='False' VerticalAlignment='Center'/></ControlTemplate>");
        public readonly PasswordBox Box;
        public Secret(string hint, Action submit)
        {
            Height = 44; Background = C.None; Cursor = Cursors.IBeam;
            Box = new PasswordBox { Template = Bare, FontSize = 14, Foreground = C.Ink, CaretBrush = C.Ink, Background = C.None, BorderThickness = new Thickness(0), Margin = new Thickness(12, 0, 12, 0), FocusVisualStyle = null, SelectionBrush = C.Brand };
            AutomationProperties.SetName(Box, hint);
            var h = U.Txt(hint, 14, Look.W5, C.Faint).At(14); h.IsHitTestVisible = false;
            var ring = new Border { CornerRadius = new CornerRadius(14), BorderBrush = C.Dark, BorderThickness = new Thickness(1.5), Opacity = 0, IsHitTestVisible = false };
            Children.Add(new Border { CornerRadius = new CornerRadius(14), Background = C.Glass, BorderBrush = C.Box, BorderThickness = new Thickness(1) }); Children.Add(h); Children.Add(Box); Children.Add(ring);
            Box.PasswordChanged += (s, e) => h.Visibility = Box.Password.Length == 0 ? Visibility.Visible : Visibility.Collapsed;
            Box.GotKeyboardFocus += (s, e) => ring.Opacity = 1; Box.LostKeyboardFocus += (s, e) => ring.Opacity = 0;
            Box.KeyDown += (s, e) => { if (e.Key == Key.Enter) { e.Handled = true; submit(); } };
            MouseLeftButtonDown += (s, e) => { Box.Focus(); e.Handled = true; };
        }
    }

    static class Boxes
    {
        static Tap Face(UIElement inner, Action act, double height, double left = 14)
        {
            var b = new Border { Height = height, CornerRadius = new CornerRadius(14), Background = C.Glass, BorderBrush = C.Box, BorderThickness = new Thickness(1), Padding = new Thickness(left - 1, 0, 8, 0), Child = inner };
            return new Tap(b, act, C.GlassOver);
        }

        /// <summary>고르는 칸</summary>
        public static Tap Select(IEnumerable<(string key, string label)> options, string current, Action<string> pick, double height = 44)
        {
            var all = options.ToList();
            var now = current;
            var t = U.Txt(all.FirstOrDefault(o => o.key == now).label ?? "선택");
            Tap b = null;
            b = Face(U.Cols(6, t.Star(), U.Icon("AdmArrowDown", 17, C.Muted)), () => Menus.Pop(b, all.Select(o => new Item(o.label, () => { if (o.key == now) return; now = o.key; t.Text = o.label; pick(o.key); }, o.key == now))), height);
            return b;
        }

        /// <summary>날짜 칸 — 누르면 달력</summary>
        public static FrameworkElement Date(string value, Action<string> pick, string hint = "날짜", bool clear = true, Func<string> from = null, bool brief = false)
        {
            var now = value;
            var t = U.Txt("");
            Action wipe = null;
            var x = U.IconBtn("AdmX", "지우기", () => wipe(), 11, 22);
            void Show() { t.Text = now == null ? hint : brief ? Day.Short(now) : Day.Long(now); t.Foreground = now == null ? C.Faint : C.Ink; x.Visibility = clear && now != null ? Visibility.Visible : Visibility.Collapsed; }
            Tap b = null;
            b = Face(U.Cols(2, t.Star(), x), () =>
            {
                Popup p = null; var body = new ContentControl();
                p = Menus.Bubble(b, body);
                body.Content = Calendar(now ?? from?.Invoke() ?? Day.Today, from?.Invoke(), d => { p.IsOpen = false; if (d == now) return; now = d; Show(); pick(d); });
            }, 44);
            wipe = () => { now = null; Show(); pick(null); };
            Show();
            return b;
        }

        public static UIElement Calendar(string value, string from, Action<string> pick)
        {
            var ym = Day.Ym(value);
            var host = new ContentControl();
            void Draw()
            {
                var g = Day.Grid(ym);
                var grid = new UniformGrid { Columns = 7 };
                for (var i = 0; i < 7; i++) grid.Children.Add(new Border { Width = 32, Height = 20, Child = U.Txt(Day.Names[i], 11, Look.W5, i == 0 ? C.Red : i == 6 ? C.Sat : C.Muted).Mid2() });
                for (var i = 0; i < g.weeks * 7; i++)
                {
                    var d = Day.Add(g.start, i);
                    bool on = d == value, off = from != null && Day.Before(d, from);
                    var f = new Border { Width = 30, Height = 30, Margin = new Thickness(1), CornerRadius = new CornerRadius(15), Background = on ? C.On : C.None, BorderBrush = C.Dark, BorderThickness = new Thickness(on ? 1.5 : 0), Child = U.Txt(Day.Num(d).ToString(), 13, on ? Look.W6 : Look.W4, on ? C.Ink : off || !d.StartsWith(ym) ? C.H(0x85858F, .5) : d == Day.Today ? C.BrandInk : C.Ink).Mid2() };
                    grid.Children.Add(new Tap(f, () => pick(d), C.Hover) { IsEnabled = !off });
                }
                host.Content = new VBox(8, U.Cols(2, U.Txt(Day.YmTitle(ym), 14, Look.W6).Star(), U.IconBtn("WebBack", "지난달", () => { ym = Day.Shift(ym, -1); Draw(); }, 16, 26), U.IconBtn("AdmChevron", "다음 달", () => { ym = Day.Shift(ym, 1); Draw(); }, 16, 26)), grid) { Width = 224 };
            }
            Draw();
            return host;
        }

        /// <summary>시간 칸 'HH:mm'</summary>
        public static FrameworkElement Time(string value, Action<string> pick)
        {
            var now = value;
            var t = U.Txt("");
            Action wipe = null;
            var x = U.IconBtn("AdmX", "지우기", () => wipe(), 11, 22);
            void Show() { t.Text = now ?? "없음"; t.Foreground = now == null ? C.Faint : C.Ink; x.Visibility = now != null ? Visibility.Visible : Visibility.Collapsed; }
            Tap b = null;
            b = Face(U.Cols(2, t.Star(), x), () =>
            {
                Popup p = null; var body = new ContentControl();
                void Draw()
                {
                    var q = (now ?? "10:00").Split(':'); int h = int.Parse(q[0]), m = int.Parse(q[1]);
                    UIElement Set(IEnumerable<int> all, int cols, int on, Func<int, string> label, Action<int> tap)
                    {
                        var u = new UniformGrid { Columns = cols, VerticalAlignment = VerticalAlignment.Top };
                        foreach (var n in all) u.Children.Add(new Tap(new Border { Width = 44, Height = 28, Margin = new Thickness(2), CornerRadius = new CornerRadius(14), Background = C.Fill, BorderBrush = C.Dark, BorderThickness = new Thickness(n == on ? 1.5 : 0), Child = U.Txt(label(n), 12, n == on ? Look.W6 : Look.W4, n == on ? C.Ink : C.Soft).Mid2() }, () => tap(n), C.Press));
                        return u;
                    }
                    body.Content = U.Cols(12, Set(Enumerable.Range(0, 24), 6, h, n => n + "시", n => { now = $"{n:00}:{m:00}"; Show(); pick(now); Draw(); }), new Border { Width = 1, Background = C.Line },
                        Set(Enumerable.Range(0, 12).Select(n => n * 5), 3, m, n => $"{n:00}분", n => { now = $"{h:00}:{n:00}"; Show(); pick(now); p.IsOpen = false; }));
                }
                p = Menus.Bubble(b, body);
                Draw();
            }, 44);
            wipe = () => { now = null; Show(); pick(null); };
            Show();
            return b;
        }

        /// <summary>진척도 막대(5씩) — 손을 떼면 저장</summary>
        public static FrameworkElement Slide(int value, Action<int> save)
        {
            var now = value;
            var label = U.Txt(value + "%", 14, Look.W6).Do(t => t.TextAlignment = TextAlignment.Right).W(44);
            var g = new Grid { Height = 28, Background = C.None, Cursor = Cursors.Hand, Focusable = true, FocusVisualStyle = null };
            var fill = new Border { Height = 6, CornerRadius = new CornerRadius(3), Background = C.Brand, HorizontalAlignment = HorizontalAlignment.Left };
            var knob = new Border { Width = 20, Height = 20, CornerRadius = new CornerRadius(10), Background = Brushes.White, BorderBrush = C.H(0xD5D5DC), BorderThickness = new Thickness(1), HorizontalAlignment = HorizontalAlignment.Left };
            g.Children.Add(new Border { Height = 6, CornerRadius = new CornerRadius(3), Background = C.Press }); g.Children.Add(fill); g.Children.Add(knob);
            void Put() { var w = Math.Max(0, g.ActualWidth - 20); knob.Margin = new Thickness(w * now / 100, 0, 0, 0); fill.Width = w * now / 100 + 10; label.Text = now + "%"; }
            void At(MouseEventArgs e) { now = Math.Max(0, Math.Min(100, (int)Math.Round((e.GetPosition(g).X - 10) / Math.Max(1, g.ActualWidth - 20) * 20) * 5)); Put(); }
            var sent = value;
            void Done() { if (now != sent) { sent = now; save(now); } }
            g.SizeChanged += (s, e) => Put();
            g.MouseLeftButtonDown += (s, e) => { g.Focus(); g.CaptureMouse(); At(e); e.Handled = true; };
            g.MouseMove += (s, e) => { if (g.IsMouseCaptured) At(e); };
            g.MouseLeftButtonUp += (s, e) => { if (g.IsMouseCaptured) { g.ReleaseMouseCapture(); Done(); } };
            g.KeyDown += (s, e) => { var d = e.Key == Key.Right || e.Key == Key.Up ? 5 : e.Key == Key.Left || e.Key == Key.Down ? -5 : 0; if (d == 0) return; e.Handled = true; now = Math.Max(0, Math.Min(100, now + d)); Put(); Done(); };
            return U.Cols(12, g.Star(), label);
        }
    }

    // ─────────── 표

    sealed class Col
    {
        public string Name; public double Px, Part; public int Rank; public bool End; public UIElement Head;
        /// <summary>px = 고정, part = 비율, 둘 다 0 = 나머지. rank 4 · 3 · 2 차례로 좁으면 숨는다</summary>
        public Col(string name, double px = 0, double part = 0, int rank = 1, bool end = false, UIElement head = null) { Name = name; Px = px; Part = part; Rank = rank; End = end; Head = head; }
    }

    sealed class Table : VBox
    {
        readonly Col[] _cols;
        readonly List<Grid> _rows = new List<Grid>();
        readonly Dictionary<string, Border> _faces = new Dictionary<string, Border>();
        double _room = 900;
        string _on;
        public Table(params Col[] cols)
        {
            _cols = cols;
            Children.Add(U.Under(Line(cols.Select(c => c.Head ?? U.Txt(c.Name, 12.5, Look.W5, C.Muted)).ToArray()), 40));
            SizeChanged += (s, e) => { if (Math.Abs(e.NewSize.Width - _room) < .5) return; _room = e.NewSize.Width; foreach (var r in _rows) Fit(r); };
        }
        bool Shown(Col c) => c.Rank == 1 || _room > (c.Rank == 2 ? 540 : c.Rank == 3 ? 700 : 880);
        Grid Line(UIElement[] cells)
        {
            var g = new Grid();
            for (var i = 0; i < _cols.Length; i++)
            {
                g.ColumnDefinitions.Add(new ColumnDefinition());
                var b = new Border { Child = cells[i], Padding = new Thickness(10, 0, 10, 0) };
                if (_cols[i].End) { if (cells[i] is FrameworkElement f) f.HorizontalAlignment = HorizontalAlignment.Right; }
                Grid.SetColumn(b, i); g.Children.Add(b);
            }
            _rows.Add(g); Fit(g);
            return g;
        }
        void Fit(Grid g)
        {
            for (var i = 0; i < _cols.Length; i++)
            {
                var c = _cols[i]; var on = Shown(c);
                g.ColumnDefinitions[i].Width = !on ? new GridLength(0) : c.Px > 0 ? new GridLength(c.Px) : c.Part > 0 ? new GridLength(Math.Max(60, _room * c.Part)) : new GridLength(1, GridUnitType.Star);
                g.Children[i].Visibility = on ? Visibility.Visible : Visibility.Collapsed;
            }
        }
        public Border Add(string key, Action act, Func<IEnumerable<Item>> menu, params UIElement[] cells) => Add(key, act, menu, false, 62, cells);
        public Border Add(string key, Action act, Func<IEnumerable<Item>> menu, bool fresh, double height, params UIElement[] cells)
        {
            var face = new Border { CornerRadius = new CornerRadius(12), Margin = new Thickness(-8, 0, -8, 0), Background = fresh ? C.BrandSoft : C.None };
            var row = new Border { Height = height, Background = C.None, Child = U.Layers(face, U.Under(Line(cells))) };
            if (key != null) _faces[key] = face; if (fresh) _marked.Add(face);
            row.MouseEnter += (s, e) => { if (_on != key || key == null) face.Background = C.Hover; };
            row.MouseLeave += (s, e) => face.Background = _on == key && key != null ? C.On : Rest(face);
            if (act != null) { row.Cursor = Cursors.Hand; row.MouseLeftButtonUp += (s, e) => { if (!e.Handled) act(); }; }
            if (menu != null) row.Menu(menu);
            Children.Add(row.Rise(_rows.Count - 2 < 17 && Fresh ? _rows.Count - 2 : 99));
            return row;
        }
        /// <summary>처음 뜨는 표인가(차례로 나타나는 움직임)</summary>
        public bool Fresh;
        readonly HashSet<Border> _marked = new HashSet<Border>();
        Brush Rest(Border f) => _marked.Contains(f) ? C.BrandSoft : C.None;
        public void Select(string key) { _on = key; foreach (var f in _faces) f.Value.Background = f.Key == key ? C.On : Rest(f.Value); }
    }
}
