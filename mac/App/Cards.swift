import AppKit
import SwiftUI
import UniformTypeIdentifiers
import Vision

// 표가 아니라 사람 카드로 보이는 것들 — 계정의 연락처, 자주쓰는말의 카톡 정리. 그리고 두 화면이 같이 쓰는 아래 AI 칸.

/// 카드 한 장의 틀(모서리 20 · 얇은 테두리)
private struct CardFace<V: View>: View {
    var on = false
    var fresh = false
    var order = 0
    let action: () -> Void
    @ViewBuilder var content: V
    @State private var over = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.leading, 16).padding([.vertical, .trailing], 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(rr(20).fill(fresh ? C.brandSoft : over ? C.hover : .clear))
            .overlay(rr(20).strokeBorder(on ? C.dark : C.box, lineWidth: 1).allowsHitTesting(false))
            .contentShape(rr(20))
            .onTapGesture(perform: action)
            .onHover { over = $0 }
            .animation(.easeOut(duration: 0.15), value: over)
            .modifier(Rise(order: order))
    }
}

private struct Face: View {
    let name: String
    var body: some View {
        Text(String(name.prefix(1))).font(.system(size: 17, weight: .semibold)).foregroundStyle(C.brandInk).frame(width: 44, height: 44).background(C.brandSoft, in: Circle()).accessibilityHidden(true)
    }
}

/// 누르면 복사되는 글
private struct CopyText: View {
    let text: String
    let what: String
    let font: Font
    var color: Color = C.ink
    @State private var over = false
    var body: some View {
        Button { Desk.shared.copy(text, what) } label: { Text(text).font(font).monospacedDigit().foregroundStyle(color).underline(over).lineLimit(1).truncationMode(.middle).contentShape(Rectangle()) }
            .buttonStyle(.plain).onHover { over = $0 }.help("복사")
    }
}

// MARK: - 연락처

struct ContactCards: View {
    let people: [Contact]
    let now: Int?
    let fresh: Set<Int>
    let pick: (Int) -> Void
    private let work = Work.shared

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 264), spacing: 10, alignment: .top)], spacing: 10) {
            ForEach(Array(people.enumerated()), id: \.element.id) { n, c in card(c, n) }
        }
    }

    private func card(_ c: Contact, _ n: Int) -> some View {
        let f = work.clients.first { $0.id == c.folder }
        return CardFace(on: c.id == now, fresh: fresh.contains(c.id), order: n, action: { pick(c.id) }) {
            HStack(spacing: 8) {
                Face(name: c.title).padding(.trailing, 4)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(c.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(C.ink)
                        if !c.role.isEmpty { Text(c.role).font(.system(size: 13, weight: .medium)).foregroundStyle(C.soft).layoutPriority(-1) }
                    }
                    HStack(spacing: 4) {
                        Avatar(name: f?.name ?? "", url: f?.icon, size: 16)
                        Text(f?.name ?? "").font(.system(size: 12.5)).foregroundStyle(C.muted)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                Cluster {
                    HStack(spacing: 8) {
                        if !c.phone.isEmpty { RoundLink(symbol: "phone.fill", help: "전화 걸기") { c.call() } }
                        if !c.email.isEmpty { RoundLink(symbol: "envelope", help: "메일 쓰기") { c.mail() } }
                    }
                }
            }
            .padding(.bottom, c.phone.isEmpty && c.email.isEmpty && c.memo.isEmpty ? 0 : 12)
            if !c.phone.isEmpty { CopyText(text: c.phone, what: "번호", font: .system(size: 17, weight: .semibold)) }
            if !c.email.isEmpty { CopyText(text: c.email, what: "메일", font: .system(size: 13.5, weight: .medium), color: C.soft).padding(.top, c.phone.isEmpty ? 0 : 3) }
            if !c.memo.isEmpty { Text(c.memo).font(.system(size: 13)).lineSpacing(2).foregroundStyle(C.muted).lineLimit(2).padding(.top, c.phone.isEmpty && c.email.isEmpty ? 0 : 8) }
        }
        .contextMenu {
            MenuItems(items: (c.phone.isEmpty ? [] : [Item(title: "번호 복사", symbol: "doc.on.doc") { Desk.shared.copy(c.phone, "번호") }])
                + (c.email.isEmpty ? [] : [Item(title: "메일 복사", symbol: "envelope") { Desk.shared.copy(c.email, "메일") }])
                + [Item(title: "폴더 옮기기", symbol: "folder", children: work.clients.map { f in Item(title: f.name, on: f.id == c.folder) { work.saveContact(c, "client_id", f.id) } }),
                   .divider, Item(title: "삭제", symbol: "trash", danger: true) { work.removeContact(c) }])
        }
    }
}

