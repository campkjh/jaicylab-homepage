using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;

namespace JaicyDesk
{
    sealed class ContractsPage : WorkPage
    {
        string _kind = "all", _sort = "date"; bool _up;
        Table _t;
        public ContractsPage() : base("계약서") { Seek = new Field("", "고객 · 제목", icon: "AdmSearch").On(q => Draw()); Rail.Children.Add(Group("찾기", new[] { Seek })); Rail.Children.Add(Side); Buttons(U.Btn("새 계약서", New)); }
        static string Name(J c) => c["gap_company"].Text ?? c["title"].Text ?? "계약서 " + c.Id;
        static string Kind(J c) => string.Join(" · ", new[] { c["kind_label"].Text, c["type_label"].Text }.Where(x => x != null));
        static bool Signed(J c) => c["status"].Str == "signed";
        static string Date(J c) => c["contract_date"].Text ?? c["created_at"].Str.Split('T', ' ')[0];
        public override void New() => Shell.Now.Prompt("새 계약서", new[] { ("고객 상호", "") }, "만들기", v => Send("POST", "contracts", Make.D("folder_id", Folder, "gap_company", v[0]), j => Edit(j["contract"].Id)));
        void Edit(int id) => Shell.Now.Swap(new ContractPage(id, this));
        void Move(int id, int to) { Edit("contracts", id, "folder_id", to == 0 ? null : (object)to); Redraw(); Send("PATCH", "contracts/" + id, Make.D("folder_id", to)); }

        protected override void Draw()
        {
            Tabs(("all", "전체", 0), ("draft", "작성 중", 0), ("signed", "체결", 0));
            var all = W.J["contracts"].Arr;
            Side.Children.Clear();
            Side.Children.Add(Folders("folders", id => all.Count(c => c["folder_id"].Int == id), all.Count, all.Count(c => c["folder_id"].Int == 0), () => Shell.Now.Prompt("새 폴더", new[] { ("폴더 이름", "") }, "만들기", v => { if (v[0].Length > 0) Send("POST", "contract-folders", Make.D("name", v[0], "color", "blue"), j => Scope = j["id"].Str); }), Move));
            Side.Children.Add(Group("분야", new[] { ("all", "전체", ""), ("homepage", "홈페이지", "홈페이지"), ("app", "앱", "앱") }.Select(k => U.Pick(k.Item2, _kind == k.Item1, () => { _kind = k.Item1; Draw(); }, all.Count(c => Kind(c).StartsWith(k.Item3))))));
            var q = Seek.Value;
            IEnumerable<J> rows = all.Where(c => (Scope == "all" || (Scope == "none" ? c["folder_id"].Int == 0 : c["folder_id"].Int == Folder)) && (Tab == "all" || Signed(c) == (Tab == "signed")) && (_kind == "all" || Kind(c).StartsWith(_kind == "app" ? "앱" : "홈페이지")) && (q.Length == 0 || U.Has(Name(c) + " " + c["title"].Str + " " + Kind(c), q)));
            rows = _sort == "name" ? rows.OrderBy(Name, StringComparer.CurrentCulture) : _sort == "kind" ? rows.OrderBy(Kind, StringComparer.CurrentCulture) : _sort == "total" ? rows.OrderBy(c => c["total"].Long) : _sort == "state" ? rows.OrderBy(c => Signed(c) ? 1 : 0) : rows.OrderBy(Date, StringComparer.Ordinal).ThenBy(c => c.Id);
            var list = rows.ToList(); if (!_up) list.Reverse();
            var v = new VBox(0, Count(list.Count, null, U.Txt("합계 " + Clock.Won(list.Sum(c => c["total"].Long)), 13, Look.W5, C.Muted)));
            _t = null;
            if (!W.Ready) v.Children.Add(U.Loading(160)); else if (list.Count == 0) v.Children.Add(U.Empty("계약서가 없어요"));
            else
            {
                UIElement H(string key, string label) => new Tap(new Border { Background = C.None, Child = U.Cols(3, U.Txt(label, 12.5, Look.W5, _sort == key ? C.Ink : C.Muted), _sort == key ? U.Icon(_up ? "AdmArrowUp" : "AdmArrowDown", 14) : null) }, () => { if (_sort == key) _up = !_up; else { _sort = key; _up = key == "name" || key == "kind"; } Draw(); }, C.None) { HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center };
                v.Children.Add(_t = new Table(new Col("고객", head: H("name", "고객")), new Col("상태", 84, head: H("state", "상태")), new Col("종류", 160, 0, 3, false, H("kind", "종류")), new Col("금액", 130, 0, 1, true, H("total", "금액")), new Col("계약일", 112, 0, 2, true, H("date", "계약일"))) { Fresh = First });
                foreach (var c in list)
                {
                    var id = c.Id;
                    _t.Add("k" + id, () => Edit(id), () => new[]
                    {
                        new Item(Signed(c) ? "체결 해제" : "체결로 표시", () => { var s = Signed(c) ? "draft" : "signed"; Edit("contracts", id, "status", s); Redraw(); Send("PATCH", "contracts/" + id, Make.D("status", s)); }),
                        new Item("폴더 옮기기", null, false, false, null, W.J["folders"].Arr.Select(f => new Item(f["name"].Str, () => Move(id, f.Id), f.Id == c["folder_id"].Int)).Concat(new[] { new Item("폴더 없음", () => Move(id, 0), c["folder_id"].Int == 0) }).ToList()),
                        new Item("PDF로 저장", () => Paper.Save(id, Name(c))), new Item("인쇄", () => Paper.Print(id)), Item.Bar, new Item("삭제", () => Drop(id, Name(c), () => { }), false, true),
                    }, U.Two(Name(c), c["gap_company"].Text != null ? c["title"].Str : null), U.Chip(Signed(c) ? "체결" : "작성 중", Signed(c) ? "blue" : "gray"), U.Txt(Kind(c), 14, Look.W5, C.Soft), U.Txt(Clock.Won(c["total"].Long), 14, Look.W6), Bits.Num(Day.Word(Date(c)))).From(e => "row:" + id);
                }
            }
            Main(v);
        }
        public void Drop(int id, string name, Action then) => Shell.Now.Delete("계약서를 지울까요?", name + " · 되돌릴 수 없어요.", () => { then(); Send("DELETE", "contracts/" + id); });
        public static List<J> FolderList => W.J["folders"].Arr;
        public static List<J> ClientList => W.J["clients"].Arr;
    }

