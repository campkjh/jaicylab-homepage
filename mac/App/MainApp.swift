import AppKit
import SwiftUI
import UserNotifications

@main
struct JaicyMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var desk = Desk.shared

    var body: some Scene {
        Window("제이씨랩", id: "main") {
            Root().environment(desk)
                .frame(minWidth: 1080, minHeight: 660)
                .preferredColorScheme(Themes.shared.now.dark ? .dark : .light)
                .tint(C.brand)
                .environment(\.locale, Locale(identifier: "ko_KR"))
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 900)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("새로 만들기") { desk.newItem() }.keyboardShortcut("n")
                Button("찾기") { desk.find() }.keyboardShortcut("f")
            }
            CommandMenu("이동") {
                ForEach(Array(desk.pages.enumerated()), id: \.element) { i, p in
                    Button(p.title) { desk.closeSheet(); desk.page = p }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                }
                Divider()
                Button("새로 고침") { Task { await desk.pulse() }; desk.touch(Desk.allTables) }.keyboardShortcut("r")
            }
            CommandGroup(replacing: .appSettings) { Button("설정…") { desk.page = .settings }.keyboardShortcut(",") }
            CommandGroup(replacing: .help) {}
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private var keys: Any?

    func applicationDidFinishLaunching(_ n: Notification) {
        Themes.shared.dress()
        UNUserNotificationCenter.current().delegate = self
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            // Esc — 한글을 조합 중이면 입력기가 먼저
            // 말풍선(시간 · 날짜)이 떠 있으면 그것만 닫힌다
            if e.keyCode == 53, NSApp.windows.contains(where: { $0.isVisible && String(describing: type(of: $0)).contains("Popover") }) { return e }
            if e.keyCode == 53, (NSApp.keyWindow?.firstResponder as? NSTextView)?.hasMarkedText() != true, Desk.shared.escape() { return nil }
            return e
        }
        for n in [NSWindow.didUpdateNotification, NSWindow.didResizeNotification] {
            NotificationCenter.default.addObserver(forName: n, object: nil, queue: nil) { n in MainActor.assumeIsolated { if let w = n.object as? NSWindow { Self.lights(w) } } }
        }
        #if DEBUG
        Control.start()
        #endif
    }

    /// 창 단추(빨강·노랑·초록)를 왼쪽 판 안, 로고와 같은 줄에 — 판 모서리에 걸치지 않게
    private static var watched: Set<ObjectIdentifier> = []
    private static func lights(_ w: NSWindow) {
        guard w.canBecomeMain, w.styleMask.contains(.fullSizeContentView), !w.styleMask.contains(.fullScreen) else { return }
        let all = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { w.standardWindowButton($0) }
        guard all.count == 3, let bar = all[0].superview?.superview else { return }
        // 밝고 어두운 테마를 오갈 때 시스템이 제자리로 되돌리면 그 즉시 다시 옮긴다
        if watched.insert(ObjectIdentifier(all[0])).inserted {
            for v in [bar, all[0]] {
                v.postsFrameChangedNotifications = true
                NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: v, queue: nil) { [weak w] _ in MainActor.assumeIsolated { if let w { lights(w) } } }
            }
        }
        let x: CGFloat = Themes.shared.now.kind == .plain ? 21 : 28, h: CGFloat = 56
        let box = NSRect(x: 0, y: w.frame.height - h, width: bar.frame.width, height: h)
        if bar.frame != box { bar.frame = box }
        let step = all[1].frame.minX - all[0].frame.minX
        for (i, b) in all.enumerated() {
            let to = NSPoint(x: x + CGFloat(i) * step, y: (h - b.frame.height) / 2)
            if b.frame.origin != to { b.setFrameOrigin(to) }
        }
    }

    /// 창을 닫아도 알림은 계속 온다(독에서 다시 열기 · ⌘Q 로 끝)
    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { show() }
        return true
    }

    private func show() {
        NSApp.activate()
        NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
    }

    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }

    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async {
        let page = r.notification.request.content.userInfo["page"] as? String
        await MainActor.run {
            show()
            if let page = page.flatMap(Page.init), Desk.shared.pages.contains(page) { Desk.shared.closeSheet(); Desk.shared.page = page }
        }
    }
}

