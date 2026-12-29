using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using Forms = System.Windows.Forms;

namespace JaicyDesk
{
    /// <summary>다른 팀원이 올린 새 일정 · 식단 · 견적 요청을 윈도우 알림으로</summary>
    static class News
    {
        static string _me = "";
        static readonly Dictionary<string, int> Top = new Dictionary<string, int>();
        static Forms.NotifyIcon _tray;
        static string _to;

        public static void Reset(string me)
        {
            _me = me; Top.Clear();
            if (_tray != null || Vault.Partner) return;
            _tray = new Forms.NotifyIcon { Icon = new System.Drawing.Icon(Application.GetResourceStream(new Uri("pack://application:,,,/JaicyLab;component/app.ico")).Stream), Text = "제이씨랩", Visible = true };
            _tray.MouseClick += (s, e) => { if (e.Button == Forms.MouseButtons.Left) Shell.Now?.Front(); };
            _tray.BalloonTipClicked += (s, e) => { Shell.Now?.Front(); if (_to != null && Shell.Now?.Asking == false) Shell.Now.Go(_to); };
        }
        public static void Close() { if (_tray == null) return; _tray.Visible = false; _tray.Dispose(); _tray = null; }

        public static async Task Check(string[] tables)
        {
            if (tables.Contains("schedule_events") || tables.Contains("meal_entries"))
            {
                var ym = Day.Ym(Day.Today);
                var events = new Dictionary<int, J>(); var meals = new Dictionary<int, J>();
                foreach (var m in new[] { ym, Day.Shift(ym, 1) })
                    foreach (var c in (await Api.Call("GET", "schedule/month?ym=" + m))["month"]["cells"].Arr)
                    {
                        foreach (var e in c["events"].Arr) events[e.Id] = e;
                        foreach (var e in c["meals"].Arr) meals[e.Id] = e;
                    }
                Tell("event", "schedule", "새 일정", events, "updated_by", e => Day.Short(e["event_date"].Str) + " " + e["title"].Str);
                Tell("meal", "schedule", "새 식단", meals, "created_by", e => Day.Short(e["meal_date"].Str) + " " + e["title"].Str);
            }
            if (tables.Contains("medinity_quotes"))
                Tell("quote", "quotes", "새 견적 요청", (await Api.Call("GET", "quotes"))["quotes"].Arr.GroupBy(x => x.Id).ToDictionary(g => g.Key, g => g.First()), null, q => string.Join(" · ", new[] { q["title"].Text ?? q["clinic_name"].Text ?? q["contact_name"].Text, Clock.Won(q["total"].Long) }.Where(x => x != null)));
        }

        static void Tell(string kind, string page, string title, Dictionary<int, J> rows, string by, Func<J, string> text)
        {
            var best = rows.Count == 0 ? 0 : rows.Keys.Max();
            var known = Top.TryGetValue(kind, out var last);
            Top[kind] = Math.Max(last, best);
            if (!known || _tray == null) return;
            var news = rows.Where(r => r.Key > last && (by == null || r.Value[by].Str != _me)).OrderBy(r => r.Key).ToList();
            if (news.Count == 0) return;
            _to = page;
            _tray.ShowBalloonTip(5000, news.Count > 1 ? title + " " + news.Count + "건" : title, string.Join("\n", news.Take(3).Select(r => text(r.Value))), Forms.ToolTipIcon.None);
        }
    }
}
