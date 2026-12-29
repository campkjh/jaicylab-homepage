import SwiftUI
import UniformTypeIdentifiers

// 폴더로 관리하는 계약서 · 계정. 자료 = GET workspace 한 번. 고치면 화면에 먼저 반영하고 그 칸만 저장한다.

struct Folder: Identifiable, Equatable {
    let id: Int
    var name: String
    var color: String
    /// 이모지 한 글자나 사진 주소
    var icon: String?
}

struct ContractRow: Identifiable, Equatable {
    let id: Int
    var folder: Int?
    var title: String
    var company: String?
    var total: Int
    var signed: Bool
    var kind: String
    var date: String
    var name: String { company ?? (title.isEmpty ? "계약서 #\(id)" : title) }
}

struct Account: Identifiable, Equatable {
    let id: Int
    var folder: Int
    var category: String
    var label: String
    var username: String
    var password: String
    var url: String
    var memo: String
}

/// 폴더에 붙는 사람
struct Contact: Identifiable, Equatable {
    let id: Int
    var folder: Int
    var name: String
    var role: String
    var phone: String
    var email: String
    var memo: String
    var title: String { [name, phone, email].first { !$0.isEmpty } ?? "이름 없음" }
    func call() { if let u = URL(string: "tel:\(phone.filter { $0.isNumber || $0 == "+" })") { NSWorkspace.shared.open(u) } }
    func mail() { if let u = URL(string: "mailto:\(email)") { NSWorkspace.shared.open(u) } }
}

enum FolderKind {
    case contract, account
    var path: String { self == .contract ? "contract-folders" : "clients" }
}

@MainActor
@Observable
final class Work {
    static let shared = Work()
    static let tables = ["contract_folders", "contracts", "clients", "client_accounts", "client_contacts", "account_categories"]

    var loaded = false
    var folders: [Folder] = []
    var contracts: [ContractRow] = []
    var clients: [Folder] = []
    var accounts: [Account] = []
    var contacts: [Contact] = []
    var categories: [(key: String, label: String)] = []
    /// 보내는 중인 저장 수 — 그동안 받은 옛 목록으로 덮지 않는다
    private var saving = 0
    var busy: Bool { saving > 0 }
    private var version = 0

    func load() async {
        let v = version
        do {
            let j = try await API.call("GET", "workspace")
            guard saving == 0, v == version else { return }
            func folder(_ x: AdmJSON) -> Folder { Folder(id: x["id"].int ?? 0, name: x["name"].str, color: x["color"].text ?? "blue", icon: x["icon"].text) }
            folders = j["folders"].array.map(folder)
            clients = j["clients"].array.map(folder)
            contracts = j["contracts"].array.map { x in
                ContractRow(id: x["id"].int ?? 0, folder: x["folder_id"].int, title: x["title"].str, company: x["gap_company"].text, total: x["total"].int ?? 0, signed: x["status"].str == "signed",
                            kind: [x["kind_label"].str, x["type_label"].str].filter { !$0.isEmpty }.joined(separator: " · "), date: x["contract_date"].text ?? x["created_at"].str)
            }
            accounts = j["clients"].array.flatMap { $0["accounts"].array }.map { x in
                Account(id: x["id"].int ?? 0, folder: x["client_id"].int ?? 0, category: x["category"].text ?? "etc", label: x["label"].text ?? "기타", username: x["username"].str, password: x["password"].str, url: x["url"].str, memo: x["memo"].str)
            }
            contacts = j["clients"].array.flatMap { $0["contacts"].array }.map { x in
                Contact(id: x["id"].int ?? 0, folder: x["client_id"].int ?? 0, name: x["name"].str, role: x["role"].str, phone: x["phone"].str, email: x["email"].str, memo: x["memo"].str)
            }
            categories = j["categories"].array.map { ($0["key"].str, $0["label"].str) }
            loaded = true
        } catch { Desk.shared.handle(error, quiet: loaded) }
    }

    func forget() {
        loaded = false
        folders = []; contracts = []; clients = []; accounts = []; contacts = []; categories = []
        version += 1
    }

    /// 화면에 먼저 반영 → 저장 → 새로 받기(실패하면 서버 값으로 되돌아온다)
    func send(_ method: String, _ path: String, _ body: [String: Any]? = nil, first: () -> Void = {}, then: ((AdmJSON) -> Void)? = nil) {
        withAnimation(.easeOut(duration: 0.18)) { first() }
        saving += 1
        version += 1
        Task {
            do {
                let j = try await API.call(method, path, body)
                then?(j)
            } catch { Desk.shared.handle(error) }
            saving -= 1
            if saving == 0 { await load() }
        }
    }

    // MARK: 폴더

