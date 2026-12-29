import AppKit
import SwiftUI
import UniformTypeIdentifiers
import Vision

struct AccountsPage: View {
    private enum Open: Equatable {
        case account(Int), new, folder(Int), newFolder
        var key: String {
            switch self {
            case .account(let id): "a\(id)"
            case .new: "new"
            case .folder(let id): "f\(id)"
            case .newFolder: "nf"
            }
        }
    }

    @Environment(Desk.self) private var desk
    private let work = Work.shared
    @State private var tab = "all"
    @State private var scope: Scope = .all
    @State private var query = ""
    @State private var open: Open?
    /// AI 가 방금 넣은 줄
    @State private var fresh: Set<Int> = []
    @State private var jump: Int?
    @State private var aimed = false
    @State private var shots: [NSImage] = []
    @State private var bar: CGFloat = 44

    private var folder: Int? { if case .folder(let f) = scope { f } else { nil } }
    private var tabs: [TabItem] {
        let used = Set(work.accounts.map(\.category))
        return [TabItem(id: "all", label: "전체")] + work.categories.filter { used.contains($0.key) }.map { TabItem(id: $0.key, label: $0.label) }
    }
    private var names: [Int: String] { Dictionary(work.clients.map { ($0.id, $0.name) }) { a, _ in a } }
    private var icons: [Int: String] { Dictionary(work.clients.compactMap { f in f.icon.map { (f.id, $0) } }) { a, _ in a } }
    private var rows: [Account] {
        let q = query.trimmingCharacters(in: .whitespaces), names = names
        let order = Dictionary(work.clients.enumerated().map { ($1.id, $0) }) { a, _ in a }
        return work.accounts.filter { a in
            (tab == "all" || a.category == tab) && (folder == nil || a.folder == folder)
                && (q.isEmpty || "\(names[a.folder] ?? "") \(work.label(a)) \(a.username) \(a.url) \(a.memo)".localizedCaseInsensitiveContains(q))
        }
        .sorted { (order[$0.folder] ?? 0, $0.id) < (order[$1.folder] ?? 0, $1.id) }
    }

