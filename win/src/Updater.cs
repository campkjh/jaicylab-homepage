using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Threading;

namespace JaicyDesk
{
    /// <summary>
    /// 새 버전 — 켤 때와 6시간마다 /download/version.json 을 본다. 있으면 왼쪽 아래에 알리고, 누르면 받아서 깐다.
    /// 받은 파일은 우리 사이트의 주소 + 크기 + sha256 이 모두 맞을 때만 연다. 다른 사이트로 넘기는 이동은 따라가지 않는다.
    /// </summary>
    static class Updater
    {
        sealed class Found { public string Version, Sha; public Uri Url; public long Size; }
        public static event Action Changed;
        static readonly DispatcherTimer Tick = new DispatcherTimer { Interval = TimeSpan.FromSeconds(8) };
        static Found _new;
        static bool _busy, _told;
        static int _pct = -1;
        static readonly HttpClient Http = Client();
        static HttpClient Client()
        {
            var c = new HttpClient(new HttpClientHandler { AllowAutoRedirect = false, UseCookies = false }) { Timeout = TimeSpan.FromMinutes(15), MaxResponseContentBufferSize = 100000 };
            c.DefaultRequestHeaders.CacheControl = new CacheControlHeaderValue { NoCache = true };
            c.DefaultRequestHeaders.UserAgent.ParseAdd("JaicyLabDesk/" + App.Version);
            return c;
        }

        /// <summary>왼쪽 아래 단추 글(없으면 null)</summary>
        public static string Text => _pct >= 0 ? (_pct < 100 ? "받는 중 " + _pct + "%" : "바꾸는 중") : _new != null ? "새 버전 " + _new.Version : null;
        public static void Press() { if (_new != null && !_busy) Shell.Now.Ask("새 버전 " + _new.Version, "받아서 바꾼 다음 다시 켜져요.", "업데이트", false, Install); }

        public static void SetUp()
        {
            Tick.Tick += (s, e) => { Tick.Interval = TimeSpan.FromHours(6); Check(true); };
            Tick.Start();
            try { foreach (var d in Directory.GetDirectories(Path.GetTempPath(), "jaicylab-desk-*")) try { Directory.Delete(d, true); } catch (Exception) { } } catch (Exception) { }
        }

        public static async void Check(bool quiet)
        {
            if (_busy) return;
            _busy = true;
            var ok = false; Found r = null;
            try
            {
                using (var stop = new CancellationTokenSource(20000)) using (var a = await Http.GetAsync(Site.Url("/download/version.json"), stop.Token))
                    if (a.StatusCode == HttpStatusCode.OK) { r = Read(J.Parse(await a.Content.ReadAsStringAsync())["windows"]); ok = r != null; }
            }
            catch (Exception) { }
            _busy = false;
            if (!ok) { if (!quiet) Shell.Now.Say("새 버전을 확인하지 못했어요. 잠시 뒤 다시 해 주세요.", true); return; }
            _new = Newer(r.Version, App.Version) ? r : null;
            Changed?.Invoke();
            if (_new == null) { if (!quiet) Shell.Now.Say("최신 버전이에요"); }
            else if (!quiet) Press();
            else if (!_told && Shell.Now.Ready) { _told = true; Shell.Now.Say("새 버전 " + _new.Version + "이 나왔어요"); }
        }

        static Found Read(J m)
        {
            string v = m["version"].Str, sha = m["sha256"].Str.ToLowerInvariant();
            if (!Regex.IsMatch(v, @"^[0-9]{1,4}(\.[0-9]{1,4}){1,3}$") || !Regex.IsMatch(sha, "^[0-9a-f]{64}$")) return null;
            var size = m["size"].Long;
            if (size <= 0 || size > 60000000) return null;
            if (!Uri.TryCreate(Site.Origin, m["url"].Str, out var u) || !Site.Ours(u) || !u.AbsolutePath.StartsWith("/download/", StringComparison.Ordinal) || !u.AbsolutePath.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) return null;
            return new Found { Version = v, Sha = sha, Url = u, Size = size };
        }
        static bool Newer(string a, string b)
        {
            Version V(string s) { var p = s.Split('.'); int N(int i) => i < p.Length ? int.Parse(p[i]) : 0; return new Version(N(0), N(1), N(2), N(3)); }
            return V(a) > V(b);
        }

        public static async void Install()
        {
            if (_busy || _new == null) return;
            var r = _new;
            _busy = true; _pct = 0; Changed?.Invoke();
            const string bad = "받은 파일이 온전하지 않아 바꾸지 않았어요.", lost = "새 버전을 받지 못했어요. 인터넷을 확인하고 다시 해 주세요.";
            var dir = Path.Combine(Path.GetTempPath(), "jaicylab-desk-" + Guid.NewGuid().ToString("N"));
            var file = Path.Combine(dir, "JaicyLab-setup.exe");
            string why = null;
            try
            {
                Directory.CreateDirectory(dir);
                using (var a = await Http.GetAsync(r.Url, HttpCompletionOption.ResponseHeadersRead))
                {
                    if (a.StatusCode != HttpStatusCode.OK) why = lost;
                    else using (var from = await a.Content.ReadAsStreamAsync()) using (var to = new FileStream(file, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                    {
                        var buf = new byte[81920]; long got = 0;
                        while (why == null)
                        {
                            var read = from.ReadAsync(buf, 0, buf.Length);
                            if (await Task.WhenAny(read, Task.Delay(30000)) != read) { why = lost; break; }
                            var n = await read;
                            if (n <= 0) break;
                            got += n;
                            if (got > r.Size) { why = bad; break; }
                            await to.WriteAsync(buf, 0, n);
                            var p = (int)(got * 99 / r.Size);
                            if (p >= _pct + 5) { _pct = p; Changed?.Invoke(); }
                        }
                    }
                }
                if (why == null)
                {
                    _pct = 100; Changed?.Invoke();
                    // 확인이 끝난 파일을 연 채로 실행한다 — 확인과 실행 사이에 바꿔치기 못 하게
                    using (var f = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.Read))
                    {
                        if (f.Length != r.Size || await Task.Run(() => Hash(f)) != r.Sha) why = bad;
                        else using (Process.Start(new ProcessStartInfo(file, "/SILENT /SUPPRESSMSGBOXES /NORESTART") { UseShellExecute = false, WorkingDirectory = dir })) { }
                    }
                    if (why == null) { System.Windows.Input.Keyboard.ClearFocus(); U.Later(.4, () => Application.Current.Shutdown()); return; }
                }
            }
            catch (Exception e) { Home.Log("업데이트 못 함 " + e.GetType().Name); why = e is IOException || e is UnauthorizedAccessException ? "새 버전을 저장하지 못했어요. 디스크 자리를 확인해 주세요." : lost; }
            _busy = false; _pct = -1; Changed?.Invoke();
            try { Directory.Delete(dir, true); } catch (Exception) { }
            Shell.Now.Say(why, true);
        }
        static string Hash(Stream s) { using (var h = SHA256.Create()) return BitConverter.ToString(h.ComputeHash(s)).Replace("-", "").ToLowerInvariant(); }
    }
}
