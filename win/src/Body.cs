using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;

namespace JaicyDesk
{
    /// <summary>일정 본문 HTML ↔ 서식 있는 글. 서버 sanitize 가 남기는 태그만 쓴다(p br strong em u s span a ul ol li h2 h3 blockquote code img)</summary>
    static class Html
    {
        static readonly Regex Token = new Regex("<[^>]*>|[^<]+", RegexOptions.Compiled), Tag = new Regex(@"^<\s*(/?)\s*([a-zA-Z0-9]+)([^>]*)>", RegexOptions.Compiled);
        static string Attr(string n, string s) { var m = Regex.Match(s, "\\b" + n + "\\s*=\\s*(\"([^\"]*)\"|'([^']*)')", RegexOptions.IgnoreCase); return !m.Success ? null : WebUtility.HtmlDecode(m.Groups[2].Success ? m.Groups[2].Value : m.Groups[3].Value); }

        sealed class Fmt { public bool B, I, U, S, Code; public string Color, Back, Link; public Fmt Copy() => (Fmt)MemberwiseClone(); }

        static Brush Css(string s)
        {
            try
            {
                s = s.Trim();
                var m = Regex.Match(s, @"^rgb\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)");
                var c = m.Success ? Color.FromRgb((byte)Math.Min(255, int.Parse(m.Groups[1].Value)), (byte)Math.Min(255, int.Parse(m.Groups[2].Value)), (byte)Math.Min(255, int.Parse(m.Groups[3].Value))) : (Color)ColorConverter.ConvertFromString(s.Length == 4 && s[0] == '#' ? "#" + s[1] + s[1] + s[2] + s[2] + s[3] + s[3] : s);
                return new SolidColorBrush(c);
            }
            catch (Exception) { return null; }
        }
        static string Hex(Brush b) => b is SolidColorBrush s ? $"#{s.Color.R:x2}{s.Color.G:x2}{s.Color.B:x2}" : null;

        public static Paragraph Para(string kind)
        {
            var p = new Paragraph { Margin = new Thickness(0, 0, 0, 3), Tag = kind };
            if (kind == "h2") { p.FontSize = 20; p.FontWeight = Look.W7; p.Margin = new Thickness(0, 6, 0, 4); }
            if (kind == "h3") { p.FontSize = 17; p.FontWeight = Look.W6; p.Margin = new Thickness(0, 5, 0, 3); }
            if (kind == "blockquote") { p.BorderBrush = C.Box; p.BorderThickness = new Thickness(3, 0, 0, 0); p.Padding = new Thickness(11, 0, 0, 0); p.Foreground = C.Soft; }
            return p;
        }
        public static BlockUIContainer Shot(string url) => new BlockUIContainer(U.Photo(url, 12).Do(b => { b.Tag = url; b.Height = 260; b.Margin = new Thickness(0, 4, 0, 8); }));