    // ─────────── 계약서 한 건: 왼쪽 칸 · 오른쪽 진짜 문서

    sealed class ContractPage : Page
    {
        readonly int _id; readonly ContractsPage _list; J _c = J.None;
        readonly ScrollViewer _form, _paper; readonly VBox _pages = new VBox(10); readonly List<Action> _calc = new List<Action>();
        Task _chain = Task.CompletedTask; int _flight, _turn; string _stamp;
        public ContractPage(int id, ContractsPage list) : base("")
        {
            _id = id; _list = list;
            _form = U.Scroll(null, false); _paper = U.Scroll(_pages); _paper.Background = C.Paper; _pages.Margin = new Thickness(12, 10, 12, 10);
            _paper.SizeChanged += (s, e) => Fit();
            MainRaw(U.Cols(0, new Border { Width = 400, BorderBrush = C.Line, BorderThickness = new Thickness(0, 0, 1, 0), Child = _form }, _paper.Star()));
        }
        protected override bool Railed => false;
        public override string[] Tables => new[] { "contracts" };
        public override bool Back() { Shell.Now.Swap(_list); return true; }
        string Name => _c["gap_company"].Text ?? _c["title"].Text ?? "계약서";
        bool Signed => _c["status"].Str == "signed";
        protected override async Task<bool> Fetch()
        {
            J now;
            try { now = (await Api.Call("GET", "contracts/" + _id))["contract"]; } catch (ApiError e) when (e.Status == 404) { Shell.Now.Say(e.Message, true); Back(); return false; }
            if (_flight > 0 || now.Same == _c.Same) return false;
            _c = now; Paper1(); return true;
        }

        async void Paper1()
        {
            if (_stamp == _c["updated_at"].Str + _c.Same) return; _stamp = _c["updated_at"].Str + _c.Same;
            var turn = ++_turn;
            try
            {
                var pages = await Paper.Make(_id); if (turn != _turn) return;
                var at = _paper.VerticalOffset; _pages.Children.Clear(); foreach (var p in pages) _pages.Children.Add(new Border { Background = Brushes.White, BorderBrush = C.Box, BorderThickness = new Thickness(1), Child = new Sheet(p), HorizontalAlignment = HorizontalAlignment.Center });
                Fit(); _paper.ScrollToVerticalOffset(at);
            }
            catch (Exception e) { if (Shell.Now.Page == this) Shell.Now.Fail(e); }
        }
        void Fit() { var k = Math.Max(.3, (_paper.ActualWidth - 40) / Paper.Width); foreach (Border b in _pages.Children) ((Sheet)b.Child).LayoutTransform = new ScaleTransform(k, k); }

        /// <summary>차례대로 하나씩 저장 · 화면에는 먼저 반영</summary>
        void Save(string key, object value, bool redraw = false)
        {
            _c = _c.With(key, value); _flight++; if (redraw) Redraw();
            var before = _chain; _chain = Go();
            async Task Go()
            {
                await before; J j = null; Exception bad = null;
                try { j = await Api.Call("PATCH", "contracts/" + _id, Make.D(key, value)); } catch (Exception e) { bad = e; }
                _flight--;
                if (bad != null) { Shell.Now.Fail(bad); if (_flight == 0) { _c = J.None; Reload(); } return; }
                if (_flight > 0) return;
                _c = j["contract"]; foreach (var a in _calc.ToList()) a(); Head2(); Redraw(); Paper1();
            }
        }
        void Settled(Action work) { System.Windows.Input.Keyboard.ClearFocus(); Dispatcher.BeginInvoke(new Action(async () => { await _chain; work(); }), System.Windows.Threading.DispatcherPriority.Background); }