private struct RoundLink: View {
    let symbol: String
    let help: String
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 14, weight: .medium)).foregroundStyle(C.ink).frame(width: 36, height: 36).glass(Circle()).contentShape(Circle()) }
            .buttonStyle(.plain).help(help).accessibilityLabel(help)
    }
}

struct ContactDetail: View {
    let c: Contact
    let close: () -> Void
    private let work = Work.shared
    var body: some View {
        DetailPane(title: "연락처", state: work.busy ? "저장 중" : nil, close: close) {
            IconButton(icon: "AdmBin", help: "연락처 삭제", size: 15, box: 32, tint: C.soft, overTint: C.red, glass: true) { work.removeContact(c, then: close) }
        } content: {
            Labeled(label: "폴더") { SelectBox(options: work.clients.map { ("\($0.id)", $0.name) }, current: "\(c.folder)") { work.saveContact(c, "client_id", Int($0) ?? c.folder) } }
            HStack(spacing: 8) {
                Labeled(label: "이름") { AutoField(value: c.name) { work.saveContact(c, "name", $0) } }
                Labeled(label: "직함") { AutoField(value: c.role) { work.saveContact(c, "role", $0) } }
            }
            Labeled(label: "전화번호") { AutoField(value: c.phone) { work.saveContact(c, "phone", $0) } }
            Labeled(label: "이메일") { AutoField(value: c.email) { work.saveContact(c, "email", $0) } }
            Labeled(label: "메모") { AutoText(value: c.memo, minHeight: 104) { work.saveContact(c, "memo", $0) } }
        } foot: {
            FootButton(label: "번호 복사", disabled: c.phone.isEmpty) { Desk.shared.copy(c.phone, "번호") }
            FootButton(label: "전화 걸기", disabled: c.phone.isEmpty) { c.call() }
        }
    }
}

struct NewContact: View {
    @State var folder: Int
    let close: () -> Void
    let made: (Int) -> Void
    private let work = Work.shared
    @State private var name = ""
    @State private var role = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var memo = ""
    private var ready: Bool { folder != 0 && [name, phone, email].contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }

    var body: some View {
        DetailPane(title: "새 연락처", close: close) {} content: {
            Labeled(label: "폴더") { SelectBox(options: work.clients.map { ("\($0.id)", $0.name) }, current: "\(folder)") { folder = Int($0) ?? folder } }
            HStack(spacing: 8) {
                Labeled(label: "이름") { Input(placeholder: "", text: $name, submit: add) }
                Labeled(label: "직함") { Input(placeholder: "", text: $role, submit: add) }
            }
            Labeled(label: "전화번호") { Input(placeholder: "", text: $phone, submit: add) }
            Labeled(label: "이메일") { Input(placeholder: "", text: $email, submit: add) }
            Labeled(label: "메모") { Area(text: $memo, lines: 4...10) }
        } foot: { FootButton(label: "추가", disabled: !ready, action: add) }
    }

    private func add() {
        guard ready else { return }
        work.send("POST", "clients/\(folder)/contacts", ["name": name, "role": role, "phone": phone, "email": email, "memo": memo]) { j in if let id = j["id"].int { made(id) } else { close() } }
    }
}

// MARK: - 카톡 정리

struct TalkCards: View {
    let talks: [AdmJSON]
    let now: Int?
    let pick: (Int) -> Void
    let remove: (AdmJSON) -> Void
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 10, alignment: .top)], spacing: 10) {
            ForEach(Array(talks.enumerated()), id: \.element.id) { n, t in
                CardFace(on: t.id == now, order: n, action: { pick(t.id) }) {
                    HStack(spacing: 12) {
                        Face(name: t["name"].str)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(t["name"].str).font(.system(size: 15, weight: .semibold)).foregroundStyle(C.ink)
                            Text(t["span"].text ?? t["updated"].str).font(.system(size: 12.5)).monospacedDigit().foregroundStyle(C.muted)
                        }
                        .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.bottom, 12)
                    if let who = t["who"].text { Text(who).font(.system(size: 13.5, weight: .medium)).lineSpacing(4).foregroundStyle(C.ink).lineLimit(3) }
                    if let sum = t["summary"].text { Text(sum).font(.system(size: 13.5)).lineSpacing(4).foregroundStyle(C.soft).lineLimit(4).padding(.top, 8) }
                }
                .contextMenu { Button("복사") { Desk.shared.copy(TalkDetail.whole(t), "카드") }; Button("삭제", role: .destructive) { remove(t) } }
            }
        }
    }
}

