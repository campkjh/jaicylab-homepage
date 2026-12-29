using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Web.Script.Serialization;

namespace JaicyDesk
{
    /// <summary>서버 답 하나 — 없는 칸을 읽어도 죽지 않는다</summary>
    public sealed class J
    {
        public readonly object Raw;
        public static readonly J None = new J(null);
        public J(object raw) { Raw = raw; }

        static JavaScriptSerializer Tool() => new JavaScriptSerializer { MaxJsonLength = int.MaxValue, RecursionLimit = 200 };
        public static J Parse(string s) { try { return new J(Tool().DeserializeObject(s)); } catch (Exception) { return None; } }
        public static string Write(object o) => Tool().Serialize(o);

        public Dictionary<string, object> Obj => Raw as Dictionary<string, object> ?? new Dictionary<string, object>();
        public J this[string k] => Raw is Dictionary<string, object> d && d.TryGetValue(k, out var v) ? new J(v) : None;
        public J this[int i] { get { var a = Arr; return i >= 0 && i < a.Count ? a[i] : None; } }
        public List<J> Arr => Raw is IEnumerable e && !(Raw is string) && !(Raw is IDictionary) ? e.Cast<object>().Select(x => new J(x)).ToList() : new List<J>();

        public bool Has => Raw != null;
        public string Str => Raw == null ? "" : Raw as string ?? (Raw is bool b ? (b ? "true" : "false") : Convert.ToString(Raw, CultureInfo.InvariantCulture));
        /// <summary>빈 글이면 null</summary>
        public string Text { get { var s = Str; return s.Length == 0 ? null : s; } }
        public double Num
        {
            get
            {
                if (Raw is string s) return double.TryParse(s, NumberStyles.Any, CultureInfo.InvariantCulture, out var v) ? v : 0;
                try { return Raw == null ? 0 : Convert.ToDouble(Raw, CultureInfo.InvariantCulture); } catch (Exception) { return 0; }
            }
        }
        public long Long => (long)Num;
        public int Int => (int)Num;
        public bool Bool => Raw is bool b && b;
        public int Id => this["id"].Int;

        /// <summary>몇 칸만 바꾼 새 자료</summary>
        public J With(params object[] kv)
        {
            var d = new Dictionary<string, object>(Obj);
            for (var i = 0; i + 1 < kv.Length; i += 2) d[(string)kv[i]] = kv[i + 1];
            return new J(d);
        }
        public string Same => Write(Raw);
    }

    static class Make
    {
        /// <summary>보낼 칸들: D("name", v, "id", 3)</summary>
        public static Dictionary<string, object> D(params object[] kv)
        {
            var d = new Dictionary<string, object>();
            for (var i = 0; i + 1 < kv.Length; i += 2) d[(string)kv[i]] = kv[i + 1];
            return d;
        }
    }
}
