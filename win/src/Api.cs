using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Media.Imaging;

namespace JaicyDesk
{
    static class Site
    {
        public static readonly Uri Origin = Find();
        static Uri Find()
        {
#if DEBUG
            var s = Environment.GetEnvironmentVariable("JL_ORIGIN");
            if (!string.IsNullOrEmpty(s)) return new Uri(s);
#endif
            return new Uri("https://jaicylab.com");
        }
        public static Uri Url(string path) => new Uri(Origin, path);
        public static bool Ours(Uri u) => u.Scheme == Origin.Scheme && (u.Authority == Origin.Authority || u.Host == "www." + Origin.Host);
    }

    /// <summary>이 컴퓨터에 두는 것 — 전부 %LocalAppData%\JaicyLab\Desk 안(지우면 같이 지워진다)</summary>
    static class Home
    {
        public static readonly string Dir = Find();
        static string Find()
        {
            var d = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "JaicyLab", "Desk");
#if DEBUG
            var s = Environment.GetEnvironmentVariable("JL_HOME");
            if (!string.IsNullOrEmpty(s)) d = s;
#endif
            Directory.CreateDirectory(d);
            return d;
        }
        public static void Write(string name, byte[] data)
        {
            var p = Path.Combine(Dir, name);
            var t = p + ".new";
            File.WriteAllBytes(t, data);
            if (File.Exists(p)) File.Delete(p);
            File.Move(t, p);
        }
        public static byte[] Read(string name) { try { return File.ReadAllBytes(Path.Combine(Dir, name)); } catch (Exception) { return null; } }
        public static void Log(string s) { try { File.AppendAllText(Path.Combine(Dir, "error.txt"), DateTime.Now.ToString("s") + " " + s + "\r\n"); } catch (Exception) { } }
    }

    static class Prefs
    {
        static readonly Dictionary<string, object> All = Load();
        static Dictionary<string, object> Load() { var b = Home.Read("prefs.json"); return b == null ? new Dictionary<string, object>() : new Dictionary<string, object>(J.Parse(Encoding.UTF8.GetString(b)).Obj); }
        public static J Get(string k) => All.TryGetValue(k, out var v) ? new J(v) : J.None;
        public static void Set(string k, object v)
        {
            if (All.TryGetValue(k, out var o) && Equals(o, v)) return;
            All[k] = v;
            try { Home.Write("prefs.json", Encoding.UTF8.GetBytes(J.Write(All))); } catch (Exception) { }
        }
    }

    /// <summary>로그인 표 — 이 윈도우 계정만 풀 수 있게(DPAPI) 잠가 둔다</summary>
    static class Vault
    {
        static readonly byte[] Salt = Encoding.UTF8.GetBytes("JaicyLab.Desk.session.1");
        const string Name = "session.dat";
        public static string Kind { get; private set; }   // jl_admin · jl_partner
        public static string Token { get; private set; }
        public static bool Partner => Kind == "jl_partner";

        public static void Open()
        {
            var b = Home.Read(Name);
            if (b == null) return;
            try
            {
                var p = Encoding.UTF8.GetString(ProtectedData.Unprotect(b, Salt, DataProtectionScope.CurrentUser)).Split(new[] { '\n' }, 2);
                if (p.Length == 2 && (p[0] == "jl_admin" || p[0] == "jl_partner") && p[1].Length > 0) { Kind = p[0]; Token = p[1]; }
            }
            catch (Exception) { Clear(); }
        }
        public static void Save(string kind, string token)
        {
            Kind = kind; Token = token;
            try { Home.Write(Name, ProtectedData.Protect(Encoding.UTF8.GetBytes(kind + "\n" + token), Salt, DataProtectionScope.CurrentUser)); } catch (Exception e) { Home.Log("로그인 저장 못 함 " + e.GetType().Name); }
        }
        public static void Clear() { Kind = Token = null; try { File.Delete(Path.Combine(Home.Dir, Name)); } catch (Exception) { } }
    }

    sealed class ApiError : Exception
    {
        public readonly int Status;
        public readonly bool Pending;
        public ApiError(int status, string message, bool pending = false) : base(message) { Status = status; Pending = pending; }
        public static ApiError Offline => new ApiError(0, "인터넷 연결을 확인해 주세요.");
    }

    static class Api
    {
        /// <summary>협업 길 — 사내와 파트너가 같은 모양을 쓴다</summary>
        public static string Collab => Vault.Partner ? "/api/partner" : "/api/admin/collab";

        static readonly HttpClient Http = Client();
        static HttpClient Client()
        {
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            ServicePointManager.DefaultConnectionLimit = 8;
            var c = new HttpClient(new HttpClientHandler { UseCookies = false, AllowAutoRedirect = false, AutomaticDecompression = DecompressionMethods.GZip | DecompressionMethods.Deflate }) { Timeout = Timeout.InfiniteTimeSpan };
            c.DefaultRequestHeaders.UserAgent.ParseAdd("JaicyLabDesk/" + App.Version);
            c.DefaultRequestHeaders.Accept.ParseAdd("application/json");
            c.DefaultRequestHeaders.CacheControl = new CacheControlHeaderValue { NoCache = true, NoStore = true };
            return c;
        }

        /// <summary>path 가 '/' 로 시작하면 그대로, 아니면 /api/admin/app/ 아래</summary>
        public static async Task<J> Call(string method, string path, object body = null, int wait = 20)
        {
            if (Vault.Token == null) throw new ApiError(401, "로그인이 필요해요.");
            var req = new HttpRequestMessage(new HttpMethod(method), Site.Url(path.StartsWith("/") ? path : "/api/admin/app/" + path));
            req.Headers.TryAddWithoutValidation("Cookie", Vault.Kind + "=" + Vault.Token);
            if (body != null) req.Content = new StringContent(J.Write(body), Encoding.UTF8, "application/json");
            return (await Send(req, wait)).Item1;
        }

        static async Task<Tuple<J, HttpResponseMessage>> Send(HttpRequestMessage req, int wait)
        {
            HttpResponseMessage res; string text;
            try
            {
                using (var stop = new CancellationTokenSource(wait * 1000))
                {
                    res = await Http.SendAsync(req, HttpCompletionOption.ResponseContentRead, stop.Token);
                    text = Encoding.UTF8.GetString(await res.Content.ReadAsByteArrayAsync());
                }
            }
            catch (Exception) { throw ApiError.Offline; }
            var j = J.Parse(text);
            var code = (int)res.StatusCode;
            if (j["pending"].Bool) throw new ApiError(code, j["error"].Text ?? "팀원 승인을 기다리고 있어요.", true);
            if (code < 200 || code > 299) throw new ApiError(code, j["error"].Text ?? (code >= 500 ? "서버에 문제가 생겼어요. 잠시 후 다시 해 주세요." : "처리하지 못했어요."));
            return Tuple.Create(j, res);
        }

        static async Task<bool> Session(string path, string name, object body)
        {
            var req = new HttpRequestMessage(HttpMethod.Post, Site.Url(path)) { Content = new StringContent(J.Write(body), Encoding.UTF8, "application/json") };
            var r = await Send(req, 20);
            if (r.Item2.Headers.TryGetValues("Set-Cookie", out var all))
                foreach (var c in all)
                {
                    var v = c.Split(';')[0];
                    if (v.StartsWith(name + "=") && v.Length > name.Length + 1) { Vault.Save(name, v.Substring(name.Length + 1)); return true; }
                }
            throw new ApiError(0, "로그인 정보를 받지 못했어요. 다시 시도해 주세요.");
        }

        /// <summary>사내 계정으로 먼저, 아니면 전달받은 계정으로</summary>
        public static async Task Login(string id, string password)
        {
            var body = id.Length == 0 ? Make.D("password", password) : Make.D("id", id, "password", password);
            try { await Session("/api/admin/login", "jl_admin", body); }
            catch (ApiError e) when (e.Status == 401 && !e.Pending && id.Length > 0) { await Session("/api/partner/login", "jl_partner", body); }
        }

        public static async Task SignUp(string id, string password, string name)
        {
            var req = new HttpRequestMessage(HttpMethod.Post, Site.Url("/api/admin/signup")) { Content = new StringContent(J.Write(Make.D("loginId", id, "password", password, "name", name)), Encoding.UTF8, "application/json") };
            await Send(req, 20);
        }

        /// <summary>그림 올리기 — folder = event | avatar | meal</summary>
        public static async Task<string> Upload(BitmapSource image, string folder)
        {
            var form = new MultipartFormDataContent();
            form.Add(new StringContent(folder), "\"folder\"");
            var file = new ByteArrayContent(Pic.Jpeg(image, 1600));
            file.Headers.ContentType = new MediaTypeHeaderValue("image/jpeg");
            form.Add(file, "\"file\"", "\"photo.jpg\"");
            var req = new HttpRequestMessage(HttpMethod.Post, Site.Url("/api/admin/upload")) { Content = form };
            req.Headers.TryAddWithoutValidation("Cookie", Vault.Kind + "=" + Vault.Token);
            return (await Send(req, 60)).Item1["url"].Text ?? throw new ApiError(500, "올리지 못했어요.");
        }

        /// <summary>사진 받기(로그인 표를 붙이지 않는다)</summary>
        public static async Task<byte[]> Bytes(Uri u)
        {
            using (var stop = new CancellationTokenSource(20000)) using (var r = await Http.GetAsync(u, stop.Token)) return r.IsSuccessStatusCode ? await r.Content.ReadAsByteArrayAsync() : null;
        }
    }

    /// <summary>사진 — 한 번 받은 것은 다시 받지 않는다</summary>
    static class Pic
    {
        static readonly Dictionary<string, Task<BitmapSource>> Cache = new Dictionary<string, Task<BitmapSource>>();
        public static Task<BitmapSource> Load(string url, int width)
        {
            if (string.IsNullOrEmpty(url) || !Uri.TryCreate(Site.Origin, url, out var u) || (u.Scheme != "https" && u.Scheme != Site.Origin.Scheme)) return Task.FromResult<BitmapSource>(null);
            var key = width + "|" + u.AbsoluteUri;
            if (!Cache.TryGetValue(key, out var t) || t.IsFaulted || (t.IsCompleted && t.Result == null)) { if (Cache.Count > 400) Cache.Clear(); Cache[key] = t = Get(u, width); }
            return t;
        }
        static async Task<BitmapSource> Get(Uri u, int width)
        {
            try { var b = await Api.Bytes(u); return b == null ? null : Read(b, width); } catch (Exception) { return null; }
        }
        public static BitmapSource Read(byte[] b, int width = 0)
        {
            try
            {
                var i = new BitmapImage();
                i.BeginInit();
                i.CacheOption = BitmapCacheOption.OnLoad;
                if (width > 0) i.DecodePixelWidth = width;
                i.StreamSource = new MemoryStream(b);
                i.EndInit();
                i.Freeze();
                return i;
            }
            catch (Exception) { return null; }
        }
        public static BitmapSource File(string path) { try { return Read(System.IO.File.ReadAllBytes(path)); } catch (Exception) { return null; } }
        public static byte[] Jpeg(BitmapSource s, int max)
        {
            var k = Math.Min(1.0, max / (double)Math.Max(s.PixelWidth, s.PixelHeight));
            BitmapSource o = k < 1 ? new TransformedBitmap(s, new System.Windows.Media.ScaleTransform(k, k)) : s;
            // 투명한 곳은 흰 바탕으로
            var v = new System.Windows.Media.DrawingVisual();
            using (var d = v.RenderOpen()) { var r = new System.Windows.Rect(0, 0, o.PixelWidth, o.PixelHeight); d.DrawRectangle(System.Windows.Media.Brushes.White, null, r); d.DrawImage(o, r); }
            var t = new RenderTargetBitmap(o.PixelWidth, o.PixelHeight, 96, 96, System.Windows.Media.PixelFormats.Pbgra32);
            t.Render(v);
            var e = new JpegBitmapEncoder { QualityLevel = 85 };
            e.Frames.Add(BitmapFrame.Create(t));
            using (var m = new MemoryStream()) { e.Save(m); return m.ToArray(); }
        }
    }
}