/// AI 가 잘못 짚은 곳은 그 자리에서 고친다
struct TalkDetail: View {
    let t: AdmJSON
    let feed: Feed
    let close: () -> Void
    let remove: () -> Void

    static func whole(_ t: AdmJSON) -> String {
        [t["name"].str, t["who"].str, t["summary"].str, t["todo"].text.map { "남은 일\n\($0)" } ?? ""].filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    var body: some View {
        func save(_ key: String, _ v: String) { feed.send("PATCH", "talks/\(t.id)", [key: v]) }
        return DetailPane(title: "카톡", state: feed.sending ? "저장 중" : nil, close: close) {
            IconButton(icon: "AdmBin", help: "카드 삭제", size: 15, box: 32, tint: C.soft, overTint: C.red, glass: true, action: remove)
        } content: {
            Labeled(label: "이름") { AutoField(value: t["name"].str) { save("name", $0) } }
            if let span = t["span"].text { Text(span).font(.system(size: 12.5)).monospacedDigit().foregroundStyle(C.muted).padding(.top, -6) }
            Labeled(label: "어떤 사람") { AutoText(value: t["who"].str, minHeight: 104) { save("who", $0) } }
            Labeled(label: "오간 이야기") { AutoText(value: t["summary"].str, minHeight: 148) { save("summary", $0) } }
            Labeled(label: "남은 일") { AutoText(value: t["todo"].str, minHeight: 60) { save("todo", $0) } }
        } foot: { FootButton(label: "복사") { Desk.shared.copy(Self.whole(t), "카드") } }
    }
}

// MARK: - 아래에 떠 있는 AI 칸

/// AI 칸에 붙은 것들 — 화면 어디에 놓아도 여기로 들어온다
@MainActor
@Observable
final class Tray {
    var shots: [NSImage] = []
    var paper: AdmPaper?

    func add(_ all: [NSImage]) {
        if all.isEmpty { return Desk.shared.say("이 사진은 열 수 없어요.", bad: true) }
        withAnimation(.easeOut(duration: 0.2)) { shots = Array((shots + all).prefix(6)) }
    }

    func add(files: [URL]) {
        let papers = files.compactMap { AdmPaper($0) }, pics = files.filter { !["txt", "csv"].contains($0.pathExtension.lowercased()) }.compactMap { NSImage(contentsOf: $0) }
        if papers.isEmpty, pics.isEmpty { return Desk.shared.say("카톡에서 내보낸 .txt · .csv 파일이나 캡처를 넣어 주세요.", bad: true) }
        withAnimation(.easeOut(duration: 0.2)) { if let p = papers.first { paper = p }; shots = Array((shots + pics).prefix(6)) }
    }

    /// 끌어다 놓은 것
    func take(_ all: [NSItemProvider]) -> Bool {
        var some = false
        for p in all {
            if p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                some = true
                _ = p.loadObject(ofClass: URL.self) { u, _ in if let u { DispatchQueue.main.async { self.add(files: [u]) } } }
            } else if p.canLoadObject(ofClass: NSImage.self) {
                some = true
                _ = p.loadObject(ofClass: NSImage.self) { i, _ in if let i = i as? NSImage { DispatchQueue.main.async { self.add([i]) } } }
            }
        }
        return some
    }
}

