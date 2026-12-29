using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;

namespace JaicyDesk
{
    /// <summary>
    /// 시험 통로(개발판에만 있다 — 배포판 컴파일에서 빠진다). --script 파일 --out 폴더
    /// 화면에 보이는 것을 이름으로 찾아 진짜 마우스 · 자판으로 누르고, 화면을 찍는다.
    /// </summary>
    static class Control
    {
        static string _out; static int _bad;
        [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
        [DllImport("user32.dll")] static extern void mouse_event(uint f, int x, int y, int d, IntPtr e);
        [DllImport("user32.dll")] static extern void keybd_event(byte k, byte s, uint f, IntPtr e);
        [StructLayout(LayoutKind.Sequential)] struct Inp { public int Type; public ushort Vk, Scan; public uint Flags, Time; public IntPtr Extra;  }

        public static async void Start(string[] a)
        {
            string Arg(string k) { var i = Array.IndexOf(a, k); return i >= 0 && i + 1 < a.Length ? a[i + 1] : null; }
            var file = Arg("--script"); _out = Arg("--out"); if (file == null || _out == null) return;
            var n = 0;
            foreach (var raw in File.ReadAllLines(file, System.Text.Encoding.UTF8))
            {
                if (_bad >= 8) { Log("[안 됨] 많이 틀려 그만둠"); break; }
                n++; var s = raw.Trim(); if (s.Length == 0 || s[0] == '#') continue;
                var p = s.Split(new[] { ' ' }, 2); var arg = p.Length > 1 ? p[1] : "";
                try { var why = await Do(p[0], arg); Log((why == null ? "[됨] " : "[안 됨] ") + s + (why == null ? "" : " — " + why)); if (why != null) { _bad++; Snap("bad-" + Path.GetFileNameWithoutExtension(file) + "-" + n); } }
                catch (Exception e) { _bad++; Log("[안 됨] " + s + " — " + e); }
            }
            Log(_bad == 0 ? "끝 — 모두 됨" : "끝 — 안 된 것 " + _bad);
            Application.Current.Shutdown(_bad);
        }
        static void Log(string s) => File.AppendAllText(Path.Combine(_out, "log.txt"), s + "\r\n", System.Text.Encoding.UTF8);

        static async Task<string> Do(string cmd, string arg)
        {
            switch (cmd)
            {
                case "say": return null;
                case "wait": await Task.Delay(int.Parse(arg)); return null;
                case "shot": await Task.Delay(700); Snap(arg); return null;
                case "size": { var p = arg.Split(' '); var w = Shell.Now; w.WindowState = WindowState.Normal; w.Width = int.Parse(p[0]); w.Height = int.Parse(p[1]); w.Left = 0; w.Top = 0; await Task.Delay(500); return null; }
                case "fake": Files.Fake = arg.Length == 0 ? null : arg; return null;
                case "file": return File.Exists(arg) && new FileInfo(arg).Length > 0 ? null : "파일이 없음";
                case "has": for (var i = 0; i < 60; i++) { if (All(arg).Any()) return null; await Task.Delay(150); } return "안 보임";
                case "no": for (var i = 0; i < 30; i++) { if (!All(arg).Any()) return null; await Task.Delay(150); } return "아직 보임";
                case "said": for (var i = 0; i < 60; i++) { if (Shell.Now.Said != null && Shell.Now.Said.Contains(arg)) return null; await Task.Delay(150); } return "마지막 알림: " + Shell.Now.Said;
                case "clip": { var t = Clipboard.GetText().Replace("\r\n", "\\n"); return t.Contains(arg) ? null : "복사된 글이 다름"; }
                case "type": Type(arg); await Task.Delay(250); return null;
                case "key": Key2(arg); await Task.Delay(350); return null;
                case "wheel": mouse_event(0x800, 0, 0, int.Parse(arg), IntPtr.Zero); await Task.Delay(600); return null;
                case "click": case "right": case "double": case "over":
                    {
                        var at = await Find(arg); if (at == null) return "못 찾음";
                        SetCursorPos((int)at.Value.X, (int)at.Value.Y); await Task.Delay(90); if (cmd == "over") return null;
                        uint d = cmd == "right" ? 8u : 2u, u = cmd == "right" ? 16u : 4u;
                        for (var i = 0; i < (cmd == "double" ? 2 : 1); i++) { mouse_event(d, 0, 0, 0, IntPtr.Zero); await Task.Delay(40); mouse_event(u, 0, 0, 0, IntPtr.Zero); await Task.Delay(60); }
                        await Task.Delay(450); return null;
                    }
                case "drag":
                    {
                        var p = arg.Split(new[] { " -> " }, StringSplitOptions.None); var a = await Find(p[0]); var b = await Find(p[1]); if (a == null || b == null) return "못 찾음";
// 끄는 동안 화면 일꾼은 끌기에 붙잡혀 있다 — 마우스는 다른 일꾼이 움직인다
                        await Task.Run(() =>
                        {
                            void Zz(int ms) => System.Threading.Thread.Sleep(ms);
                            SetCursorPos((int)a.Value.X, (int)a.Value.Y); Zz(120); mouse_event(2, 0, 0, 0, IntPtr.Zero); Zz(150);
                            for (var i = 1; i <= 16; i++) { mouse_event(0x8001, (int)((a.Value.X + (b.Value.X - a.Value.X) * i / 16) * 65536 / SystemParameters.PrimaryScreenWidth), (int)((a.Value.Y + (b.Value.Y - a.Value.Y) * i / 16) * 65536 / SystemParameters.PrimaryScreenHeight), 0, IntPtr.Zero); Zz(40); }
                            Zz(250); mouse_event(4, 0, 0, 0, IntPtr.Zero);
                        });
                        await Task.Delay(700); return null;
                    }
                default: return "모르는 말";
            }
        }

        static void Type(string s)
        {
            foreach (var ch in s)
            {
                if (ch == '|') { Key2("enter"); continue; }
                var i = new[] { new Inp { Type = 1, Scan = ch, Flags = 4 }, new Inp { Type = 1, Scan = ch, Flags = 6 } };
                Send(i);
            }
        }
        // INPUT 은 64비트에서 40바이트(종류 4 + 빈칸 4 + 본문 32)
        static void Send(Inp[] all)
        {
            foreach (var i in all)
            {
                var b = Marshal.AllocHGlobal(40); for (var k = 0; k < 40; k += 8) Marshal.WriteInt64(b, k, 0);
                Marshal.WriteInt32(b, 0, 1); Marshal.WriteInt16(b, 8, (short)i.Vk); Marshal.WriteInt16(b, 10, (short)i.Scan); Marshal.WriteInt32(b, 12, (int)i.Flags); SendRaw(1, b, 40); Marshal.FreeHGlobal(b);
            }
        }
        [DllImport("user32.dll", EntryPoint = "SendInput")] static extern uint SendRaw(uint n, IntPtr p, int size);
        static void Key2(string s)
        {
            byte V(string k) => k == "ctrl" ? (byte)17 : k == "shift" ? (byte)16 : (byte)KeyInterop.VirtualKeyFromKey((Key)new KeyConverter().ConvertFromInvariantString(k == "esc" ? "Escape" : k == "enter" ? "Return" : k.Length == 1 && char.IsDigit(k[0]) ? "D" + k : k));
            var all = s.Split('+').Select(V).ToArray(); foreach (var k in all) keybd_event(k, 0, 0, IntPtr.Zero); foreach (var k in all.Reverse()) keybd_event(k, 0, 2, IntPtr.Zero);
        }

        // ─────────── 찾기

        static IEnumerable<DependencyObject> Walk(DependencyObject d)
        {
            yield return d; if (d is UIElement u && !u.IsVisible) yield break;
            for (int i = 0, n = VisualTreeHelper.GetChildrenCount(d); i < n; i++) foreach (var x in Walk(VisualTreeHelper.GetChild(d, i))) yield return x;
        }
        static string Name(FrameworkElement e)
        {
            var a = AutomationProperties.GetName(e); if (!string.IsNullOrEmpty(a)) return a;
            if (e is TextBlock t) return t.Inlines.Count > 1 ? new TextRange(t.ContentStart, t.ContentEnd).Text : t.Text;
            if (e is TextBox b) return b.Text; if (e is RichTextBox r) return new TextRange(r.Document.ContentStart, r.Document.ContentEnd).Text; return null;
        }
        static List<FrameworkElement> All(string what)
        {
            var part = what.StartsWith("~"); if (part) what = what.Substring(1); var l = new List<FrameworkElement>();
            // 메뉴 · 말풍선이 먼저, 그다음 창
            foreach (var root in PresentationSource.CurrentSources.OfType<HwndSource>().Where(s => s.RootVisual != null).OrderBy(s => s.RootVisual is Shell ? 1 : 0))
                foreach (var e in Walk(root.RootVisual).OfType<FrameworkElement>()) { if (!e.IsVisible || e.ActualWidth < 1) continue; var n = Name(e); if (n != null && (part || e is RichTextBox ? n.Contains(what) : n == what) || e is TextBox t && (part ? t.Text.Contains(what) : t.Text == what)) l.Add(e); }
            return l;
        }
        /// <summary>이름[@번째][>x비율,y비율] · 칸 이름은 [칸:이름]</summary>
        static async Task<Point?> Find(string what)
        {
            double fx = .5, fy = .5; var q = what.LastIndexOf('>'); if (q > 0 && what.Substring(q + 1).Split(',').Length == 2) { var f = what.Substring(q + 1).Split(','); fx = double.Parse(f[0], System.Globalization.CultureInfo.InvariantCulture); fy = double.Parse(f[1], System.Globalization.CultureInfo.InvariantCulture); what = what.Substring(0, q); }
            var nth = 1; var at = what.LastIndexOf('@'); if (at > 0 && int.TryParse(what.Substring(at + 1), out var n)) { nth = n; what = what.Substring(0, at); }
            var box = what.StartsWith("칸:"); if (box) what = what.Substring(2);
            for (var i = 0; i < 50; i++)
            {
                var all = All(what); if (box) all = all.Select(e => e is TextBox || e is PasswordBox ? e : e is TextBlock ? Next(e) : null).Where(e => e != null).ToList();
                all = all.Where((e, k) => !all.Take(k).Any(o => o.IsAncestorOf(e))).ToList();
                if (all.Count >= nth)
                {
                    var e = all[nth - 1]; e.BringIntoView(); await Task.Delay(120); if (PresentationSource.FromVisual(e) == null) continue;
                    var p = e.PointToScreen(new Point(e.ActualWidth * fx, e.ActualHeight * fy)); return p;
                }
                await Task.Delay(150);
            }
            return null;
        }
        /// <summary>이름표 바로 아래(또는 안쪽 안내 글)의 입력 칸</summary>
        static FrameworkElement Next(FrameworkElement label)
        {
            var p = VisualTreeHelper.GetParent(label) as Panel; if (p is Field || p is Secret) return p as FrameworkElement; if (p == null) return null;
            var i = p.Children.IndexOf(label); return i >= 0 && i + 1 < p.Children.Count ? p.Children[i + 1] as FrameworkElement : null;
        }

        public static void Snap(string name)
        {
            var w = Shell.Now; var a = w.PointToScreen(new Point(0, 0)); var b = w.PointToScreen(new Point(w.ActualWidth, w.ActualHeight));
            using (var i = new System.Drawing.Bitmap((int)(b.X - a.X), (int)(b.Y - a.Y))) { using (var g = System.Drawing.Graphics.FromImage(i)) g.CopyFromScreen((int)a.X, (int)a.Y, 0, 0, i.Size); i.Save(Path.Combine(_out, name + ".png"), System.Drawing.Imaging.ImageFormat.Png); }
        }
    }
}