        void Head2()
        {
            Title.Content = U.Cols(10, U.IconBtn("WebBack", "목록", () => Back(), 18, 32, C.Soft, null, true), U.Txt(_c.Has ? Name : "", 20, Look.W7).Do(t => t.MaxWidth = 420), _c.Has ? U.Chip(Signed ? "체결" : "작성 중", Signed ? "blue" : "gray") : null);
            if (_c.Has) Buttons(U.Bin("계약서 삭제", () => _list.Drop(_id, Name, () => Back())), U.Btn("인쇄", () => Settled(() => Paper.Print(_id))), U.Btn("PDF 저장", () => Settled(() => Paper.Save(_id, Name))), U.Btn(Signed ? "체결 해제" : "체결로 표시", () => Save("status", Signed ? "draft" : "signed", true)));
        }

        static string Mm(J v) => Math.Round(v.Num, 2).ToString("0.##") + " MM";
        protected override void Draw()
        {
            Head2(); _calc.Clear();
            if (!_c.Has) { _form.Content = U.Loading(160); return; }
            var v = new VBox { Margin = new Thickness(22, 2, 22, 40) };
            void Box(string title, Action add, params UIElement[] kids) { var b = new VBox(12, U.Cols(0, U.Txt(title, 14, Look.W6), U.Space(), add == null ? null : U.IconBtn("AdmPlus", "추가", add, 14, 28, C.Soft, null, true)).Hi(28)); foreach (var k in kids) if (k != null) b.Children.Add(k); v.Children.Add(new Border { BorderBrush = C.Line, BorderThickness = new Thickness(0, 0, 0, 1), Padding = new Thickness(0, 18, 0, 18), Child = b }); }
            FrameworkElement F(string label, string key) => U.Labeled(label, new Field(_c[key].Str).Auto(x => Save(key, x)));
            FrameworkElement S(string label, string key, params (string, string)[] all) => U.Labeled(label, Boxes.Select(all, _c[key].Str, x => Save(key, x, true)));
            FrameworkElement N(string label, string key) => U.Labeled(label, new Field(_c[key].Str, "0", number: true, right: true).Auto(x => Save(key, long.TryParse(x, out var n) ? n : 0)));
            List<J> Rows(string k) => _c[k].Arr;
            void Set(string k, int i, string f, object x) { var r = Rows(k); if (i < r.Count) { r[i] = r[i].With(f, x); Save(k, r.Select(y => y.Raw).ToArray()); } }
            void Add(string k, params object[] row) => Save(k, Rows(k).Select(y => y.Raw).Concat(new object[] { Make.D(row) }).ToArray(), true);
            void Cut(string k, int i) { var r = Rows(k); if (i >= r.Count) return; r.RemoveAt(i); Save(k, r.Select(y => y.Raw).ToArray(), true); }
            UIElement X(Action act) => U.IconBtn("AdmX", "빼기", act, 12, 32);
            UIElement Per(string k, int i, string f, string unit, string help)
            {
                var b = new Field(Rows(k)[i][f].Str, "0", bare: true, right: true, height: 42).Auto(x => Set(k, i, f, double.TryParse(x, out var n) ? n : 0));
                return new Border { Height = 44, CornerRadius = new CornerRadius(14), Background = C.Glass, BorderBrush = C.Box, BorderThickness = new Thickness(1), Padding = new Thickness(4, 0, 10, 0), Child = U.Cols(0, b.Star(), U.Txt(unit, 12, Look.W4, C.Muted)) }.Help(help);
            }
            FrameworkElement Sum(string k, string f, string label) { var t = U.Txt("", 12).Right(); void Do() { var n = Rows(k).Sum(x => x[f].Num); var ok = Math.Abs(n - 100) < .01; t.Text = $"{label} {n:0.##}%" + (ok ? "" : " · 100%로 맞춰 주세요"); t.Foreground = ok ? C.Muted : C.Danger; } Do(); _calc.Add(Do); return t; }
            TextBlock Live(Func<string> f, double size, FontWeight w, Brush c) { var t = U.Txt(f(), size, w, c); _calc.Add(() => t.Text = f()); return t; }
            Border Split(int i, UIElement e) => new Border { BorderBrush = C.Line, BorderThickness = new Thickness(0, i == 0 ? 0 : 1, 0, 0), Padding = new Thickness(0, i == 0 ? 0 : 12, 0, 0), Child = e };

            VBox stages = null;
            if (_c["payment_type"].Str == "installment")
            {
                stages = new VBox(8);
                for (var n = 0; n < Rows("payment_schedule").Count; n++) { var i = n; stages.Children.Add(U.Cols(6, new Field(Rows("payment_schedule")[i]["label"].Str, "단계").Auto(x => Set("payment_schedule", i, "label", x)).W(104), ((FrameworkElement)Per("payment_schedule", i, "percent", "%", "비율")).W(76), Live(() => Clock.Won(_c["schedule_amounts"][i].Long), 13, Look.W5, C.Ink).Right().Star(), X(() => Cut("payment_schedule", i)))); }
                stages.Children.Add(U.Cols(8, U.Link("단계 추가", () => Add("payment_schedule", "label", "", "percent", 0), 12, C.BrandInk), Sum("payment_schedule", "percent", "합계").Star()));
            }
            Box("계약 유형", null, U.Pair(S("분야", "kind", ("homepage", "홈페이지 개발"), ("app", "앱 개발")), S("계약 종류", "contract_type", ("new", "신규개발"), ("addon", "추가개발"), ("maintenance", "유지보수"), ("small", "소규모개발"))),
                U.Pair(U.Labeled("폴더", Boxes.Select(new[] { ("0", "폴더 없음") }.Concat(ContractsPage.FolderList.Select(f => (f.Id.ToString(), f["name"].Str))), _c["folder_id"].Int.ToString(), x => Save("folder_id", int.Parse(x)))), S("대금 방식", "payment_type", ("lump", "일시금"), ("installment", "중도금·잔금"))), stages);
            Box("고객 (갑)", null, U.Labeled("고객 불러오기", Boxes.Select(new[] { ("0", "직접 입력") }.Concat(ContractsPage.ClientList.Select(f => (f.Id.ToString(), f["name"].Str))), _c["client_id"].Int.ToString(), x => Save("client_id", int.Parse(x), true))),
                U.Pair(F("상호", "gap_company"), F("대표자", "gap_ceo")), F("주소", "gap_address"), U.Pair(F("사업자번호", "gap_biz_no"), F("대표전화", "gap_phone")));
            var sums = new VBox(5); foreach (var r in new[] { ("공급가", "dev_amount"), ("부가세", "vat"), ("합계", "total") }) sums.Children.Add(U.Cols(8, U.Txt(r.Item1, 13, Look.W4, C.Soft), U.Space(), Live(() => Clock.Won(_c[r.Item2].Long), 13, Look.W6, r.Item2 == "total" ? C.BrandInk : C.Ink)));
            Box("계약 · 금액", null, F("계약명", "title"), U.Pair(N("개발비(공급가)", "dev_amount"), U.Labeled("계약일", Boxes.Date(_c["contract_date"].Text, d => Save("contract_date", d ?? ""), "고르기"))), new Border { CornerRadius = new CornerRadius(12), Background = C.Fill, Padding = new Thickness(14), Child = sums });

            var roles = new List<UIElement> { U.Pair(N("맨먼스 단가", "manmonth_rate"), U.Labeled("총 맨먼스", Live(() => Mm(_c["total_mm"]), 14, Look.W6, C.Ink).Hi(20).At(0, 12, 0, 12))) };
            for (var n = 0; n < Rows("roles").Count; n++)
            {
                var i = n; var r = Rows("roles")[i];
                roles.Add(Split(i, new VBox(8, U.Cols(6, new Field(r["role"].Str, "역할").Auto(x => Set("roles", i, "role", x)).Star(), new Field(r["grade"].Str, "등급").Auto(x => Set("roles", i, "grade", x)).W(84), X(() => Cut("roles", i))),
                    U.Cols(6, Per("roles", i, "headcount", "명", "인원").Star(), Per("roles", i, "participation", "% 참여", "참여율").Star(), Per("roles", i, "weight", "% 비중", "비중").Star()), Live(() => { var c = _c["role_costs"][i]; return c.Has ? Mm(c["mm"]) + " · " + Clock.Won(c["cost"].Long) : ""; }, 12, Look.W5, C.Soft).Right())));
            }
            if (Rows("roles").Count > 0) roles.Add(Sum("roles", "weight", "비중 합계"));
            Box("투입 인력", () => Add("roles", "role", "", "grade", "중급", "headcount", 1, "participation", 100, "weight", 0), roles.ToArray());

            string[] Tech() => _c["tech_stack"].Arr.Select(x => x.Str).ToArray();
            Box("기술스택", () => Shell.Now.Prompt("기술 추가", new[] { ("예: Next.js", "") }, "추가", x => { if (x[0].Length > 0) Save("tech_stack", Tech().Concat(new[] { x[0] }).ToArray(), true); }),
                Tech().Select((t, i) => (UIElement)U.Cols(6, new Field(t).Auto(x => { var a = Tech(); if (i < a.Length) { a[i] = x; Save("tech_stack", a.Where(y => y.Length > 0).ToArray(), x.Length == 0); } }).Star(), X(() => Save("tech_stack", Tech().Where((y, k) => k != i).ToArray(), true)))).ToArray());
            Box("계약 조건", null, U.Pair(F("계약 보증금", "deposit"), F("보증금 구분", "deposit_type")), U.Pair(F("대금지급", "payment_terms"), F("지체상금율", "penalty_rate")), F("계약기간", "period"), F("사후오류보증", "warranty"), F("입금계좌", "account"));
            Box("특약", () => Add("special_terms", "title", "", "body", ""), Rows("special_terms").Select((t, i) => (UIElement)Split(i, new VBox(8, U.Cols(6, new Field(t["title"].Str, $"특약 {i + 1} 제목").Auto(x => Set("special_terms", i, "title", x)).Star(), X(() => Cut("special_terms", i))), new Field(t["body"].Str, "내용", true, 90).Auto(x => Set("special_terms", i, "body", x))))).ToArray());
            var at = _form.VerticalOffset; _form.Content = v; _form.UpdateLayout(); _form.ScrollToVerticalOffset(at);
        }
    }