        public static void Decode(string html, FlowDocument doc)
        {
            doc.Blocks.Clear();
            Paragraph p = null; string kind = null;
            var lists = new Stack<List>(); var stack = new List<(string tag, Fmt before, string kind)>(); var f = new Fmt();
            void Add(Block b) { if (lists.Count > 0) { var l = lists.Peek(); if (l.ListItems.Count == 0) l.ListItems.Add(new ListItem()); l.ListItems.LastListItem.Blocks.Add(b); } else doc.Blocks.Add(b); }
            Paragraph Now() { if (p == null) { p = Para(kind); Add(p); } return p; }
            void Text(string s)
            {
                var r = new Run(s) { FontWeight = f.B ? Look.W7 : Now().FontWeight };
                if (f.I) r.FontStyle = FontStyles.Italic;
                var d = new TextDecorationCollection(); if (f.U) d.Add(TextDecorations.Underline); if (f.S) d.Add(TextDecorations.Strikethrough); if (d.Count > 0) r.TextDecorations = d;
                if (f.Color != null && Css(f.Color) is SolidColorBrush b && !(b.Color.R < 90 && b.Color.G < 90 && b.Color.B < 90)) r.Foreground = b;
                if (f.Back != null && Css(f.Back) is Brush k) r.Background = k;
                if (f.Code) { r.FontFamily = Look.Mono; r.Background = C.Fill; }
                if (f.Link != null && Uri.TryCreate(f.Link, UriKind.Absolute, out var u)) { r.Foreground = C.BrandInk; Now().Inlines.Add(new Hyperlink(r) { NavigateUri = u, Foreground = C.BrandInk }); }
                else Now().Inlines.Add(r);
            }
            foreach (Match t in Token.Matches(html ?? ""))
            {
                if (t.Value[0] != '<') { var s = Regex.Replace(t.Value, @"[ \t\r\n]+", " "); if (s == " " && (p == null || p.Inlines.Count == 0)) continue; Text(WebUtility.HtmlDecode(s)); continue; }
                var m = Tag.Match(t.Value); if (!m.Success) continue;
                var close = m.Groups[1].Value == "/"; var tag = m.Groups[2].Value.ToLowerInvariant(); var at = m.Groups[3].Value;
                if (tag == "br") { if (p != null && p.Inlines.Count > 0 || p == null) Now().Inlines.Add(new LineBreak()); continue; }
                if (tag == "img") { var src = Attr("src", at); if (src != null) { p = null; Add(Shot(src)); } continue; }
                var block = tag == "p" || tag == "div" || tag == "h2" || tag == "h3" || tag == "blockquote" || tag == "li" || tag == "ul" || tag == "ol";
                if (close)
                {
                    var i = stack.FindLastIndex(x => x.tag == tag);
                    if (i >= 0) { f = stack[i].before; kind = stack[i].kind; stack.RemoveRange(i, stack.Count - i); }
                    if (tag == "ul" || tag == "ol") { if (lists.Count > 0) lists.Pop(); }
                    // 마지막 줄바꿈 하나는 줄을 세우려고 넣은 것(<p><br></p>)
                    if (block) { if (p != null && p.Inlines.LastInline is LineBreak lb) p.Inlines.Remove(lb); p = null; }
                    continue;
                }
                stack.Add((tag, f, kind)); f = f.Copy();
                if (block) p = null;
                switch (tag)
                {
                    case "ul": case "ol": { var l = new List { MarkerStyle = tag == "ul" ? TextMarkerStyle.Disc : TextMarkerStyle.Decimal, Margin = new Thickness(0, 0, 0, 4), Padding = new Thickness(22, 0, 0, 0) }; Add(l); lists.Push(l); break; }
                    case "li": if (lists.Count > 0) lists.Peek().ListItems.Add(new ListItem()); Now(); break;
                    case "p": case "div": if (tag == "p") Now(); break;
                    case "h2": case "h3": case "blockquote": kind = tag; if (tag != "blockquote") Now(); break;
                    case "b": case "strong": f.B = true; break;
                    case "i": case "em": f.I = true; break;
                    case "u": f.U = true; break;
                    case "s": f.S = true; break;
                    case "code": f.Code = true; break;
                    case "a": f.Link = Attr("href", at); break;
                }
                var css = Attr("style", at);
                if (css != null) foreach (var d in css.Split(';'))
                {
                    var kv = d.Split(new[] { ':' }, 2); if (kv.Length < 2) continue; var v = kv[1].Trim();
                    switch (kv[0].Trim().ToLowerInvariant())
                    {
                        case "color": f.Color = v; break;
                        case "background-color": f.Back = v; break;
                        case "font-weight": f.B = v == "bold" || (int.TryParse(v, out var w) && w >= 600); break;
                        case "text-decoration": if (v == "underline") f.U = true; if (v == "line-through") f.S = true; break;
                    }
                }
            }
            if (doc.Blocks.Count == 0) doc.Blocks.Add(Para(null));
        }

