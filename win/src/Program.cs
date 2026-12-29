using System;
using System.Reflection;
using System.Threading;
using System.Windows;
using System.Windows.Threading;

namespace JaicyDesk
{
    static class Program
    {
        const string Name = "JaicyLab.Desk.1";
        [STAThread]
        static int Main(string[] args)
        {
            // 하나만 켠다 — 다시 켜면 떠 있는 창을 앞으로. --quit 은 켜져 있는 것을 끈다(설치·지우기 전에)
            var quit = Array.IndexOf(args, "--quit") >= 0;
            using (var one = new Mutex(true, "Local\\" + Name, out var first))
            using (var show = new EventWaitHandle(false, EventResetMode.AutoReset, "Local\\" + Name + ".show"))
            using (var stop = new EventWaitHandle(false, EventResetMode.AutoReset, "Local\\" + Name + ".quit"))
            {
                if (quit)
                {
                    if (first) return 0;
                    stop.Set();
                    try { if (one.WaitOne(8000)) one.ReleaseMutex(); } catch (AbandonedMutexException) { }
                    return 0;
                }
                if (!first) { show.Set(); return 0; }
                stop.Reset();
                var app = new App(args);
                ThreadPool.RegisterWaitForSingleObject(show, (s, t) => app.Dispatcher.BeginInvoke(new Action(() => Shell.Now?.Front())), null, -1, false);
                ThreadPool.RegisterWaitForSingleObject(stop, (s, t) => app.Dispatcher.BeginInvoke(new Action(() => app.Shutdown())), null, -1, false);
                var code = app.Run();
                GC.KeepAlive(one);
                return code;
            }
        }
    }

    sealed class App : Application
    {
        public static readonly string Version = Find();
        static string Find() { var v = Assembly.GetExecutingAssembly().GetName().Version; return v.Major + "." + v.Minor + "." + v.Build; }
        readonly string[] _args;
        DateTime _told;
        public App(string[] args)
        {
            _args = args;
            ShutdownMode = ShutdownMode.OnMainWindowClose;
            DispatcherUnhandledException += (s, e) =>
            {
                // 뜻밖의 오류로 창이 사라지지 않게 — 적어 두고 알린다
                Home.Log(e.Exception.ToString());
                e.Handled = Shell.Now != null && Shell.Now.IsLoaded;
                if (e.Handled && DateTime.Now - _told > TimeSpan.FromSeconds(5)) { _told = DateTime.Now; Shell.Now.Say("처리하지 못했어요.", true); }
            };
        }
        protected override void OnStartup(StartupEventArgs e)
        {
            base.OnStartup(e);
            Resources.MergedDictionaries.Add(Look.Styles());
            Vault.Open();
            var w = new Shell();
            MainWindow = w;
            w.Show();
            Updater.SetUp();
#if DEBUG
            Control.Start(_args);
#endif
        }
        protected override void OnExit(ExitEventArgs e) { News.Close(); base.OnExit(e); }
    }
}