    var body: some View {
        let rows = rows, names = names, icons = icons
        Board(title: "계정", tabs: tabs, tab: tab, pick: { tab = $0 }, open: open?.key, close: close) {
            Button("새 계정", action: create).buttonStyle(MainButton())
        } rail: {
            RailGroup(title: "찾기") { SearchBox(placeholder: "폴더 · 아이디 · 메모", text: $query) }
            FolderRail(kind: .account, scope: $scope, add: { open = .newFolder }) { id, to in if let to { work.moveAccount(id, to: to) } }
        } main: {
            ZStack(alignment: .bottom) {
                ListPane(count: rows.count, empty: "계정이 없어요", loading: !work.loaded, bottom: bar + 86, jump: jump) {
                    if let folder { TextButton(label: "폴더 고치기", size: 13) { open = .folder(folder) } }
                } head: {
                    Cell(width: .part(0.3)) { Text("폴더") }
                    Cell { Text("아이디") }
                    Cell { Text("비밀번호") }
                    Cell(width: .part(0.22), rank: 3) { Text("메모") }
                } rows: {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { n, a in row(a, n, names[a.folder] ?? "", icons[a.folder]) }
                }
                // 아래에 떠 있는 칸 뒤로 줄이 비치지 않게 흐려진다
                .mask { VStack(spacing: 0) { Rectangle(); LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 52); Color.clear.frame(height: bar + 6) } }
                AskBar(folder: folder, shots: $shots, done: landed).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in withAnimation(.easeOut(duration: 0.2)) { bar = h } }
                    .padding(.horizontal, 24).padding(.bottom, 18)
            }
        } detail: {
            switch open {
            case .account(let id):
                if let a = work.accounts.first(where: { $0.id == id }) { AccountDetail(a: a, close: close) } else { Loading().frame(maxHeight: .infinity) }
            case .new: NewAccount(folder: folder ?? work.clients.first?.id ?? 0, close: close) { open = .account($0) }
            case .folder(let id):
                if let f = work.clients.first(where: { $0.id == id }) { FolderDetail(folder: f, close: close) { scope = .all; open = nil } }
            case .newFolder: FolderDetail(folder: nil, close: close) { scope = .all; open = nil } made: { scope = .folder($0); open = .new }
            case nil: EmptyView()
            }
        }
        .onDrop(of: [.image, .fileURL], isTargeted: $aimed) { take($0) }
        .overlay { if aimed { rr(20).strokeBorder(C.brand, lineWidth: 2).padding(.vertical, 1).allowsHitTesting(false) } }
        .live(Work.tables) { await work.load() }
        .onChange(of: desk.newTick) { create() }
    }

    private func row(_ a: Account, _ n: Int, _ name: String, _ icon: String?) -> some View {
        ListRow(on: open == .account(a.id), fresh: fresh.contains(a.id), order: n, action: { fresh.remove(a.id); open = open == .account(a.id) ? nil : .account(a.id) }) {
            Cell(width: .part(0.3)) {
                HStack(spacing: 0) {
                    RowAvatar(name: name, icon: icon)
                    TwoLine(title: name, sub: work.label(a))
                }
            }
            Cell { Text(a.username.isEmpty ? "—" : a.username).cellText(.medium, a.username.isEmpty ? C.muted : nil) }
            Cell { Text(a.password.isEmpty ? "—" : a.password).font(.system(size: 13, design: .monospaced)).foregroundStyle(a.password.isEmpty ? C.muted : C.ink) }
            Cell(width: .part(0.22), rank: 3) { Text(a.memo.isEmpty ? a.url : a.memo.replacingOccurrences(of: "\n", with: " ")).font(.system(size: 13.5)).foregroundStyle(C.muted) }
        }
        .id(a.id)
        .draggable("row:\(a.id)") { Text("\(work.label(a)) \(a.username)").font(.system(size: 13, weight: .medium)).padding(8) }
        .contextMenu {
            MenuItems(items: [
                Item(title: "아이디 복사", symbol: "doc.on.doc") { desk.copy(a.username, "아이디") },
                Item(title: "비밀번호 복사", symbol: "key") { desk.copy(a.password, "비밀번호", secret: true) },
            ] + (a.url.isEmpty ? [] : [Item(title: "사이트 열기", symbol: "safari") { openLink(a.url) }]) + [
                Item(title: "폴더 옮기기", symbol: "folder", children: work.clients.map { f in Item(title: f.name, on: f.id == a.folder) { work.moveAccount(a.id, to: f.id) } }),
                .divider,
                Item(title: "삭제", symbol: "trash", danger: true) { work.removeAccount(a) { if open == .account(a.id) { open = nil } } },
            ])
        }
    }

    private func close() { NSApp.keyWindow?.makeFirstResponder(nil); open = nil }
    private func create() { open = work.loaded && work.clients.isEmpty ? .newFolder : .new }

    private func take(_ all: [NSItemProvider]) -> Bool {
        let ok = all.filter { $0.canLoadObject(ofClass: NSImage.self) }
        for p in ok { _ = p.loadObject(ofClass: NSImage.self) { i, _ in if let i = i as? NSImage { DispatchQueue.main.async { shots = Array((shots + [i]).prefix(6)) } } } }
        return !ok.isEmpty
    }

    /// AI 가 넣은 뒤 — 새 줄이 보이게 하고 되돌리기를 띄운다
    private func landed(_ j: AdmJSON) {
        let added = j["added"].array, ids = added.compactMap { $0["id"].int }
        guard !ids.isEmpty else { return }
        Task {
            await work.load()
            query = ""
            tab = "all"
            if let folder, !added.contains(where: { $0["client_id"].int == folder }) { scope = .all }
            withAnimation(.easeOut(duration: 0.25)) { fresh = Set(ids) }
            try? await Task.sleep(for: .milliseconds(120))
            jump = ids.first
            var seen: [String] = []
            for f in added.map({ $0["folder"].str }) where !seen.contains(f) { seen.append(f) }
            desk.say("\(seen.joined(separator: " · "))에 \(ids.count)개 넣었어요") {
                work.send("POST", "accounts/unsort", ["ids": ids, "made": j["made"].array.compactMap(\.int)])
                fresh = []
                open = nil
            }
        }
    }
}