        public static string Encode(FlowDocument doc)
        {
            var b = new StringBuilder(); string open = null;
            void Group(string t) { if (t == open) return; if (open != null) b.Append("</" + open + ">"); if (t != null) b.Append("<" + t + ">"); open = t; }
            void Items(List l) { foreach (var i in l.ListItems) foreach (var x in i.Blocks) { if (x is List n) Items(n); else if (x is Paragraph q) b.Append("<li>" + Line(q) + "</li>"); else if (x is BlockUIContainer c) b.Append("<li>" + Img(c) + "</li>"); } }
            void Walk(IEnumerable<Block> all)
            {
                foreach (var x in all)
                {
                    if (x is Section s) { Walk(s.Blocks); continue; }
                    if (x is List l) { Group(l.MarkerStyle == TextMarkerStyle.Decimal ? "ol" : "ul"); Items(l); Group(null); continue; }
                    if (x is BlockUIContainer c) { Group(null); b.Append(Img(c)); continue; }
                    if (!(x is Paragraph p)) continue;
                    var kind = p.Tag as string ?? (p.FontSize > 18.5 ? "h2" : p.FontSize > 15.5 ? "h3" : p.BorderThickness.Left > 2 ? "blockquote" : "p");
                    Group(kind == "blockquote" ? kind : null);
                    var t = kind == "h2" || kind == "h3" ? kind : "p"; var inner = Line(p);
                    b.Append("<" + t + ">" + inner + "</" + t + ">");
                }
            }
            Walk(doc.Blocks); Group(null);
            var h = b.ToString();
            return h.Contains("<img") || Regex.Replace(h, "<[^>]*>", "").Trim().Length > 0 ? h : "";
        }
        static string Img(BlockUIContainer c) => c.Child is FrameworkElement e && e.Tag is string u ? "<img src=\"" + WebUtility.HtmlEncode(u) + "\">" : "";
        static string Line(Paragraph p) { var b = new StringBuilder(); Inlines(p.Inlines, b, false, false, p); return b.Length == 0 ? "<br>" : b.ToString(); }
        static void Inlines(InlineCollection all, StringBuilder b, bool u, bool s, Paragraph p)
        {
            foreach (var i in all)
            {
                bool uu = u, ss = s;
                if (i.TextDecorations != null && !(i is Hyperlink)) foreach (var d in i.TextDecorations) { if (d.Location == TextDecorationLocation.Underline) uu = true; if (d.Location == TextDecorationLocation.Strikethrough) ss = true; }
                if (i is LineBreak) b.Append("<br>");
                else if (i is Hyperlink h && h.NavigateUri != null) { b.Append("<a href=\"" + WebUtility.HtmlEncode(h.NavigateUri.OriginalString) + "\">"); Inlines(h.Inlines, b, uu, ss, p); b.Append("</a>"); }
                else if (i is Span g) Inlines(g.Inlines, b, uu, ss, p);
                else if (i is Run r && r.Text.Length > 0)
                {
                    var t = WebUtility.HtmlEncode(r.Text); var head = p.FontSize > 15.5;
                    var code = r.FontFamily.Source.StartsWith("Consolas");
                    if (code) t = "<code>" + t + "</code>";
                    if (ss) t = "<s>" + t + "</s>"; if (uu) t = "<u>" + t + "</u>"; if (r.FontStyle == FontStyles.Italic) t = "<em>" + t + "</em>";
                    if (!head && r.FontWeight.ToOpenTypeWeight() >= 600) t = "<strong>" + t + "</strong>";
                    var css = new List<string>();
                    if (!(r.Parent is Hyperlink) && Hex(r.Foreground) is string c && c != Hex(C.Ink) && c != Hex(C.Soft)) css.Add("color: " + c);
                    if (!code && r.Background is SolidColorBrush k && k.Color.A > 0) css.Add("background-color: " + Hex(k));
                    b.Append(css.Count > 0 ? "<span style=\"" + string.Join("; ", css) + "\">" + t + "</span>" : t);
                }
            }
        }
    }