struct AskBar: View {
    let hint: String
    let tray: Tray
    /// 글 · 사진 · 사진 속 글자 · 파일
    let send: (_ body: [String: Any]) async throws -> Void
    @Environment(Desk.self) private var desk
    @State private var text = ""
    @State private var busy = false
    @State private var keys: Any?
    /// 넣자마자 줄이고 글자를 읽어 둔다(보낼 때 기다리지 않게)
    @State private var made: [ObjectIdentifier: Task<(Data, String)?, Never>] = [:]
    @FocusState private var focused: Bool
    private var ready: Bool { !busy && (tray.paper != nil || !tray.shots.isEmpty || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let p = tray.paper {
                HStack(spacing: 7) {
                    Image(systemName: "doc.text").font(.system(size: 13, weight: .medium)).foregroundStyle(C.soft)
                    Text(p.name).font(.system(size: 13, weight: .medium)).foregroundStyle(C.ink).lineLimit(1).truncationMode(.middle)
                    IconButton(icon: "AdmX", help: "파일 빼기", size: 10, box: 22) { withAnimation(.easeOut(duration: 0.2)) { tray.paper = nil } }.disabled(busy)
                }
                .padding(.leading, 10).padding(.trailing, 5).frame(height: 32).background(C.fill, in: rr(8))
            }
            if !tray.shots.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(Array(tray.shots.enumerated()), id: \.offset) { n, i in
                            Image(nsImage: i).resizable().scaledToFill().frame(width: 64, height: 64).clipShape(rr(8))
                                .overlay(alignment: .topTrailing) {
                                    Button { tray.shots.remove(at: n) } label: { Icon("AdmX", 9).foregroundStyle(.white).frame(width: 20, height: 20).background(.black.opacity(0.6), in: Circle()) }
                                        .buttonStyle(.plain).padding(4).disabled(busy).accessibilityLabel("사진 빼기")
                                }
                        }
                    }
                }
                .scrollIndicators(.never)
            }
            HStack(alignment: .bottom, spacing: 6) {
                IconButton(icon: "AdmPlus", help: "파일 넣기", size: 18, box: 32, tint: C.soft) { choosePapers { tray.add(files: $0) } }.disabled(busy)
                TextField("", text: $text, prompt: Text(hint).foregroundStyle(C.muted), axis: .vertical)
                    .textFieldStyle(.plain).font(.system(size: 15)).foregroundStyle(C.ink).lineLimit(1...8).focused($focused)
                    .onSubmit(go).disabled(busy).frame(minHeight: 32)
                Button(action: go) {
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
            // 사진·파일 붙여넣기(⌘V) · Shift+Return 은 줄바꿈
            keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
                guard focused else { return e }
                if e.modifierFlags.contains(.command), e.charactersIgnoringModifiers?.lowercased() == "v" || e.keyCode == 9, pasted() { return nil }
                if e.keyCode == 36, e.modifierFlags.contains(.shift) { NSApp.sendAction(#selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)), to: nil, from: nil); return nil }
                return e
            }
        }
        .onChange(of: tray.shots, initial: true) { made = Dictionary(tray.shots.map { (ObjectIdentifier($0), made[ObjectIdentifier($0)] ?? read($0)) }) { a, _ in a } }
        .onDisappear { if let keys { NSEvent.removeMonitor(keys) }; keys = nil }
    }

    private func pasted() -> Bool {
        let b = NSPasteboard.general
        let files = (b.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        if !files.isEmpty { tray.add(files: files); return true }
        guard b.string(forType: .string) == nil, let i = NSImage(pasteboard: b) else { return false }
        tray.add([i])
        return true
    }

    private func read(_ i: NSImage) -> Task<(Data, String)?, Never> {
        Task {
            guard let d = i.jpeg(maxSide: 1600) else { return nil }
            return (d, await Reader.text(d))
        }
    }

    private func go() {
        guard ready else { return }
        let say = text.trimmingCharacters(in: .whitespacesAndNewlines), pics = tray.shots, paper = tray.paper
        busy = true
        Task {
            do {
                var images: [[String: String]] = [], seen: [String] = []
                for p in pics {
                    guard let (d, words) = await (made[ObjectIdentifier(p)] ?? read(p)).value else { throw APIError(status: 400, message: "이 사진은 열 수 없어요.") }
                    images.append(["media_type": "image/jpeg", "data": d.base64EncodedString()])
                    seen.append(words)
                }
                var body: [String: Any] = ["text": paper?.text ?? say, "images": images, "seen": seen.filter { !$0.isEmpty }.joined(separator: "\n")]
                if let paper { body["file"] = paper.name; body["note"] = say; body["cut"] = paper.cut }
                try await send(body)
                text = ""
                withAnimation(.easeOut(duration: 0.2)) { tray.shots = []; tray.paper = nil }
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

@MainActor
private func choosePapers(_ done: @escaping ([URL]) -> Void) {
    #if DEBUG
    if let u = Control.file() { return done([u]) }
    #endif
    let p = NSOpenPanel()
    p.allowedContentTypes = [.image, .plainText, .commaSeparatedText]
    p.allowsMultipleSelection = true
    p.begin { if $0 == .OK { done(p.urls) } }
}
