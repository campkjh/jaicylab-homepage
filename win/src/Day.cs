using System;
using System.Globalization;
using System.Linq;

namespace JaicyDesk
{
    /// <summary>날짜는 전부 'YYYY-MM-DD' 글자</summary>
    static class Day
    {
        static readonly CultureInfo Inv = CultureInfo.InvariantCulture;
        public static readonly string[] Names = { "일", "월", "화", "수", "목", "금", "토" };
        public static string Today => DateTime.UtcNow.AddHours(9).ToString("yyyy-MM-dd", Inv);
        public static DateTime? Date(string s) => DateTime.TryParseExact(s, "yyyy-MM-dd", Inv, DateTimeStyles.None, out var d) ? d : (DateTime?)null;
        public static string Iso(DateTime d) => d.ToString("yyyy-MM-dd", Inv);
        public static string Add(string s, int n) => Date(s) is DateTime d ? Iso(d.AddDays(n)) : s;
        public static int Diff(string a, string b) => Date(a) is DateTime x && Date(b) is DateTime y ? (int)(y - x).TotalDays : 0;
        public static int Weekday(string s) => Date(s) is DateTime d ? (int)d.DayOfWeek : 0;
        public static string Monday(string s) => Add(s, -((Weekday(s) + 6) % 7));
        static int[] P(string s) => (s ?? "").Split('-').Select(x => int.TryParse(x, out var n) ? n : 0).ToArray();
        public static string Short(string s) { var p = P(s); return p.Length == 3 ? p[1] + "." + p[2] : s; }
        public static string Long(string s) { var p = P(s); return p.Length == 3 ? $"{p[0]}년 {p[1]}월 {p[2]}일 ({Names[Weekday(s)]})" : s; }
        public static string Word(string s) { var p = P(s); return p.Length == 3 ? (string.CompareOrdinal(s, 0, Today, 0, 4) == 0 ? "" : p[0] + "년 ") + $"{p[1]}월 {p[2]}일" : s; }
        public static string Month(string s) { var p = P(s); return p.Length == 3 ? $"{p[1]}월 {p[2]}일" : s; }
        public static string Ym(string s) => s.Length >= 7 ? s.Substring(0, 7) : s;
        public static string YmTitle(string ym) { var p = P(ym); return p.Length == 2 ? $"{p[0]}년 {p[1]}월" : ym; }
        public static string Shift(string ym, int n) { var p = P(ym); if (p.Length != 2) return ym; var m = p[0] * 12 + p[1] - 1 + n; return $"{m / 12:0000}-{m % 12 + 1:00}"; }
        public static int Num(string s) => P(s).LastOrDefault();
        /// <summary>그 달 달력 첫 칸(일요일)과 주 수</summary>
        public static (string start, int weeks) Grid(string ym)
        {
            var first = ym + "-01";
            var lead = Weekday(first);
            return (Add(first, -lead), (int)Math.Ceiling((lead + Diff(first, Shift(ym, 1) + "-01")) / 7.0));
        }
        public static string FirstWorkday(int year) { var d = year + "-01-02"; while (Weekday(d) == 0 || Weekday(d) == 6) d = Add(d, 1); return d; }
        public static bool Before(string a, string b) => string.CompareOrdinal(a, b) < 0;
    }

    /// <summary>서버 시각(ISO) → 서울 시간 글자</summary>
    static class Clock
    {
        static string To(string s, string f) => DateTimeOffset.TryParse(s, CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out var d) ? d.ToOffset(TimeSpan.FromHours(9)).ToString(f, CultureInfo.InvariantCulture) : s;
        public static string Full(string s) => To(s, "M.d HH:mm");
        public static string Date(string s) => To(s, "yyyy-MM-dd");
        public static string Time(string s) => To(s, "HH:mm");
        public static string Span(int sec)
        {
            if (sec < 60) return sec <= 0 ? "0분" : "1분 미만";
            int h = sec / 3600, m = (int)Math.Round(sec % 3600 / 60.0);
            return h > 0 && m > 0 ? $"{h}시간 {m}분" : h > 0 ? h + "시간" : m + "분";
        }
        public static string Won(long n) => n.ToString("#,0", CultureInfo.InvariantCulture) + "원";
    }
}