extension Desk {
    static let allTables = ["partners", "collab_events", "collab_reports", "collab_handover", "schedule_events", "meal_entries", "schedule_timelines", "event_categories", "timeline_statuses", "projects", "project_tasks", "project_notes", "clients", "client_accounts", "client_contacts", "account_categories", "contracts", "contract_folders", "quick_phrases", "talk_notes", "medinity_quotes", "admin_members", "admin_profiles"]
    func touch(_ tables: [String]) { for t in tables { touch(t) } }
}

// MARK: - 틀

struct Root: View {
    @Environment(Desk.self) private var desk
    var body: some View {
        ZStack {
            Backdrop()
            switch desk.phase {
            case .checking: ProgressView().controlSize(.small)
            case .out: LoginView().transition(.opacity)
            case .ready: Frame().transition(.opacity)
            }
            Overlays()
        }
        .animation(.easeOut(duration: 0.25), value: desk.phase)
        .animation(.easeOut(duration: 0.3), value: Themes.shared.now)
        .task { if desk.phase == .checking { await desk.start() } }
    }
}

private struct Frame: View {
    @Environment(Desk.self) private var desk
    var body: some View {
        let t = Themes.shared.now
        GeometryReader { g in
            let ground = Scenery.height(g.size.height)
            ZStack(alignment: .bottom) {
                if t.kind == .season { Scenery(theme: t.id).id(t.id).frame(height: min(g.size.height, 260)).transition(.opacity) }
                HStack(spacing: 0) {
                    Sidebar(low: g.size.height <= 800)
                    ZStack {
                        switch desk.page {
                        case .home: HomePage()
                        case .schedule: SchedulePage()
                        case .projects: ProjectsPage()
                        case .collab: CollabPage()
                        case .accounts: AccountsPage()
                        case .quotes: QuotesPage()
                        case .contracts: ContractsPage()
                        case .phrases: PhrasesPage()
                        case .settings: SettingsPage()
                        }
                    }
                    .padding(.vertical, 13).padding(.trailing, 13)
                }
                .padding(.bottom, ground > 0 ? ground - 9 : 0)
            }
        }
        .ignoresSafeArea()
    }
}

private struct Sidebar: View {
    let low: Bool
    @Environment(Desk.self) private var desk
    @Namespace private var space
    private let groups: [(String?, [Page])] = [(nil, [.home]), ("일정 · 작업", [.schedule, .projects, .collab]), ("고객 · 계약", [.accounts, .quotes, .contracts]), ("도구", [.phrases, .settings])]