    func list(_ k: FolderKind) -> [Folder] { k == .contract ? folders : clients }
    private func edit(_ k: FolderKind, _ change: (inout [Folder]) -> Void) { if k == .contract { change(&folders) } else { change(&clients) } }
    func count(_ k: FolderKind, _ id: Int) -> Int { k == .contract ? contracts.count { $0.folder == id } : accounts.count { $0.folder == id } }

    func addFolder(_ k: FolderKind, then: @escaping (Int) -> Void) {
        Desk.shared.prompt("새 폴더", fields: [("폴더 이름", "")], yes: "만들기") { v in
            guard let name = v.first, !name.isEmpty else { return }
            self.send("POST", k.path, ["name": name, "color": "blue"]) { j in if let id = j["id"].int { then(id) } }
        }
    }

    func rename(_ k: FolderKind, _ f: Folder, to name: String) {
        guard !name.isEmpty, name != f.name else { return }
        send("PATCH", "\(k.path)/\(f.id)", ["name": name], first: { edit(k) { $0.set(f.id) { $0.name = name } } })
    }

    func paint(_ k: FolderKind, _ f: Folder, _ color: String) {
        send("PATCH", "\(k.path)/\(f.id)", ["color": color], first: { edit(k) { $0.set(f.id) { $0.color = color } } })
    }

    func mark(_ f: Folder, _ icon: String?) {
        send("PATCH", "clients/\(f.id)", ["icon": icon ?? ""], first: { clients.set(f.id) { $0.icon = icon } })
    }

    func removeFolder(_ k: FolderKind, _ f: Folder, then: @escaping () -> Void = {}) {
        let n = count(k, f.id), people = k == .account ? contacts.count { $0.folder == f.id } : 0
        let inside = [n > 0 ? "계정 \(n)개" : "", people > 0 ? "연락처 \(people)개" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
        let note = k == .contract ? (n == 0 ? nil : "안의 계약서 \(n)개는 지워지지 않고 ‘폴더 없음’에 남아요.") : inside.isEmpty ? nil : "안의 \(inside)도 같이 지워져요. 되돌릴 수 없어요."
        Desk.shared.confirm("‘\(f.name)’ 폴더를 지울까요?", note) {
            then()
            self.send("DELETE", "\(k.path)/\(f.id)", first: {
                self.edit(k) { $0.removeAll { $0.id == f.id } }
                if k == .contract { for i in self.contracts.indices where self.contracts[i].folder == f.id { self.contracts[i].folder = nil } } else { self.accounts.removeAll { $0.folder == f.id }; self.contacts.removeAll { $0.folder == f.id } }
            })
        }
    }

    /// 끌어서 순서 바꾸기 — id 를 target 자리로
    func reorder(_ k: FolderKind, _ id: Int, to target: Int) {
        var all = list(k)
        guard id != target, let from = all.firstIndex(where: { $0.id == id }), let to = all.firstIndex(where: { $0.id == target }) else { return }
        all.insert(all.remove(at: from), at: to)
        send("POST", "\(k.path)/order", ["ids": all.map(\.id)], first: { edit(k) { $0 = all } })
    }

    func folderMenu(_ k: FolderKind, _ f: Folder, removed: @escaping () -> Void = {}) -> [Item] {
        [
            Item(title: "이름 바꾸기", symbol: "pencil") { Desk.shared.prompt("이름 바꾸기", fields: [("폴더 이름", f.name)]) { self.rename(k, f, to: $0.first ?? "") } },
            Item(title: "색", symbol: "paintpalette", children: Tone.choices.map { c in Item(title: c.label, swatch: Tone.of(c.key).dot, on: c.key == f.color) { self.paint(k, f, c.key) } }),
            .divider,
            Item(title: "폴더 삭제", symbol: "trash", danger: true) { self.removeFolder(k, f, then: removed) },
        ]
    }

    // MARK: 계약서

    func moveContract(_ id: Int, to folder: Int?) {
        guard contracts.first(where: { $0.id == id })?.folder != folder else { return }
        send("PATCH", "contracts/\(id)", ["folder_id": folder ?? 0], first: { contracts.set(id) { $0.folder = folder } })
    }

    func sign(_ c: ContractRow, _ on: Bool) {
        send("PATCH", "contracts/\(c.id)", ["status": on ? "signed" : "draft"], first: { contracts.set(c.id) { $0.signed = on } })
    }

    func removeContract(_ id: Int, _ name: String, then: @escaping () -> Void = {}) {
        Desk.shared.confirm("계약서를 지울까요?", "\(name) · 되돌릴 수 없어요.") {
            then()
            self.send("DELETE", "contracts/\(id)", first: { self.contracts.removeAll { $0.id == id } })
        }
    }

    func moveMenu(_ current: Int?, _ move: @escaping (Int?) -> Void) -> Item {
        Item(title: "폴더 옮기기", symbol: "folder", children: folders.map { f in Item(title: f.name, on: f.id == current) { move(f.id) } } + [Item(title: "폴더 없음", on: current == nil) { move(nil) }])
    }

    // MARK: 계정

    func saveAccount(_ a: Account, _ key: String, _ value: String) {
        send("PATCH", "accounts/\(a.id)", [key: value], first: {
            accounts.set(a.id) {
                switch key {
                case "category": $0.category = value; $0.label = categories.first { $0.key == value }?.label ?? $0.label
                case "username": $0.username = value
                case "password": $0.password = value
                case "url": $0.url = value
                default: $0.memo = value
                }
            }
        })
    }

    func moveAccount(_ id: Int, to folder: Int) {
        guard accounts.first(where: { $0.id == id })?.folder != folder else { return }
        send("PATCH", "accounts/\(id)", ["client_id": folder], first: { accounts.set(id) { $0.folder = folder } })
    }

    func removeAccount(_ a: Account, then: @escaping () -> Void = {}) {
        Desk.shared.confirm("계정을 지울까요?", [label(a), a.username].filter { !$0.isEmpty }.joined(separator: " · ")) {
            then()
            self.send("DELETE", "accounts/\(a.id)", first: { self.accounts.removeAll { $0.id == a.id } })
        }
    }

    // MARK: 연락처

    func saveContact(_ c: Contact, _ key: String, _ value: Any) {
        send("PATCH", "contacts/\(c.id)", [key: value], first: {
            contacts.set(c.id) {
                let s = value as? String ?? ""
                switch key {
                case "client_id": $0.folder = value as? Int ?? $0.folder
                case "name": $0.name = s
                case "role": $0.role = s
                case "phone": $0.phone = s
                case "email": $0.email = s
                default: $0.memo = s
                }
            }
        })
    }

    func removeContact(_ c: Contact, then: @escaping () -> Void = {}) {
        Desk.shared.confirm("연락처를 지울까요?", [c.title, c.role].filter { !$0.isEmpty }.joined(separator: " · ")) {
            then()
            self.send("DELETE", "contacts/\(c.id)", first: { self.contacts.removeAll { $0.id == c.id } })
        }
    }

    func label(_ a: Account) -> String { categories.first { $0.key == a.category }?.label ?? a.label }
}

extension Array where Element: Identifiable {
    mutating func set(_ id: Element.ID, _ change: (inout Element) -> Void) { if let i = firstIndex(where: { $0.id == id }) { change(&self[i]) } }
}

// MARK: - 조절 칸 안 폴더(계약서 · 계정 공용)

enum Scope: Equatable { case all, loose, folder(Int) }

struct FolderRail: View {
    let kind: FolderKind
    @Binding var scope: Scope
    let add: () -> Void
    /// 끌어다 놓기: 계약서·계정 번호를 이 폴더로
    let drop: (Int, Int?) -> Void
    private let work = Work.shared