// MARK: - 상세

private struct AccountDetail: View {
    let a: Account
    let close: () -> Void
    @Environment(Desk.self) private var desk
    private let work = Work.shared
    private let mono = Font.system(size: 14, weight: .medium, design: .monospaced)
    /// 지운 종류가 붙은 옛 계정도 이름이 보이게
    private var kinds: [(key: String, label: String)] { work.categories.contains { $0.key == a.category } ? work.categories : [(a.category, a.label)] + work.categories }

    var body: some View {
        DetailPane(title: "계정", state: work.busy ? "저장 중" : nil, close: close) {
            IconButton(icon: "AdmBin", help: "계정 삭제", size: 15, box: 32, tint: C.soft, overTint: C.red, glass: true) { work.removeAccount(a, then: close) }
        } content: {
            HStack(spacing: 8) {
                Labeled(label: "폴더") { SelectBox(options: work.clients.map { ("\($0.id)", $0.name) }, current: "\(a.folder)") { work.moveAccount(a.id, to: Int($0) ?? a.folder) } }
                Labeled(label: "종류") { SelectBox(options: kinds, current: a.category) { work.saveAccount(a, "category", $0) } }
            }
            Labeled(label: "아이디") { AutoField(value: a.username) { work.saveAccount(a, "username", $0) } }
            Labeled(label: "비밀번호") { AutoField(value: a.password, font: mono) { work.saveAccount(a, "password", $0) } }
            Labeled(label: "주소") {
                HStack(spacing: 8) {
                    AutoField(value: a.url) { work.saveAccount(a, "url", $0) }
                    if !a.url.isEmpty { IconButton(icon: "AdmOpen", help: "사이트 열기", size: 14, box: 44, tint: C.soft, glass: true) { openLink(a.url) } }
                }
            }
            Labeled(label: "메모") { AutoText(value: a.memo, minHeight: 104) { work.saveAccount(a, "memo", $0) } }
        } foot: {
            FootButton(label: "아이디 복사") { desk.copy(a.username, "아이디") }
            FootButton(label: "비밀번호 복사") { desk.copy(a.password, "비밀번호", secret: true) }
        }
    }
}

private struct NewAccount: View {
    @State var folder: Int
    let close: () -> Void
    let made: (Int) -> Void
    private let work = Work.shared
    @State private var kind = ""
    @State private var user = ""
    @State private var pass = ""
    @State private var url = ""
    @State private var memo = ""
    @FocusState private var note: Bool

    var body: some View {
        DetailPane(title: "새 계정", close: close) {} content: {
            HStack(spacing: 8) {
                Labeled(label: "폴더") { SelectBox(options: work.clients.map { ("\($0.id)", $0.name) }, current: "\(folder)") { folder = Int($0) ?? folder } }
                Labeled(label: "종류") { SelectBox(options: work.categories.isEmpty ? [("etc", "기타")] : work.categories, current: kind) { kind = $0 } }
            }
            Labeled(label: "아이디") { Input(placeholder: "", text: $user, submit: add) }
            Labeled(label: "비밀번호") { Input(placeholder: "", text: $pass, submit: add) }
            Labeled(label: "주소") { Input(placeholder: "", text: $url, submit: add) }
            Labeled(label: "메모") { Area(text: $memo, lines: 4...10) }
        } foot: { FootButton(label: "추가", disabled: user.isEmpty && pass.isEmpty, action: add) }
        .onAppear { if kind.isEmpty { kind = work.categories.first?.key ?? "etc" } }
    }