    sealed class Sheet : FrameworkElement
    {
        readonly Drawing _d;
        public Sheet(Drawing d) { _d = d; Width = Paper.Width; Height = Paper.Height; ClipToBounds = true; System.Windows.Automation.AutomationProperties.SetName(this, "계약서 문서"); }
        protected override void OnRender(DrawingContext dc) => dc.DrawDrawing(_d);
    }

    // ─────────── A4 문서 그리기(아이폰 · 맥 AdminContractPDF.swift 와 같은 차례 · 794px 폭)

    static class Paper
    {
        public const double Width = 794, Height = 794 * 841.89 / 595.28;
        const double Edge = Width * .09, Head = Width * .08, Bottom = Height - Width * .08, Inner = Width - Edge * 2;
        static readonly Brush Ink = C.H(0x191F28), Soft = C.H(0x4E5968), Muted = C.H(0x8B95A1), Card = C.H(0xF4F5F7), Line = C.H(0xE5E8EB);
        sealed class Block { public double H; public Action<DrawingContext, double, double> Draw = (d, x, y) => { }; }
        sealed class Run1 { public string T; public double Size; public FontWeight W; public Brush C; }

        static Run1 R(string t, double size, FontWeight? w = null, Brush c = null) => new Run1 { T = t ?? "", Size = size, W = w ?? Look.W4, C = c ?? Soft };
        static FormattedText Ft(Run1 r, string t) => new FormattedText(t, System.Globalization.CultureInfo.GetCultureInfo("ko-KR"), FlowDirection.LeftToRight, new Typeface(Look.Font, FontStyles.Normal, r.W, FontStretches.Normal), r.Size, r.C, null, TextFormattingMode.Ideal, 1);
        static double Wide(Run1 r, string t) => Ft(r, t).WidthIncludingTrailingWhitespace;

