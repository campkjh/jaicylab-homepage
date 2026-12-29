using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace JaicyDesk
{
    /// <summary>끌어다 놓기 — 글 하나("row:3" · "folder:2" · "event:…")를 옮긴다</summary>
    static class Drag
    {
        public static T From<T>(this T e, Func<MouseEventArgs, string> what) where T : FrameworkElement
        {
            Point? at = null; string text = null;
            e.PreviewMouseLeftButtonDown += (s, a) => { at = a.GetPosition(e); text = what(a); };
            e.PreviewMouseLeftButtonUp += (s, a) => at = null;
            e.PreviewMouseMove += (s, a) =>
            {
                if (at == null || a.LeftButton != MouseButtonState.Pressed) return;
                var p = a.GetPosition(e);
                if (Math.Abs(p.X - at.Value.X) < 6 && Math.Abs(p.Y - at.Value.Y) < 6) return;
                at = null; Menus.Up++;
                try { DragDrop.DoDragDrop(e, new DataObject("jaicy", text), DragDropEffects.Move); } finally { Menus.Up--; Shell.Now.Page?.Settle(); }
            };
            return e;
        }
        public static string Text(DragEventArgs e) => e.Data.GetDataPresent("jaicy") ? e.Data.GetData("jaicy") as string : null;
        public static FrameworkElement To(FrameworkElement e, Func<string, bool> fits, Action<string> drop)
        {
            var ring = new Border { CornerRadius = new CornerRadius(14), BorderBrush = C.Brand, BorderThickness = new Thickness(2), IsHitTestVisible = false, Visibility = Visibility.Collapsed };
            var g = U.Layers(e, ring); g.AllowDrop = true;
            void Over(object s, DragEventArgs a) { var t = Text(a); var ok = t != null && fits(t); a.Effects = ok ? DragDropEffects.Move : DragDropEffects.None; ring.Visibility = ok ? Visibility.Visible : Visibility.Collapsed; a.Handled = true; }
            g.DragOver += Over; g.DragEnter += Over; g.DragLeave += (s, a) => ring.Visibility = Visibility.Collapsed;
            g.Drop += (s, a) => { ring.Visibility = Visibility.Collapsed; var t = Text(a); a.Handled = true; if (t != null && fits(t)) drop(t); };
            return g;
        }
    }

    /// <summary>계약서 · 계정이 같이 쓰는 폴더 자료(GET workspace 한 번)</summary>
    abstract class WorkPage : Page
    {
        protected static Feed W => _w ?? (_w = new Feed("workspace"));
        static Feed _w;
        public static void Forget() => _w = null;
        /// <summary>all · none · 폴더 번호</summary>
        protected string Scope = "all";
        protected readonly VBox Side = new VBox(34);
        protected WorkPage(string title) : base(title) { }
        public override string[] Tables => new[] { "contract_folders", "contracts", "clients", "client_accounts", "client_contacts", "account_categories" };
        protected override Feed[] Busy => new[] { W };
        protected override Task<bool> Fetch() => W.Load();
        protected int Folder => int.TryParse(Scope, out var n) ? n : 0;
        protected static string Lines(string s) => s.Replace("\n", " ");

        protected static void Edit(string list, int id, params object[] kv) => W.Put(W.J.With(list, W.J[list].Arr.Select(x => x.Id == id ? x.With(kv).Raw : x.Raw).ToArray()));

        /// <summary>폴더 줄 — 오른쪽 누르기 · 끌어 순서 바꾸기 · 줄을 끌어다 넣기</summary>
        protected VBox Folders(string kind, Func<int, int> count, int all, int loose, Action add, Action<int, int> move)
        {
            var list = W.J[kind].Arr; var path = kind == "folders" ? "contract-folders" : "clients";
            var rows = new List<UIElement> { U.Pick("전체", Scope == "all", () => { Scope = "all"; Draw(); }, all) };
            void Order(int id, int to)
            {
                var ids = list.Select(x => x.Id).ToList(); var at = ids.IndexOf(to); if (id == to || !ids.Remove(id)) return;
                ids.Insert(Math.Min(at, ids.Count), id);
                W.Put(W.J.With(kind, ids.Select(i => list.First(x => x.Id == i).Raw).ToArray())); Draw(); Send("POST", path + "/order", Make.D("ids", ids));
            }
            foreach (var f in list)
            {
                var id = f.Id; var key = id.ToString();
                var row = U.Pick(f["name"].Str, Scope == key, () => { Scope = key; Draw(); }, count(id), f["icon"].Text, kind == "clients").Menu(() => new[]
                {
                    new Item("이름 바꾸기", () => Shell.Now.Prompt("이름 바꾸기", new[] { ("폴더 이름", f["name"].Str) }, "저장", v => { if (v[0].Length > 0 && v[0] != f["name"].Str) Rename(kind, id, v[0]); })),
                    new Item("색", null, false, false, null, Tone.Choices.Select(c => new Item(c.label, () => Send("PATCH", path + "/" + id, Make.D("color", c.key)), c.key == f["color"].Str, false, Tone.Of(c.key).Dot)).ToList()), Item.Bar,
                    new Item("폴더 삭제", () => Remove(kind, f), false, true),
                }).From(a => "folder:" + id);
                rows.Add(Drag.To(row, t => t.StartsWith("folder:") ? t != "folder:" + id : t.StartsWith("row:"), t => { var n = int.Parse(t.Split(':')[1]); if (t[0] == 'f') Order(n, id); else move(n, id); }));
            }
            if (loose > 0) rows.Add(Drag.To(U.Pick("폴더 없음", Scope == "none", () => { Scope = "none"; Draw(); }, loose), t => t.StartsWith("row:"), t => move(int.Parse(t.Split(':')[1]), 0)));
            return Group("폴더", rows, U.Link("새 폴더", add));
        }
        protected void Rename(string kind, int id, string name) { Edit(kind, id, "name", name); Redraw(); Send("PATCH", (kind == "folders" ? "contract-folders/" : "clients/") + id, Make.D("name", name)); }
        protected void Remove(string kind, J f)
        {
            string note;
            if (kind == "folders") { var n = W.J["contracts"].Arr.Count(c => c["folder_id"].Int == f.Id); note = n == 0 ? null : $"안의 계약서 {n}개는 지워지지 않고 ‘폴더 없음’에 남아요."; }
            else { int n = f["accounts"].Arr.Count, m = f["contacts"].Arr.Count; var inside = string.Join(" · ", new[] { n > 0 ? $"계정 {n}개" : null, m > 0 ? $"연락처 {m}개" : null }.Where(x => x != null)); note = inside.Length == 0 ? null : $"안의 {inside}도 같이 지워져요. 되돌릴 수 없어요."; }
            Shell.Now.Delete($"‘{f["name"].Str}’ 폴더를 지울까요?", note, () => { if (Scope == f.Id.ToString()) Scope = "all"; if (OpenKey == "f" + f.Id) Shut(); Send("DELETE", (kind == "folders" ? "contract-folders/" : "clients/") + f.Id); });
        }
    }

    static class Cards
    {
        public static Tap Face(UIElement content, bool on, Action act, bool fresh = false)
            => new Tap(new Border { CornerRadius = new CornerRadius(20), BorderBrush = on ? C.Dark : C.Box, BorderThickness = new Thickness(1), Background = fresh ? C.BrandSoft : C.Sheet, Padding = new Thickness(16, 14, 14, 14), Child = content }, act, fresh ? C.BrandSoft : C.Soft1) { VerticalContentAlignment = VerticalAlignment.Stretch };
        public static FrameworkElement Mark(string name)
            => new Border { Width = 44, Height = 44, CornerRadius = new CornerRadius(22), Background = C.BrandSoft, VerticalAlignment = VerticalAlignment.Center, Child = U.Txt(string.IsNullOrWhiteSpace(name) ? "" : System.Globalization.StringInfo.GetNextTextElement(name.Trim()), 17, Look.W6, C.BrandInk).Mid2() };
    }

    sealed class AccountsPage : WorkPage
    {
        readonly AskBar _ask; Table _t; readonly ContentControl _main = new ContentControl { Focusable = false };
        HashSet<int> _fresh = new HashSet<int>(), _met = new HashSet<int>();
        public AccountsPage() : base("계정")
        {
            Seek = new Field("", "폴더 · 아이디 · 이름 · 번호", icon: "AdmSearch").On(q => Draw());
            Rail.Children.Add(Group("찾기", new[] { Seek })); Rail.Children.Add(Side);
            Buttons(U.Btn("새 연락처", () => Open(W.Ready && Clients.Count == 0 ? "nf" : "nc")), U.Btn("새 계정", New));
            _ask = new AskBar("계정·연락처를 대충 붙여 넣으세요", Sort);
            MainRaw(AskBar.Under(_main, _ask, this));
        }
        List<J> Clients => W.J["clients"].Arr;
        List<J> All(string k) => Clients.SelectMany(c => c[k].Arr.Select(x => x.With("client_id", c.Id))).ToList();
        J Client(int id) => Clients.FirstOrDefault(c => c.Id == id) ?? J.None;
        string Kind(J a) => W.J["categories"].Arr.FirstOrDefault(c => c["key"].Str == a["category"].Str)?["label"].Text ?? a["label"].Text ?? "기타";
        static string Who(J c) => c["name"].Text ?? c["phone"].Text ?? c["email"].Text ?? "이름 없음";
        public override void New() => Open(W.Ready && Clients.Count == 0 ? "nf" : "new");
        protected override void Picked(string key) { _t?.Select(key); if (Tab == "contacts" || Tab == "all") Draw(); }

        protected override void Draw()
        {
            var accounts = All("accounts"); var used = new HashSet<string>(accounts.Select(a => a["category"].Str));
            Tabs(new[] { ("all", "전체", 0), ("contacts", "연락처", 0) }.Concat(W.J["categories"].Arr.Where(c => used.Contains(c["key"].Str)).Select(c => (c["key"].Str, c["label"].Str, 0))).ToArray());
            Side.Children.Clear();
            Side.Children.Add(Folders("clients", id => Client(id)["accounts"].Arr.Count, accounts.Count, 0, () => Open("nf"), Move));
            var v = new VBox(0);
            if (!W.Ready) { _main.Content = U.Loading(160); return; }
            var q = Seek.Value; var digits = new string(q.Where(char.IsDigit).ToArray());
            if (Tab == "all" || Tab == "contacts")
            {
                var people = All("contacts").Where(c => (Folder == 0 || c["client_id"].Int == Folder) && (q.Length == 0 || U.Has(string.Join(" ", Client(c["client_id"].Int)["name"].Str, c["name"].Str, c["role"].Str, c["phone"].Str, c["email"].Str, c["memo"].Str), q) || digits.Length >= 3 && new string(c["phone"].Str.Where(char.IsDigit).ToArray()).Contains(digits))).ToList();
                if (people.Count > 0) { v.Children.Add(Count(people.Count, "연락처")); v.Children.Add(new Tiles(10, 264, 0, people.Select((c, i) => (UIElement)Card(c).Rise(First ? i : 99))).At(0, 4, 0, Tab == "all" ? 18 : 0)); }
                if (Tab == "contacts") { _t = null; _main.Content = people.Count == 0 ? U.Empty("연락처가 없어요") : v; return; }
            }
            var rows = accounts.Where(a => (Tab == "all" || a["category"].Str == Tab) && (Folder == 0 || a["client_id"].Int == Folder) && (q.Length == 0 || U.Has(string.Join(" ", Client(a["client_id"].Int)["name"].Str, Kind(a), a["username"].Str, a["url"].Str, a["memo"].Str), q))).ToList();
            var fold = Folder;
            v.Children.Add(Count(rows.Count, "계정", fold > 0 ? U.Link("폴더 고치기", () => Open("f" + fold)) : null));
            _t = null;
            if (rows.Count == 0) v.Children.Add(U.Empty("계정이 없어요"));
            else
            {
                v.Children.Add(_t = new Table(new Col("폴더", 0, .3), new Col("아이디"), new Col("비밀번호"), new Col("메모", 0, .22, 3)) { Fresh = First });
                foreach (var a in rows)
                {
                    var key = "a" + a.Id; var f = Client(a["client_id"].Int); var id = a.Id;
                    var pw = Bits.Num(a["password"].Text ?? "—", a["password"].Text == null); ((TextBlock)pw).FontFamily = Look.Mono; ((TextBlock)pw).FontSize = 13;
                    var row = _t.Add(key, () => { _fresh.Remove(id); Toggle(key); }, () => new[]
                    {
                        new Item("아이디 복사", () => Shell.Now.Copy(a["username"].Str, "아이디")), new Item("비밀번호 복사", () => Shell.Now.Copy(a["password"].Str, "비밀번호", true)), a["url"].Text == null ? null : new Item("사이트 열기", () => U.Open(a["url"].Str)),
                        new Item("폴더 옮기기", null, false, false, null, Clients.Select(c => new Item(c["name"].Str, () => Move(id, c.Id), c.Id == a["client_id"].Int)).ToList()), Item.Bar, new Item("삭제", () => Drop(a), false, true),
                    }, _fresh.Contains(id), 62,
                        U.Cols(11, U.Avatar(f["name"].Str, f["icon"].Text), U.Two(f["name"].Str, Kind(a)).Star()), Bits.Num(a["username"].Text ?? "—", a["username"].Text == null), pw, U.Txt(a["memo"].Text == null ? a["url"].Str : Lines(a["memo"].Str), 13.5, Look.W4, C.Muted)).From(e => "row:" + id);
                    if (_fresh.Count > 0 && _fresh.First() == id) U.Later(.15, () => row.BringIntoView());
                }
                _t.Select(OpenKey);
            }
            _main.Content = v;
        }

        FrameworkElement Card(J c)
        {
            var f = Client(c["client_id"].Int); var key = "c" + c.Id; string phone = c["phone"].Text, mail = c["email"].Text;
            var links = U.Cols(8, phone == null ? null : U.IconBtn("AdmPhone", "전화 걸기", () => Call(phone), 15, 36, C.Ink, null, true), mail == null ? null : U.IconBtn("AdmMail", "메일 쓰기", () => U.Open("mailto:" + mail), 15, 36, C.Ink, null, true));
            var v = new VBox(0, U.Cols(12, Cards.Mark(Who(c)), new VBox(3, U.Cols(6, U.Txt(Who(c), 15, Look.W6), U.Txt(c["role"].Str, 13, Look.W5, C.Soft).Star()), U.Cols(4, U.Avatar(f["name"].Str, f["icon"].Text, 16), U.Txt(f["name"].Str, 12.5, Look.W4, C.Muted).Star())).Mid().Star(), links),
                phone == null ? null : U.CopyText(phone, "번호", 17, Look.W6).At(0, 12), mail == null ? null : U.CopyText(mail, "메일", 13.5, Look.W5, C.Soft).At(0, phone == null ? 12 : 3), c["memo"].Text == null ? null : U.Txt(c["memo"].Str, 13, Look.W4, C.Muted).Wrap(20, 2).At(0, 8));
            return Cards.Face(v, OpenKey == key, () => { _met.Remove(c.Id); Toggle(key); }, _met.Contains(c.Id)).Menu(() => new[]
            {
                phone == null ? null : new Item("번호 복사", () => Shell.Now.Copy(phone, "번호")), mail == null ? null : new Item("메일 복사", () => Shell.Now.Copy(mail, "메일")),
                new Item("폴더 옮기기", null, false, false, null, Clients.Select(x => new Item(x["name"].Str, () => Person(c, "client_id", x.Id), x.Id == c["client_id"].Int)).ToList()), Item.Bar, new Item("삭제", () => DropPerson(c), false, true),
            });
        }
        static void Call(string phone) => U.Open("tel:" + new string(phone.Where(ch => char.IsDigit(ch) || ch == '+').ToArray()));

        // ─────────── 고치기

        /// <summary>폴더 안의 한 줄을 화면에 먼저 반영</summary>
        void Put(string list, int id, string k, object v)
        {
            J hit = null; var all = Clients.Select(c => { var rows = c[list].Arr; var i = rows.FindIndex(x => x.Id == id); if (i < 0) return c; hit = rows[i] = rows[i].With(k, v); if (k == "client_id") rows.RemoveAt(i); return c.With(list, rows.Select(x => x.Raw).ToArray()); }).ToList();
            if (hit != null && k == "client_id") all = all.Select(c => c.Id == (int)v ? c.With(list, c[list].Arr.Select(x => x.Raw).Concat(new[] { hit.Raw }).ToArray()) : c).ToList();
            W.Put(W.J.With("clients", all.Select(c => c.Raw).ToArray())); Redraw();
        }
        void Save(J a, string k, object v) { Put("accounts", a.Id, k, v); Send("PATCH", "accounts/" + a.Id, Make.D(k, v)); }
        void Person(J c, string k, object v) { Put("contacts", c.Id, k, v); Send("PATCH", "contacts/" + c.Id, Make.D(k, v)); }
        void Move(int id, int to) { if (to == 0 || Client(to)["accounts"].Arr.Any(a => a.Id == id)) return; Put("accounts", id, "client_id", to); Send("PATCH", "accounts/" + id, Make.D("client_id", to)); }
        void Drop(J a) => Shell.Now.Delete("계정을 지울까요?", string.Join(" · ", new[] { Kind(a), a["username"].Text }.Where(x => x != null)), () => { if (OpenKey == "a" + a.Id) Shut(); Send("DELETE", "accounts/" + a.Id); });
        void DropPerson(J c) => Shell.Now.Delete("연락처를 지울까요?", string.Join(" · ", new[] { Who(c), c["role"].Text }.Where(x => x != null)), () => { if (OpenKey == "c" + c.Id) Shut(); Send("DELETE", "contacts/" + c.Id); });

        async Task Sort(Dictionary<string, object> body)
        {
            if (Folder > 0) body["client_id"] = Folder;
            var j = await Api.Call("POST", "accounts/sort", body, 90);
            int[] Ids(string k) => j[k].Arr.Select(x => x.Id).ToArray();
            var put = j["added"].Arr.Concat(j["contacts"].Arr).Concat(j["filled"].Arr).ToList();
            if (put.Count == 0) { Shell.Now.Say(j["say"].Str); return; }
            _fresh = new HashSet<int>(Ids("added").Concat(Ids("filled"))); _met = new HashSet<int>(Ids("contacts"));
            await W.Load();
            Seek.Value = ""; Tab = "all"; if (Folder > 0 && put.All(x => x["client_id"].Int != Folder)) Scope = "all";
            Redraw();
            Shell.Now.Say(j["say"].Str, false, () => { _fresh.Clear(); _met.Clear(); Shut(); Send("POST", "accounts/unsort", Make.D("ids", Ids("added"), "contacts", Ids("contacts"), "filled", Ids("filled"), "made", j["made"].Arr.Select(x => x.Int).ToArray())); });
        }

        // ─────────── 상세

        string _user = "", _pass = "", _url = "", _memo = "", _cat, _name = "", _role = "", _phone = "", _mail = "", _new = "", _icon; int _to;
        List<(string, string)> Into => Clients.Select(c => (c.Id.ToString(), c["name"].Str)).ToList();
        protected override Pane Detail(string key)
        {
            var kinds = W.J["categories"].Arr.Select(c => (c["key"].Str, c["label"].Str)).ToList(); if (kinds.Count == 0) kinds.Add(("etc", "기타"));
            if (key == "new" || key == "nc") { if (Client(_to).Id == 0) _to = 0; if (Folder > 0) _to = Folder; if (_to == 0) _to = Clients.FirstOrDefault()?.Id ?? 0; }
            Tap add = null;
            if (key == "new")
            {
                if (_cat == null) _cat = kinds[0].Item1;
                void Ready() => add.Off(_user.Length == 0 && _pass.Length == 0 || _to == 0);
                void Add() { if (!add.IsEnabled) return; add.Off(true); Send("POST", $"clients/{_to}/accounts", Make.D("category", _cat, "username", _user, "password", _pass, "url", _url, "memo", _memo), j => { _user = _pass = _url = _memo = ""; Shut(); }, Ready); }
                add = U.Foot("추가", Add); Ready();
                return new Pane("새 계정", null, null, new VBox(14, U.Pair(U.Labeled("폴더", Boxes.Select(Into, _to.ToString(), x => _to = int.Parse(x))), U.Labeled("종류", Boxes.Select(kinds, _cat, x => _cat = x))),
                    U.Labeled("아이디", new Field(_user).On(x => { _user = x; Ready(); }).Enter(Add)), U.Labeled("비밀번호", new Field(_pass, mono: true).On(x => { _pass = x; Ready(); }).Enter(Add)), U.Labeled("주소", new Field(_url).On(x => _url = x).Enter(Add)), U.Labeled("메모", new Field(_memo, "", true, 104).On(x => _memo = x))), new[] { add });
            }
            if (key == "nc")
            {
                void Ready() => add.Off(_to == 0 || _name.Length + _phone.Length + _mail.Length == 0);
                void Add() { if (!add.IsEnabled) return; add.Off(true); Send("POST", $"clients/{_to}/contacts", Make.D("name", _name, "role", _role, "phone", _phone, "email", _mail, "memo", _memo), j => { _name = _role = _phone = _mail = _memo = ""; Shut(); }, Ready); }
                add = U.Foot("추가", Add); Ready();
                return new Pane("새 연락처", null, null, new VBox(14, U.Labeled("폴더", Boxes.Select(Into, _to.ToString(), x => _to = int.Parse(x))), U.Pair(U.Labeled("이름", new Field(_name).On(x => { _name = x; Ready(); }).Enter(Add)), U.Labeled("직함", new Field(_role).On(x => _role = x).Enter(Add))),
                    U.Labeled("전화번호", new Field(_phone).On(x => { _phone = x; Ready(); }).Enter(Add)), U.Labeled("이메일", new Field(_mail).On(x => { _mail = x; Ready(); }).Enter(Add)), U.Labeled("메모", new Field(_memo, "", true, 104).On(x => _memo = x))), new[] { add });
            }
            if (key == "nf")
            {
                var name = new Field(_new); void Add() { if (name.Value.Length == 0 || !add.IsEnabled) return; add.Off(true); Send("POST", "clients", Make.D("name", name.Value, "icon", _icon ?? ""), j => { _icon = null; _new = ""; Scope = j["id"].Str; Shut(); }, () => add.Off(false)); }
                add = U.Foot("추가", Add, _new.Length == 0); name.On(x => { _new = x; add.Off(x.Length == 0); }).Enter(Add);
                return new Pane("새 폴더", null, null, new VBox(14, Bits.Mark(_new, _icon, i => { _icon = i; RedrawPane(); }, U.Labeled("이름", name))), new[] { add });
            }
            var id = int.Parse(key.Substring(1));
            if (key[0] == 'f')
            {
                var f = Client(id); if (!f.Has) return null;
                return new Pane("폴더", null, new[] { U.Bin("폴더 삭제", () => Remove("clients", f)) }, new VBox(14, Bits.Mark(f["name"].Str, f["icon"].Text, i => { Edit("clients", id, "icon", i); Redraw(); Send("PATCH", "clients/" + id, Make.D("icon", i ?? "")); }, U.Labeled("이름", new Field(f["name"].Str).Auto(x => { if (x.Length > 0) Rename("clients", id, x); })))), null);
            }
            if (key[0] == 'c')
            {
                var c = All("contacts").FirstOrDefault(x => x.Id == id); if (c == null) return null;
                Action<string> S(string k) => x => Person(c, k, x);
                return new Pane("연락처", null, new[] { U.Bin("연락처 삭제", () => DropPerson(c)) }, new VBox(14, U.Labeled("폴더", Boxes.Select(Into, c["client_id"].Str, x => Person(c, "client_id", int.Parse(x)))), U.Pair(U.Labeled("이름", new Field(c["name"].Str).Auto(S("name"))), U.Labeled("직함", new Field(c["role"].Str).Auto(S("role")))),
                    U.Labeled("전화번호", new Field(c["phone"].Str).Auto(S("phone"))), U.Labeled("이메일", new Field(c["email"].Str).Auto(S("email"))), U.Labeled("메모", new Field(c["memo"].Str, "", true, 104).Auto(S("memo")))),
                    new[] { U.Foot("번호 복사", () => Shell.Now.Copy(c["phone"].Str, "번호"), c["phone"].Text == null), U.Foot("전화 걸기", () => Call(c["phone"].Str), c["phone"].Text == null) });
            }
            var a = All("accounts").FirstOrDefault(x => x.Id == id); if (a == null) return null;
            if (kinds.All(k => k.Item1 != a["category"].Str)) kinds.Insert(0, (a["category"].Str, Kind(a)));
            Action<string> T(string k) => x => Save(a, k, x);
            return new Pane("계정", null, new[] { U.Bin("계정 삭제", () => Drop(a)) }, new VBox(14, U.Pair(U.Labeled("폴더", Boxes.Select(Into, a["client_id"].Str, x => Move(id, int.Parse(x)))), U.Labeled("종류", Boxes.Select(kinds, a["category"].Str, T("category")))),
                U.Labeled("아이디", new Field(a["username"].Str).Auto(T("username"))), U.Labeled("비밀번호", new Field(a["password"].Str, mono: true).Auto(T("password"))),
                U.Labeled("주소", U.Cols(8, new Field(a["url"].Str).Auto(T("url")).Star(), a["url"].Text == null ? null : U.IconBtn("AdmOpen", "사이트 열기", () => U.Open(a["url"].Str), 14, 44, C.Soft, null, true))), U.Labeled("메모", new Field(a["memo"].Str, "", true, 104).Auto(T("memo")))),
                new[] { U.Foot("아이디 복사", () => Shell.Now.Copy(a["username"].Str, "아이디")), U.Foot("비밀번호 복사", () => Shell.Now.Copy(a["password"].Str, "비밀번호", true)) });
        }
    }

    /// <summary>아래에 떠 있는 AI 칸 — 글 · 사진(6장) · 카톡 내보낸 파일. 화면 어디에 놓아도 들어온다</summary>
    sealed class AskBar : Border
    {
        readonly Field _text; readonly StackPanel _shots = new StackPanel { Orientation = Orientation.Horizontal }; readonly ContentControl _file = new ContentControl { Focusable = false };
        readonly List<BitmapSource> _pics = new List<BitmapSource>(); string _name, _paper; bool _cut, _busy; readonly Tap _go, _plus; readonly Func<Dictionary<string, object>, Task> _send;
        public AskBar(string hint, Func<Dictionary<string, object>, Task> send)
        {
            _send = send;
            CornerRadius = new CornerRadius(14); Background = C.Glass; BorderBrush = C.Box; BorderThickness = new Thickness(1); Padding = new Thickness(6); MaxWidth = 720; VerticalAlignment = VerticalAlignment.Bottom; Margin = new Thickness(24, 0, 24, 18);
            _text = new Field("", hint, true, 32, true, size: 15);
            _text.Box.Margin = new Thickness(4, 5, 4, 5); _text.Children.OfType<TextBlock>().First().Margin = new Thickness(6, 5, 4, 5); _text.Children.OfType<Border>().Last().Visibility = Visibility.Collapsed;
            _text.Box.MaxHeight = 190; _text.Box.VerticalScrollBarVisibility = ScrollBarVisibility.Auto;
            _go = new Tap(new Border { Width = 32, Height = 32, CornerRadius = new CornerRadius(8), Background = C.Fill, Child = U.Icon("AdmArrowUp", 18) }, Send, C.Press) { VerticalAlignment = VerticalAlignment.Bottom }.Help("보내기");
            _plus = U.IconBtn("AdmPlus", "파일 넣기", () => Add(Files.Pick("사진 · 카톡 파일|*.jpg;*.jpeg;*.png;*.gif;*.bmp;*.webp;*.txt;*.csv", true)), 18, 32, C.Soft).Do(t => t.VerticalAlignment = VerticalAlignment.Bottom);
            Child = new VBox(8, _file, _shots, U.Cols(6, _plus, _text.Star(), _go));
            _text.On(x => Show());
            _text.Box.PreviewKeyDown += (s, e) =>
            {
                if (e.Key == Key.Enter && Keyboard.Modifiers == ModifierKeys.None) { e.Handled = true; Send(); }
                if (e.Key == Key.V && Keyboard.Modifiers == ModifierKeys.Control)
                    try
                    {
                        if (Clipboard.ContainsFileDropList()) { e.Handled = true; Add(Clipboard.GetFileDropList().Cast<string>().ToArray()); }
                        else if (!Clipboard.ContainsText() && Clipboard.ContainsImage()) { e.Handled = true; Add(new[] { Clipboard.GetImage() }); }
                    }
                    catch (Exception) { }
            };
            Show();
        }
        /// <summary>목록 위에 띄운다 — 뒤로 줄이 비치지 않게 아래를 흐린다</summary>
        public static UIElement Under(UIElement content, AskBar bar, FrameworkElement zone)
        {
            var pad = new Border { Padding = new Thickness(24, 14, 24, 130), Child = content };
            var fog = new Border { Height = 96, VerticalAlignment = VerticalAlignment.Bottom, IsHitTestVisible = false, Background = new LinearGradientBrush(new GradientStopCollection { new GradientStop(C.Hue(0xFFFFFF, 0), 0), new GradientStop(Colors.White, .55), new GradientStop(Colors.White, 1) }, 90) };
            var ring = new Border { BorderBrush = C.Brand, BorderThickness = new Thickness(2), CornerRadius = new CornerRadius(18), IsHitTestVisible = false, Visibility = Visibility.Collapsed };
            bar.SizeChanged += (s, e) => { fog.Height = bar.ActualHeight + 52; pad.Padding = new Thickness(24, 14, 24, bar.ActualHeight + 86); };
            zone.AllowDrop = true;
            bool Fits(DragEventArgs e) => e.Data.GetDataPresent(DataFormats.FileDrop);
            zone.DragOver += (s, e) => { if (e.Handled) return; e.Effects = Fits(e) ? DragDropEffects.Copy : DragDropEffects.None; ring.Visibility = Fits(e) ? Visibility.Visible : Visibility.Collapsed; e.Handled = true; };
            zone.DragLeave += (s, e) => ring.Visibility = Visibility.Collapsed;
            zone.Drop += (s, e) => { ring.Visibility = Visibility.Collapsed; if (Fits(e)) bar.Add((string[])e.Data.GetData(DataFormats.FileDrop)); };
            return U.Layers(U.Scroll(pad), fog, bar, ring);
        }
        void Show()
        {
            _file.Content = _paper == null ? null : new Border { Height = 32, CornerRadius = new CornerRadius(8), Background = C.Fill, HorizontalAlignment = HorizontalAlignment.Left, Padding = new Thickness(10, 0, 5, 0), Child = U.Cols(7, U.Txt(_name, 13), U.IconBtn("AdmX", "파일 빼기", () => { _paper = _name = null; Show(); }, 10, 22)) };
            _file.Visibility = _paper == null ? Visibility.Collapsed : Visibility.Visible;
            _shots.Children.Clear(); _shots.Visibility = _pics.Count == 0 ? Visibility.Collapsed : Visibility.Visible;
            foreach (var p in _pics.ToList())
                _shots.Children.Add(new Border { Width = 64, Height = 64, CornerRadius = new CornerRadius(8), Margin = new Thickness(0, 0, 8, 0), Background = new ImageBrush(p) { Stretch = Stretch.UniformToFill }, Child = new Tap(new Border { Width = 20, Height = 20, CornerRadius = new CornerRadius(10), Background = C.H(0, .6), Child = U.Icon("AdmX", 9, Brushes.White) }, () => { _pics.Remove(p); Show(); }, C.H(0, .75)) { HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(4) }.Help("사진 빼기") });
            var ready = !_busy && (_paper != null || _pics.Count > 0 || _text.Value.Trim().Length > 0);
            _go.IsEnabled = ready; _go.Opacity = ready || _busy ? 1 : .35; _go.Face.Child = _busy ? U.Loading() : U.Icon("AdmArrowUp", 18);
            _plus.IsEnabled = _shots.IsEnabled = _file.IsEnabled = _text.IsEnabled = !_busy;
        }
        void Add(IEnumerable<BitmapSource> all) { foreach (var i in all) if (i != null && _pics.Count < 6) _pics.Add(i); Show(); }
        public void Add(string[] files)
        {
            if (files.Length == 0 || _busy) return;
            var some = false;
            foreach (var f in files)
            {
                var ext = Path.GetExtension(f).ToLowerInvariant();
                if (ext == ".txt" || ext == ".csv") { some |= Paper(f); continue; }
                var i = Pic.File(f); if (i != null) { some = true; Add(new[] { i }); }
            }
            if (!some) Shell.Now.Say("카톡에서 내보낸 .txt · .csv 파일이나 캡처를 넣어 주세요.", true);
            Show();
        }
        bool Paper(string f)
        {
            try
            {
                var info = new FileInfo(f); if (info.Length > 60000000) return false;
                var b = File.ReadAllBytes(f); string s;
                try { s = new UTF8Encoding(false, true).GetString(b).TrimStart('\uFEFF'); } catch (Exception) { s = Encoding.GetEncoding(949).GetString(b); }
                // 서버가 한 번에 받는 크기 안쪽 — 넘치면 앞 조금과 가장 최근 것만
                const int room = 4100000; double size = Encoding.UTF8.GetByteCount(s) + s.Count(c => c == '\n' || c == '\r' || c == '"' || c == '/' || c == '\\' || c == '<' || c == '>' || c == '&' || c == '\'') * 5.0;
                _cut = size > room;
                if (_cut) { var keep = (int)(s.Length * (room * .95 / size)) - 3000; s = s.Substring(0, 3000) + "\n" + s.Substring(s.Length - keep); }
                _paper = s; _name = Path.GetFileName(f).Normalize();
                return true;
            }
            catch (Exception) { return false; }
        }
        async void Send()
        {
            if (!_go.IsEnabled || _busy) return;
            _busy = true; Show();
            try
            {
                var say = _text.Value.Trim(); var pics = _pics.ToArray();
                var body = Make.D("text", _paper ?? say, "images", pics.Select(p => Make.D("media_type", "image/jpeg", "data", Convert.ToBase64String(Pic.Jpeg(p, 1600)))).ToArray(), "seen", "");
                if (_paper != null) { body["file"] = _name; body["note"] = say; body["cut"] = _cut; }
                await _send(body);
                _text.Value = ""; _pics.Clear(); _paper = _name = null;
            }
            catch (Exception e) { Shell.Now.Fail(e); }
            _busy = false; Show();
        }
    }
}