    private func add() {
        guard folder != 0, !(user.isEmpty && pass.isEmpty) else { return }
        work.send("POST", "clients/\(folder)/accounts", ["category": kind, "username": user, "password": pass, "url": url, "memo": memo]) { j in if let id = j["id"].int { made(id) } else { close() } }
    }
}

private struct FolderDetail: View {
    let folder: Folder?
    let close: () -> Void
    let removed: () -> Void
    var made: (Int) -> Void = { _ in }
    private let work = Work.shared
    @State private var name = ""
    @State private var icon: String?

    var body: some View {
        DetailPane(title: folder == nil ? "새 폴더" : "폴더", state: folder != nil && work.busy ? "저장 중" : nil, close: close) {
            if let folder { IconButton(icon: "AdmBin", help: "폴더 삭제", size: 15, box: 32, tint: C.soft, overTint: C.red, glass: true) { work.removeFolder(.account, folder, then: removed) } }
        } content: {
            MarkField(name: folder?.name ?? trimmed, icon: folder == nil ? icon : folder?.icon, pick: { v in if let folder { work.mark(folder, v) } else { icon = v } }) {
                Labeled(label: "이름") {
                    if let folder { AutoField(value: folder.name) { work.rename(.account, folder, to: $0) } } else { Input(placeholder: "", text: $name, submit: add) }
                }
            }
        } foot: { FootButton(label: folder == nil ? "추가" : "닫기", disabled: folder == nil && trimmed.isEmpty) { folder == nil ? add() : close() } }
    }
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func add() {
        guard !trimmed.isEmpty else { return }
        work.send("POST", "clients", ["name": trimmed, "icon": icon ?? ""]) { j in if let id = j["id"].int { Task { await work.load(); made(id) } } }
    }
}

// MARK: - 아래에 떠 있는 AI 칸