        /// <summary>글 → 줄(낱말 사이에서 넘긴다)</summary>
        static List<Block> Lines(double w, double leading, bool right, params Run1[] runs)
        {
            var rows = new List<List<(Run1 r, string t, double x)>> { new List<(Run1, string, double)>() }; double x = 0; var last = runs[0];
            void Next() { rows.Add(new List<(Run1, string, double)>()); x = 0; }
            void Put(Run1 r, string t, double tw) { var row = rows[rows.Count - 1]; if (row.Count > 0 && row[row.Count - 1].r == r) { var p = row[row.Count - 1]; row[row.Count - 1] = (r, p.t + t, p.x); } else row.Add((r, t, x)); x += tw; }
            foreach (var r in runs)
            {
                last = r; var parts = r.T.Split('\n');
                for (var n = 0; n < parts.Length; n++)
                {
                    if (n > 0) Next();
                    foreach (System.Text.RegularExpressions.Match m in System.Text.RegularExpressions.Regex.Matches(parts[n], @"\S+\s*|\s+"))
                    {
                        var t = m.Value; var bare = Wide(r, t.TrimEnd()); if (x > 0 && x + bare > w + .5) Next();
                        // 낱말 하나가 줄보다 길면 글자에서 자른다
                        while (bare > w + .5 && t.TrimEnd().Length > 1) { var k = t.TrimEnd().Length - 1; while (k > 1 && Wide(r, t.Substring(0, k)) > w) k--; Put(r, t.Substring(0, k), 0); Next(); t = t.Substring(k); bare = Wide(r, t.TrimEnd()); }
                        Put(r, t, Wide(r, t));
                    }
                }
            }
            return rows.Select(row =>
            {
                var big = (row.Count > 0 ? row.OrderByDescending(p => p.r.Size).First().r : last); var h = big.Size * leading;
                return new Block { H = h, Draw = (d, X, Y) =>
                {
                    if (row.Count == 0) return; var m = Ft(big, "가"); var baseline = Y + (h - m.Height) / 2 + m.Baseline; var end = right ? w - (row[row.Count - 1].x + Wide(row[row.Count - 1].r, row[row.Count - 1].t.TrimEnd())) : 0;
                    foreach (var p in row) { var f = Ft(p.r, p.t); d.DrawText(f, new Point(X + p.x + end, baseline - f.Baseline)); }
                } };
            }).ToList();
        }
        static Block Text(double w, params Run1[] r) => Stack(0, Lines(w, 1.35, false, r).ToArray());
        static Block Loose(double w, params Run1[] r) => Stack(0, Lines(w, 1.625, false, r).ToArray());
        static Block Stack(double gap, params Block[] all)
        {
            var on = all.Where(b => b.H > 0).ToArray();
            return new Block { H = on.Sum(b => b.H) + gap * Math.Max(0, on.Length - 1), Draw = (d, x, y) => { foreach (var b in on) { b.Draw(d, x, y); y += b.H + gap; } } };
        }
        static Block Side(params (double x, Block b)[] all) => new Block { H = all.Select(p => p.b.H).DefaultIfEmpty(0).Max(), Draw = (d, x, y) => { foreach (var p in all) p.b.Draw(d, x + p.x, y); } };
        static Block Boxed(Block b) => new Block { H = b.H + 40, Draw = (d, x, y) => { d.DrawRoundedRectangle(Card, null, new Rect(x, y, Inner, b.H + 40), 16, 16); b.Draw(d, x + 24, y + 20); } };
        static Block Ruled(Block b) => new Block { H = b.H + 21, Draw = (d, x, y) => { d.DrawRectangle(Line, null, new Rect(x, y, Inner, 1)); b.Draw(d, x, y + 21); } };
        static Block Title(string ko, string en, double size, double sub) => Stack(2, Text(Inner, R(ko, size, Look.W7, Ink)), Text(Inner, R(en, sub, null, Muted)));
        static Block Chapter(string ko, string en) { var t = Stack(0, Text(Inner, R(ko, 15, Look.W7, Ink)), Text(Inner, R(en.ToUpperInvariant(), 10.5, Look.W5, Muted))); return new Block { H = t.H + 19, Draw = (d, x, y) => { t.Draw(d, x, y); d.DrawRectangle(Ink, null, new Rect(x, y + t.H + 6, Inner, 1)); } }; }
        static Block Pair(double w, string k, string v) => Text(w, R(k + "  ", 12.5, null, Muted), R(v, 12.5));
        static Block Gap(double h) => new Block { H = h };
        static Block Mark(uint color)
        {
            var s = Look.Asset("wordmark"); int w = s.PixelWidth, h = s.PixelHeight; var px = new byte[w * h * 4]; new System.Windows.Media.Imaging.FormatConvertedBitmap(s, PixelFormats.Bgra32, null, 0).CopyPixels(px, w * 4, 0);
            for (var i = 0; i < px.Length; i += 4) { var a = px[i + 3]; for (var k = 0; k < 3; k++) px[i + k] = (byte)((((color >> (8 * k)) & 255) * a + 255 * (255 - a)) / 255); px[i + 3] = 255; }
            var img = System.Windows.Media.Imaging.BitmapSource.Create(w, h, 96, 96, PixelFormats.Bgra32, null, px, w * 4); img.Freeze();
            return new Block { H = 22, Draw = (d, x, y) => d.DrawImage(img, new Rect(x, y, 22.0 * w / h, 22)) };
        }
        static string Mm(double v) => Math.Round(v, 2).ToString("0.##") + " MM";