    var body: some View {
        let t = Themes.shared.now, box: CGFloat = low ? 26 : 28
        let content = VStack(alignment: .leading, spacing: 0) {
            Image("JLWordmark").renderingMode(.template).resizable().scaledToFit().frame(height: 18).foregroundStyle(t.kind == .plain ? C.ink : C.brand)
                .padding(.leading, 8).padding(.top, (low ? 42 : 48) + (t.kind == .plain ? 8 : 0)).padding(.bottom, low ? 12 : 16)
            ScrollView {
                VStack(alignment: .leading, spacing: low ? 11 : 18) {
                    ForEach(groups.indices, id: \.self) { n in
                        VStack(alignment: .leading, spacing: 2) {
                            if let name = groups[n].0 { Text(name).font(.system(size: 12, weight: .medium)).foregroundStyle(C.muted).padding(.leading, 8).padding(.bottom, 4) }
                            ForEach(groups[n].1.filter(desk.pages.contains)) { p in row(p, box) }
                        }
                    }
                }
                .animation(.timingCurve(0.22, 0.8, 0.2, 1, duration: 0.32), value: desk.page)
            }
            .scrollIndicators(.never)
            HStack(spacing: 10) {
                Button { desk.page = .settings } label: {
                    HStack(spacing: 10) {
                        Avatar(name: desk.me, url: desk.avatar, size: 32)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(desk.me).font(.system(size: 14, weight: .semibold)).foregroundStyle(C.ink)
                            if let p = desk.position { Text(p).font(.system(size: 12)).foregroundStyle(C.muted) }
                        }
                        .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                IconButton(icon: "AdmExit", help: "로그아웃", size: 16, box: 32, tint: C.soft, glass: t.kind == .plain) { desk.confirm("로그아웃할까요?", yes: "로그아웃", danger: false) { desk.leave() } }
            }
            .padding(.horizontal, 6).padding(.top, 10)
        }
        .padding(.leading, 16).padding(.trailing, 14).padding(.bottom, 14)
        if t.kind == .plain {
            content.frame(width: 242).frame(maxHeight: .infinity)
        } else {
            // 색 있는 테마는 왼쪽 메뉴도 떠 있는 판
            Panel { content }.frame(width: 236).padding(13)
        }
    }

    private func row(_ p: Page, _ box: CGFloat) -> some View {
        let on = desk.page == p, dark = Themes.shared.now.dark
        return Button { desk.page = p } label: {
            HStack(spacing: 10) {
                Group { if let i = Themes.art("menu/\(p.rawValue).svg") { Image(nsImage: i).resizable().scaledToFit() } }
                    .frame(width: 18, height: 18).frame(width: box, height: box)
                    .background(dark ? Color.white.opacity(0.09) : C.hex(p.tint), in: rr(7))
                Text(p.title).font(.system(size: 14, weight: on ? .semibold : .medium)).foregroundStyle(on ? C.ink : C.soft)
                Spacer(minLength: 0)
            }
            .padding(.leading, 6).padding(.trailing, 8).frame(height: box + 10)
            .background { if on { rr(12).fill(C.on).matchedGeometryEffect(id: "row", in: space) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowStyle(radius: 12))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - 창 안 팝업 · 알림글

private struct Overlays: View {
    @Environment(Desk.self) private var desk
    var body: some View {
        ZStack {
            if let s = desk.sheet {
                dim { desk.closeSheet() }
                s.content.id(s.id)
                    .frame(maxWidth: s.width)
                    .background(C.sheet, in: rr(24)).clipShape(rr(24))
                    .shadow(color: .black.opacity(0.22), radius: 34, y: 18)
                    .padding(.vertical, 36).padding(.horizontal, 24)
                    .transition(.scale(scale: 0.97).combined(with: .opacity))
            }
            if let a = desk.ask {
                dim { desk.ask = nil }
                AskView(ask: a).id(a.id).transition(.scale(scale: 0.95).combined(with: .opacity))
            }
            if let t = desk.toast {
                HStack(spacing: 8) {
                    Icon(t.bad ? "AdmInfo" : "AdmCheckCircle", 16).foregroundStyle(t.bad ? C.red : C.brand)
                    Text(t.text).font(.system(size: 14, weight: .medium)).foregroundStyle(C.ink)
                    if let undo = t.undo {
                        Button { desk.toast = nil; undo() } label: { Text("되돌리기").font(.system(size: 14, weight: .bold)).foregroundStyle(C.ink).padding(.leading, 12).frame(height: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18).frame(height: 44)
                .glass(Capsule(), press: t.undo != nil)
                .frame(maxHeight: .infinity, alignment: .top).padding(.top, 20)
                .transition(.move(edge: .top).combined(with: .opacity))
                .allowsHitTesting(t.undo != nil)
            }
        }
        .animation(.spring(duration: 0.28, bounce: 0.12), value: desk.sheet?.id)
        .animation(.spring(duration: 0.25, bounce: 0.12), value: desk.ask?.id)
        .animation(.spring(duration: 0.35, bounce: 0.2), value: desk.toast)
    }

    private func dim(_ tap: @escaping () -> Void) -> some View {
        Color.black.opacity(Themes.shared.now.dark ? 0.42 : 0.2).ignoresSafeArea().contentShape(Rectangle()).onTapGesture(perform: tap).transition(.opacity)
    }
}

private struct AskView: View {
    let ask: Desk.Ask
    @Environment(Desk.self) private var desk
    @State private var values: [String] = []
    @FocusState private var at: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(ask.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(C.ink).fixedSize(horizontal: false, vertical: true)
            if let m = ask.message { Text(m).font(.system(size: 14)).foregroundStyle(C.soft).lineSpacing(3).padding(.top, 8).fixedSize(horizontal: false, vertical: true) }
            if !values.isEmpty {
                VStack(spacing: 8) {
                    ForEach(values.indices, id: \.self) { i in
                        TextField("", text: $values[i], prompt: Text(ask.fields[i].placeholder).foregroundStyle(C.muted))
                            .textFieldStyle(.plain).font(.system(size: 14)).foregroundStyle(C.ink).focused($at, equals: i)
                            .padding(.horizontal, 14).frame(height: 44).look(.box, focused: at == i, over: false)
                            .onSubmit { if i + 1 < values.count { at = i + 1 } else { go() } }
                    }
                }
                .padding(.top, 16)
            }
            HStack(spacing: 8) {
                Button("취소") { desk.ask = nil }.buttonStyle(MainButton(height: 36)).keyboardShortcut(.cancelAction)
                Button(ask.confirm, action: go).buttonStyle(MainButton(danger: ask.danger, height: 36)).keyboardShortcut(.defaultAction)
            }
            .frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 20)
        }
        .environment(\.onGlass, true)
        .padding(22).frame(width: 380).modifier(AlertFace())
        .onAppear { values = ask.fields.map(\.value); if !values.isEmpty { DispatchQueue.main.async { at = 0 } } }
    }

    private func go() {
        let v = values
        desk.ask = nil
        ask.action(v)
    }
}

/// 확인 창 바탕 — 시스템 유리(글이 잘 읽히게 판 색을 얹는다)
private struct AlertFace: ViewModifier {
    func body(content: Content) -> some View {
        content.glass(rr(26), tint: C.sheet.opacity(0.72), press: false).shadow(color: .black.opacity(0.18), radius: 34, y: 18)
    }
}

// MARK: - 로그인

struct LoginView: View {
    @Environment(Desk.self) private var desk
    @State private var signing = false
    @State private var id = ""
    @State private var password = ""
    @State private var name = ""
    @State private var busy = false

    var body: some View {
        ZStack(alignment: .bottom) {
            if Themes.shared.now.kind == .season { Scenery(theme: Themes.shared.now.id).frame(height: 260).ignoresSafeArea() }
            VStack(spacing: 0) {
                Image("JLWordmark").renderingMode(.template).resizable().scaledToFit().frame(height: 26).foregroundStyle(Themes.shared.now.kind == .plain ? C.ink : C.brand).padding(.bottom, 32)
                VStack(spacing: 10) {
                    if signing { Input(placeholder: "이름", text: $name, submit: go) }
                    Input(placeholder: "아이디", text: $id, submit: go)
                    Input(placeholder: "비밀번호", text: $password, secure: true, submit: go)
                    Button(action: go) {
                        ZStack { if busy { ProgressView().controlSize(.small) } else { Text(signing ? "가입 신청" : "로그인") } }.frame(maxWidth: .infinity)
                    }
                    .buttonStyle(MainButton(height: 48)).padding(.top, 6)
                    if !signing {
                        Button { social() } label: { Text("카카오로 로그인").frame(maxWidth: .infinity) }.buttonStyle(MainButton(height: 48))
                    }
                }
                .disabled(busy)
                Button(signing ? "로그인으로" : "가입 신청") { withAnimation(.easeOut(duration: 0.2)) { signing.toggle() } }
                    .buttonStyle(.plain).font(.system(size: 13)).foregroundStyle(C.muted).padding(.top, 20)
            }
            .frame(width: 320).frame(maxHeight: .infinity).padding(.bottom, 60)
        }
    }

    private func go() {
        guard !busy, !password.isEmpty, !signing || (!id.isEmpty && !name.isEmpty) else { return }
        work {
            if signing {
                try await API.signUp(id: id.trimmingCharacters(in: .whitespaces), password: password, name: name.trimmingCharacters(in: .whitespaces))
                signing = false
                password = ""
                desk.say("신청했어요. 승인되면 로그인할 수 있어요")
            } else {
                try await API.login(id: id.trimmingCharacters(in: .whitespaces), password: password)
                password = ""
                await desk.enter()
            }
        }
    }

    private func social() { work { try await API.kakao(); await desk.enter() } }

    private func work(_ job: @escaping () async throws -> Void) {
        busy = true
        Task {
            do { try await job() } catch { desk.handle(error) }
            busy = false
        }
    }
}