    var body: some View {
        RailGroup(title: "폴더") { TextButton(label: "새 폴더", action: add) } content: {
            row(.all, name: "전체", count: kind == .contract ? work.contracts.count : work.accounts.count)
            ForEach(work.list(kind)) { f in
                row(.folder(f.id), name: f.name, count: work.count(kind, f.id), mark: kind == .account ? .init(icon: f.icon) : nil)
                    .contextMenu { MenuItems(items: work.folderMenu(kind, f) { if scope == .folder(f.id) { scope = .all } }) }
                    .draggable("folder:\(f.id)") { Text(f.name).font(.system(size: 13, weight: .medium)).padding(8) }
            }
            if kind == .contract, work.contracts.contains(where: { $0.folder == nil }) {
                row(.loose, name: "폴더 없음", count: work.contracts.count { $0.folder == nil })
            }
        }
    }

    private func row(_ s: Scope, name: String, count: Int, mark: RailRow.Mark? = nil) -> some View {
        Dropper { text in
            let p = text.split(separator: ":")
            guard p.count == 2, let id = Int(p[1]) else { return false }
            switch (p[0], s) {
            case ("folder", .folder(let to)): work.reorder(kind, id, to: to)
            case ("row", .folder(let to)): drop(id, to)
            case ("row", .loose): drop(id, nil)
            default: return false
            }
            return true
        } content: { RailRow(label: name, mark: mark, count: count, on: scope == s) { withAnimation(.easeOut(duration: 0.18)) { scope = s } } }
    }
}

private struct Dropper<V: View>: View {
    let drop: (String) -> Bool
    @ViewBuilder var content: V
    @State private var aimed = false
    var body: some View {
        content.overlay(rr(12).strokeBorder(C.brand, lineWidth: 2).opacity(aimed ? 1 : 0).allowsHitTesting(false))
            .dropDestination(for: String.self) { items, _ in items.first.map(drop) ?? false } isTargeted: { aimed = $0 }
    }
}