        public static async Task<List<Drawing>> Make(int id) => Render(await Api.Call("GET", "contracts/" + id + "/doc"));

        static List<Drawing> Render(J doc)
        {
            var c = doc["contract"]; var pages = new List<Drawing>(); DrawingContext dc = null; double y = 0;
            void Page() { dc?.Close(); var g = new DrawingGroup(); pages.Add(g); dc = g.Open(); dc.DrawRectangle(Brushes.White, null, new Rect(0, 0, Width, Height)); y = Head; }
            void Put(Block b, double gap = 0) { if (b.H <= 0) return; if (y > Head) { if (y + gap + b.H > Bottom) Page(); else y += gap; } b.Draw(dc, Edge, y); y += b.H; }
            // 한 장보다 긴 글(특약)은 줄씩 나눠 잇는다
            void Long(Run1[] title, IEnumerable<string> body, double gap)
            {
                var head = Text(Inner, title); var all = body.Select(p => Lines(Inner, 1.625, false, R(p.Length == 0 ? " " : p, 11.5))).ToList(); var whole = Stack(4, new[] { head }.Concat(all.Select(l => Stack(0, l.ToArray()))).ToArray());
                if (whole.H <= Bottom - Head) { Put(whole, gap); return; }
                Put(head, gap); foreach (var p in all) { var b = Stack(0, p.ToArray()); if (b.H <= Bottom - Head) Put(b, 4); else for (var i = 0; i < p.Count; i++) Put(p[i], i == 0 ? 4 : 0); }
            }
            Block Amounts(double w)
            {
                var dev = Clock.Won(c["dev_amount"].Long); double size = 30; while (size > 14 && Wide(R(dev, size, Look.W7), dev) > w - 2) size--;
                return Stack(2, Text(w, R("Total", 13, Look.W7, Ink)), Text(w, R(dev, size, Look.W7, Ink)), Gap(4), Pair(w, "개발비", dev), Pair(w, "부가세", Clock.Won(c["vat"].Long)), Pair(w, "Vat포함", Clock.Won(c["total"].Long)));
            }
            Block Info(double w) { Block O(string k, string f) => Pair(w / 2 - 12, k, c[f].Text ?? "N/A"); return Stack(6, Side((0, O("계약 보증금", "deposit")), (w / 2, O("보증금 구분", "deposit_type"))), Side((0, O("대금지급", "payment_terms")), (w / 2, O("지체상금율", "penalty_rate")))); }
            Block Schedule(double w)
            {
                var all = doc["schedule"].Arr; if (all.Count == 0) return Gap(0); var r = new List<Run1> { R("대금 지급 일정  ", 12.5, null, Muted) };
                for (var i = 0; i < all.Count; i++) { if (i > 0) r.Add(R(" · ", 12.5, null, Muted)); r.Add(R($"{all[i]["label"].Str}({all[i]["percent"].Str}%) ", 12.5)); r.Add(R(Clock.Won(all[i]["amount"].Long), 12.5, Look.W6, Ink)); }
                return Text(w, r.ToArray());
            }
            Block Party(string t, double w, params (string, string)[] rows) => Stack(12, Text(w, R(t, 14, Look.W7, Ink)), Stack(6, rows.Select(r => Side((0, Text(72, R(r.Item1, 12.5, null, Muted))), (76, Text(w - 76, R(r.Item2 ?? " ", 12.5, null, Ink))))).ToArray()));
            var pv = doc["provider"]; Block Provider(double w) => Party("Provider info.(을)", w, ("상호", pv["company"].Text), ("주소", pv["address"].Text), ("업태", pv["bizType"].Text), ("종목", pv["bizItem"].Text), ("사업자번호", pv["bizNo"].Text), ("대표전화", pv["phone"].Text), ("대표자", pv["ceo"].Text));
            var fee = Stack(6, Text(Inner, R("재경비 및 기술료 청구 안내", 12.5, Look.W7, Ink)), Loose(Inner, R(doc["fee_guide"].Str, 11.5)));

            // 표지
            Page(); Mark(0xC4CBD4).Draw(dc, Width - Edge - 99, y + 6);
            Put(Title("표준계약서", "standard contract", 28, 14)); Put(Amounts(Inner), 36);
            const double box = Inner - 48;
            Put(Boxed(Stack(6, Text(box, R("계약명  ", 15, Look.W7), R(c["title"].Str, 15, Look.W7, Ink)), Gap(6), Info(box), Pair(box, "계약기간", c["period"].Str), Pair(box, "사후오류보증", c["warranty"].Str), Pair(box, "입금계좌", c["account"].Str), Schedule(box))), 32);
            const double half = (box - 32) / 2;
            Put(Boxed(Side((0, Provider(half)), (half + 32, Party("Recipient info.(갑)", half, ("상호", c["gap_company"].Text), ("주소", c["gap_address"].Text), ("사업자번호", c["gap_biz_no"].Text), ("대표전화", c["gap_phone"].Text), ("대표자", c["gap_ceo"].Text))))), 28);
            Put(Ruled(fee), 32); Put(Ruled(Loose(Inner, R(doc["pledge"].Str, 12))), 24);
            var dt = doc["date"]; Put(Text(Inner, R($"{dt["y"].Text ?? "        "}년   {dt["m"].Text ?? "    "}월   {dt["d"].Text ?? "    "}일", 15, Look.W7, Ink)), 28);

            // 계약명세서
            Page(); Put(Title("계약명세서", "Statement of contract", 22, 13)); const double left = box - 230;
            Put(Boxed(Side((0, Stack(8, Pair(left, "대금지급", c["account"].Str), Info(left), Schedule(left))), (box - 206, Amounts(206)))), 24);
            var st = doc["statement"].Arr; for (var i = 0; i < st.Count; i++) Put(Side((0, Loose(20, R(i + 1 + ".", 12, Look.W7, Muted))), (22, Loose(Inner - 22, R(st[i].Str, 12)))), i == 0 ? 28 : 12);

            // 약관
            Page(); var chapters = doc["chapters"].Arr;
            for (var i = 0; i < chapters.Count; i++)
            {
                var head = Chapter(chapters[i]["titleKo"].Str, chapters[i]["titleEn"].Str); var arts = chapters[i]["articles"].Arr; Run1[] T(J a) => new[] { R(a["no"].Str + " ", 12.5, Look.W7, Ink), R("(" + a["title"].Str + ")", 12.5, Look.W6, Ink) };
                // 장 제목만 쪽 끝에 남지 않게 첫 조가 들어갈 자리까지 보고 앉힌다
                var first = arts.Count == 0 ? 0 : Stack(4, new[] { Text(Inner, T(arts[0])) }.Concat(arts[0]["clauses"].Arr.Select(x => Loose(Inner, R(x.Str, 11.5)))).ToArray()).H;
                if (y > Head && y + 32 + head.H + 12 + first > Bottom) Page(); Put(head, i == 0 ? 0 : 32);
                foreach (var a in arts) Long(T(a), a["clauses"].Arr.Select(x => x.Str), 12);
            }

            // Man month
            Page(); Put(Mark(0x191F28)); var mt = Text(Inner - 14, R("Man month", 22, Look.W7, Ink)); Put(new Block { H = mt.H, Draw = (d, x, Y) => { d.DrawRectangle(Ink, null, new Rect(x, Y, 2, mt.H)); mt.Draw(d, x + 14, Y); } }, 28);
            Put(Side((0, Amounts(200)), (240, Provider(Inner - 240))), 28); Put(Ruled(fee), 32);
            var tech = doc["tech_stack"].Arr; if (tech.Count > 0) Put(Ruled(Stack(3, new[] { Text(Inner, R("사용기술스택 및 서드파티", 12.5, Look.W7, Ink)) }.Concat(tech.Select((t, i) => Text(Inner, R($"{i + 1}. {t.Str}", 12)))).ToArray())), 24);
            var part = new[] { .29, .14, .10, .17, .12, .18 }.Select(k => k * Inner).ToArray();
            Block Row(Run1[][] cells, double pad, Brush under)
            {
                double x = 0; var all = cells.Select((r, i) => { var at = x; x += part[i]; return (at, Stack(0, Lines(part[i] - (i == 5 ? 0 : 10), 1.35, i == 5, r).ToArray())); }).ToArray(); var row = Side(all);
                return new Block { H = row.H + pad * 2, Draw = (d, X, Y) => { row.Draw(d, X, Y + pad); if (under != null) d.DrawRectangle(under, null, new Rect(X, Y + row.H + pad * 2 - 1, Inner, 1)); } };
            }
            Run1[] One(string t, FontWeight? w = null, Brush b = null) => new[] { R(t, 11.5, w, b) };
            Put(Ruled(Row(new[] { ("Role", "역할"), ("Project in all", "투여인원 수"), ("Grade", "등급"), ("Participation rate", "참여율"), ("Man month", "M/M"), ("Total labor costs", "총 인건비") }.Select(h => new[] { R(h.Item1 + "\n", 11.5, Look.W6, Ink), R(h.Item2, 10, Look.W5, Muted) }).ToArray(), 4, Ink)), 28);
            var mm = doc["manmonth"];
            foreach (var r in mm["rows"].Arr) Put(Row(new[] { One(r["role"].Str, Look.W5, Ink), One(r["headcount"].Str), One(r["grade"].Str), One(r["participation"].Str), One(Mm(r["mm"].Num)), One(Clock.Won(r["laborCost"].Long), Look.W6, Ink) }, 10, Line));
            Put(Row(new[] { One("합계", Look.W7, Ink), One(""), One(""), One(""), One(Mm(mm["total_mm"].Num), Look.W7, Ink), One(Clock.Won(mm["total"].Long), Look.W7, Ink) }, 10, null));

            // 특약
            var terms = doc["terms"].Arr;
            if (terms.Count > 0) { Page(); Put(Chapter("특약사항", "Special Terms")); for (var i = 0; i < terms.Count; i++) Long(new[] { R($"특약 {i + 1}" + (terms[i]["title"].Text == null ? "" : $" ({terms[i]["title"].Str})"), 12.5, Look.W7, Ink) }, terms[i]["body"].Str.Replace("\r", "").Split('\n'), 12); }
            dc.Close();
            return pages;
        }