    /// <summary>본문 쓰는 칸 + 서식 단추</summary>
    sealed class Editor : VBox
    {
        public readonly RichTextBox Box;
        bool _loading;
        public Editor(string html, Action<string> save) : base(12)
        {
            var doc = new FlowDocument { FontFamily = Look.Font, FontSize = 14, LineHeight = 23, PagePadding = new Thickness(0), Foreground = C.Ink };
            Box = new RichTextBox(doc) { BorderThickness = new Thickness(0), Background = C.None, CaretBrush = C.Ink, FontFamily = Look.Font, FontSize = 14, Foreground = C.Ink, MinHeight = 220, IsDocumentEnabled = true, VerticalScrollBarVisibility = ScrollBarVisibility.Disabled, Padding = new Thickness(0), FocusVisualStyle = null, SelectionBrush = C.Brand, SelectionOpacity = .25, AcceptsTab = false };
            Box.Template = (ControlTemplate)System.Windows.Markup.XamlReader.Parse("<ControlTemplate TargetType='RichTextBox' xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'><ScrollViewer x:Name='PART_ContentHost' Focusable='False' VerticalScrollBarVisibility='Disabled'/></ControlTemplate>");
            Load(html);
            U.PassWheel(Box);
            var wait = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromSeconds(1) }; var dirty = false;
            void Flush() { wait.Stop(); if (!dirty) return; dirty = false; save(Html.Encode(Box.Document)); }
            Box.TextChanged += (s, e) => { if (_loading) return; dirty = true; wait.Stop(); wait.Start(); };
            wait.Tick += (s, e) => Flush();
            Box.LostKeyboardFocus += (s, e) => Flush(); Box.Unloaded += (s, e) => Flush();
            Box.AddHandler(Hyperlink.RequestNavigateEvent, new System.Windows.Navigation.RequestNavigateEventHandler((s, e) => { U.Open(e.Uri.AbsoluteUri); e.Handled = true; }));
            // 붙여 넣기는 글만(다른 곳의 글꼴·색이 섞이지 않게), 그림은 올려서
            DataObject.AddPastingHandler(Box, (s, e) =>
            {
                if (e.SourceDataObject.GetDataPresent(DataFormats.UnicodeText)) { e.FormatToApply = DataFormats.UnicodeText; return; }
                e.CancelCommand();
                if (Clipboard.ContainsImage() && Clipboard.GetImage() is System.Windows.Media.Imaging.BitmapSource i) Insert(i);
            });
            Tap One(string t, string help, Action act, Action<TextBlock> look = null) { var x = U.Txt(t, 14, Look.W5, C.Soft).Mid2(); look?.Invoke(x); return new Tap(new Border { Width = 32, Height = 30, CornerRadius = new CornerRadius(9), Background = C.None, Child = x }, () => { act(); Box.Focus(); }, C.Press) { Focusable = false }.Help(help); }
            Tap color = null;
            void Paint() => Menus.Pop(color, new[] { new Item("기본", () => Fill(C.Ink)) }.Concat(Tone.Choices.Where(c => c.key != "gray").Select(c => new Item(c.label, () => Fill(Tone.Of(c.key).Dot), false, false, Tone.Of(c.key).Dot))));
            void Fill(Brush b) { Box.Selection.ApplyPropertyValue(TextElement.ForegroundProperty, b); Box.Focus(); }
            var bar = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(-6, 0, 0, 0) };
            void Do(RoutedUICommand c) => c.Execute(null, Box);
            foreach (var b in new UIElement[] {
                One("가", "제목", Heading, t => { t.FontSize = 16; t.FontWeight = Look.W7; t.Foreground = C.Ink; }), One("B", "굵게", () => Do(EditingCommands.ToggleBold), t => t.FontWeight = Look.W7), One("I", "기울임", () => Do(EditingCommands.ToggleItalic), t => t.FontStyle = FontStyles.Italic),
                One("U", "밑줄", () => Do(EditingCommands.ToggleUnderline), t => t.TextDecorations = TextDecorations.Underline), One("S", "취소선", Strike, t => t.TextDecorations = TextDecorations.Strikethrough),
                One("•", "점 목록", () => Do(EditingCommands.ToggleBullets), t => t.FontWeight = Look.W7), One("1.", "번호 목록", () => Do(EditingCommands.ToggleNumbering)),
                U.IconBtn("AdmTag", "글자 색", Paint, 15, 30, C.Soft).Do(t => { color = t; t.Focusable = false; }), U.IconBtn("AdmPicture", "사진", () => { var i = Files.Picture(); if (i != null) Insert(i); }, 16, 30, C.Soft).Do(t => t.Focusable = false) }) bar.Children.Add(b);
            Children.Add(bar); Children.Add(Box);
        }
        public void Load(string html) { _loading = true; Html.Decode(html, Box.Document); _loading = false; }
        public bool Typing => Box.IsKeyboardFocused;
        void Heading()
        {
            foreach (var p in Paras()) { var on = p.Tag as string == "h3"; var q = Html.Para(on ? null : "h3"); p.Tag = q.Tag ?? "p"; p.FontSize = on ? 14 : 17; p.FontWeight = on ? Look.W4 : Look.W6; p.Margin = q.Margin; foreach (var r in p.Inlines.OfType<Run>()) r.FontWeight = p.FontWeight; }
        }
        IEnumerable<Paragraph> Paras()
        {
            var a = Box.Selection.Start.Paragraph; var b = Box.Selection.End.Paragraph;
            for (Block x = a; x != null; x = x.NextBlock) { if (x is Paragraph p) yield return p; if (x == b) yield break; }
        }
        void Strike()
        {
            var now = Box.Selection.GetPropertyValue(Inline.TextDecorationsProperty) as TextDecorationCollection;
            var on = now != null && now.Any(d => d.Location == TextDecorationLocation.Strikethrough);
            var next = new TextDecorationCollection((now ?? new TextDecorationCollection()).Where(d => d.Location != TextDecorationLocation.Strikethrough)); if (!on) next.Add(TextDecorations.Strikethrough);
            Box.Selection.ApplyPropertyValue(Inline.TextDecorationsProperty, next);
        }
        void Insert(System.Windows.Media.Imaging.BitmapSource i) => Shell.Now.Run(async () =>
        {
            var url = await Api.Upload(i, "event");
            var shot = Html.Shot(url); var at = Box.CaretPosition.Paragraph; Block top = at;
            while (top != null && !(top.Parent is FlowDocument)) top = top.Parent as Block ?? (top.Parent as ListItem)?.Parent as Block;
            if (top != null) Box.Document.Blocks.InsertAfter(top, shot); else Box.Document.Blocks.Add(shot);
            if (shot.NextBlock == null) Box.Document.Blocks.Add(Html.Para(null));
        });
    }

    static class Files
    {
#if DEBUG
        /// <summary>시험: 고르기 창 대신 쓸 파일</summary>
        public static string Fake;
#endif
        public static string[] Pick(string filter, bool many)
        {
#if DEBUG
            if (Fake != null) return new[] { Fake };
#endif
            var d = new Microsoft.Win32.OpenFileDialog { Filter = filter, Multiselect = many };
            return d.ShowDialog(Shell.Now) == true ? d.FileNames : new string[0];
        }
        public static System.Windows.Media.Imaging.BitmapSource Picture()
        {
            var f = Pick("사진|*.jpg;*.jpeg;*.png;*.gif;*.bmp;*.webp;*.heic", false).FirstOrDefault();
            if (f == null) return null;
            var i = Pic.File(f);
            if (i == null) Shell.Now.Say("이 사진은 열 수 없어요.", true);
            return i;
        }
        public static string SaveAs(string name, string filter)
        {
            name = Regex.Replace(name, "[\\\\/:*?\"<>|\r\n]", " ");
#if DEBUG
            if (Fake != null) return Fake + "-" + name;
#endif
            var d = new Microsoft.Win32.SaveFileDialog { FileName = name, Filter = filter };
            return d.ShowDialog(Shell.Now) == true ? d.FileName : null;
        }
    }
}