private struct AskBar: View {
    let folder: Int?
    @Binding var shots: [NSImage]
    let done: (AdmJSON) -> Void
    @Environment(Desk.self) private var desk
    @State private var text = ""
    @State private var busy = false
    @State private var keys: Any?
    /// 넣자마자 줄이고 글자를 읽어 둔다(보낼 때 기다리지 않게)
    @State private var made: [ObjectIdentifier: Task<(Data, String)?, Never>] = [:]
    @FocusState private var focused: Bool
    private var ready: Bool { !busy && (!shots.isEmpty || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !shots.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(Array(shots.enumerated()), id: \.offset) { n, i in
                            Image(nsImage: i).resizable().scaledToFill().frame(width: 64, height: 64).clipShape(rr(8))
                                .overlay(alignment: .topTrailing) {
                                    Button { shots.remove(at: n) } label: { Icon("AdmX", 9).foregroundStyle(.white).frame(width: 20, height: 20).background(.black.opacity(0.6), in: Circle()) }
                                        .buttonStyle(.plain).padding(4).accessibilityLabel("사진 빼기")
                                }
                        }
                    }
                }
                .scrollIndicators(.never)
            }
            HStack(alignment: .bottom, spacing: 6) {
                IconButton(icon: "AdmPlus", help: "사진 넣기", size: 18, box: 32, tint: C.soft) { choosePictures { add($0) } }.disabled(busy)
                TextField("", text: $text, prompt: Text("아이디·비밀번호를 대충 붙여 넣으세요").foregroundStyle(C.muted), axis: .vertical)
                    .textFieldStyle(.plain).font(.system(size: 15)).foregroundStyle(C.ink).lineLimit(1...8).focused($focused)
                    .onSubmit(send).disabled(busy).frame(minHeight: 32)
                Button(action: send) {
                    ZStack { if busy { ProgressView().controlSize(.small) } else { Image(systemName: "arrow.up").font(.system(size: 14, weight: .semibold)) } }
                        .foregroundStyle(C.ink).opacity(ready || busy ? 1 : 0.35).frame(width: 32, height: 32).background(C.fill, in: rr(8)).contentShape(rr(8))
                }
                .buttonStyle(.plain).disabled(!ready).accessibilityLabel("보내기")
            }
        }
        .padding(6)
        .glass(rr(14), press: false)
        .frame(maxWidth: 720)
        .onAppear {
            // 사진 붙여넣기(⌘V) · Shift+Return 은 줄바꿈
            keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
                guard focused else { return e }
                if e.modifierFlags.contains(.command), e.charactersIgnoringModifiers?.lowercased() == "v" || e.keyCode == 9 {
                    let found = pasted()
                    if !found.isEmpty { add(found); return nil }
                }
                if e.keyCode == 36, e.modifierFlags.contains(.shift) { NSApp.sendAction(#selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)), to: nil, from: nil); return nil }
                return e
            }
        }
        .onChange(of: shots, initial: true) { made = Dictionary(shots.map { (ObjectIdentifier($0), made[ObjectIdentifier($0)] ?? read($0)) }) { a, _ in a } }
        .onDisappear { if let keys { NSEvent.removeMonitor(keys) }; keys = nil }
    }

    private func pasted() -> [NSImage] {
        let b = NSPasteboard.general
        let files = (b.readObjects(forClasses: [NSURL.self], options: [.urlReadingContentsConformToTypes: [UTType.image.identifier]]) as? [URL]) ?? []
        if !files.isEmpty { return files.compactMap { NSImage(contentsOf: $0) } }
        guard b.string(forType: .string) == nil, let i = NSImage(pasteboard: b) else { return [] }
        return [i]
    }

    private func add(_ all: [NSImage]) {
        if all.isEmpty { return desk.say("이 사진은 열 수 없어요.", bad: true) }
        withAnimation(.easeOut(duration: 0.2)) { shots = Array((shots + all).prefix(6)) }
    }

    private func read(_ i: NSImage) -> Task<(Data, String)?, Never> {
        Task {
            guard let d = i.jpeg(maxSide: 1600) else { return nil }
            return (d, await Reader.text(d))
        }
    }

    private func send() {
        guard ready else { return }
        let say = text.trimmingCharacters(in: .whitespacesAndNewlines), pics = shots
        busy = true
        Task {
            do {
                var images: [[String: String]] = [], seen: [String] = []
                for p in pics {
                    guard let (d, words) = await (made[ObjectIdentifier(p)] ?? read(p)).value else { throw APIError(status: 400, message: "이 사진은 열 수 없어요.") }
                    images.append(["media_type": "image/jpeg", "data": d.base64EncodedString()])
                    seen.append(words)
                }
                var body: [String: Any] = ["text": say, "images": images, "seen": seen.filter { !$0.isEmpty }.joined(separator: "\n")]
                if let folder { body["client_id"] = folder }
                let j = try await API.call("POST", "accounts/sort", body, wait: 90)
                text = ""
                withAnimation(.easeOut(duration: 0.2)) { shots = [] }
                done(j)
            } catch { desk.handle(error) }
            busy = false
        }
    }
}

/// 사진 속 글자(맥이 직접 읽는다) — AI 가 못 쓰일 때 서버가 이 글로 나눈다
private enum Reader {
    static func text(_ jpeg: Data) async -> String {
        await Task.detached(priority: .userInitiated) {
            let r = VNRecognizeTextRequest()
            r.recognitionLanguages = ["ko-KR", "en-US"]
            r.usesLanguageCorrection = false
            try? VNImageRequestHandler(data: jpeg).perform([r])
            return (r.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }.value
    }
}