        // ─────────── 저장 · 인쇄

        public static void Save(int id, string name) => Shell.Now.Run(async () =>
        {
            var pages = await Make(id);
            var to = Files.SaveAs("표준계약서_" + name + ".pdf", "PDF|*.pdf"); if (to == null) return;
            try { File.WriteAllBytes(to, Pdf.Write(pages, Width, Height, "표준계약서 " + name)); } catch (Exception e) when (e is IOException || e is UnauthorizedAccessException) { throw new ApiError(400, "저장하지 못했어요. 열려 있는 파일이면 닫고 다시 해 주세요."); }
            Shell.Now.Say("저장했어요");
        });
        public static void Print(int id) => Shell.Now.Run(async () =>
        {
            var pages = await Make(id); var d = new PrintDialog();
            if (d.ShowDialog() != true) return;
            var size = new Size(d.PrintableAreaWidth, d.PrintableAreaHeight);
            d.PrintDocument(new Pager(pages, size), "표준계약서");
        });
        sealed class Pager : DocumentPaginator, IDocumentPaginatorSource
        {
            readonly List<Drawing> _all; Size _size;
            public Pager(List<Drawing> all, Size size) { _all = all; _size = size; }
            public override DocumentPage GetPage(int n)
            {
                var v = new DrawingVisual(); var k = Math.Min(_size.Width / Width, _size.Height / Height);
                using (var d = v.RenderOpen()) { d.PushTransform(new ScaleTransform(k, k)); d.DrawDrawing(_all[n]); d.Pop(); }
                return new DocumentPage(v, _size, new Rect(_size), new Rect(_size));
            }
            public override bool IsPageCountValid => true;
            public override int PageCount => _all.Count;
            public override Size PageSize { get => _size; set => _size = value; }
            public override IDocumentPaginatorSource Source => this;
            public DocumentPaginator DocumentPaginator => this;
        }
    }
}
