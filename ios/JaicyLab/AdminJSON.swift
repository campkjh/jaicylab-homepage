import Foundation

// 아이폰 앱과 맥 프로그램(mac/)이 같이 쓰는 코드 — UIKit 을 쓰지 않는다.

// MARK: - 느슨한 JSON (서버 숫자가 문자열로 와도 깨지지 않게)

struct AdmJSON {
    let raw: Any?

    init(_ raw: Any?) { self.raw = raw is NSNull ? nil : raw }

    subscript(_ key: String) -> AdmJSON { AdmJSON((raw as? [String: Any])?[key]) }
    var array: [AdmJSON] { (raw as? [Any])?.map { AdmJSON($0) } ?? [] }
    var object: [String: AdmJSON] { ((raw as? [String: Any]) ?? [:]).mapValues { AdmJSON($0) } }
    var isNull: Bool { raw == nil }
    var exists: Bool { raw != nil }

    var string: String? {
        if let s = raw as? String { return s }
        if let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return n.stringValue }
        return nil
    }

    /// 비었으면 nil
    var text: String? {
        guard let s = string?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return s
    }

    var str: String { string ?? "" }

    var int: Int? {
        if let n = raw as? NSNumber { return n.intValue }
        if let s = raw as? String { return Int(s) ?? Double(s).map { Int($0) } }
        return nil
    }

    var bool: Bool {
        if let n = raw as? NSNumber { return n.boolValue }
        if let s = raw as? String { return s == "true" || s == "t" || s == "1" }
        return false
    }
}

extension AdmJSON {
    var double: Double { (raw as? NSNumber)?.doubleValue ?? Double(str) ?? 0 }
    /// 67 → "67" · 33.5 → "33.5"
    var trimmed: String { String(format: "%g", double) }
    /// 'N/A'도 빈 칸으로 본다
    var filled: String? { text.flatMap { $0 == "N/A" ? nil : $0 } }
}

func mmText(_ v: Double) -> String { String(format: "%g", (v * 100).rounded() / 100) + " MM" }

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

// MARK: - 이모지 · 카톡 파일

/// 고르는 이모지(웹 src/lib/emoji.ts 와 같은 목록)
let admEmojis = """
🏢 🏬 🏥 🏦 🏪 🏫 🏨 🏭 🏠 🏡 🏛️ 🏗️ ⛪ 🎪 🚀 ⭐
🦷 🩺 💊 💉 🧬 🔬 🧪 🦴 🧠 👁️ 💪 🧘 💆 💇 💅 💄
💻 📱 🖥️ ⌨️ 🌐 🤖 🧩 🔧 ⚙️ 🔑 🔒 🛡️ 📡 🔋 💡 🎯
📁 📂 📌 📎 📝 📅 📊 📈 📦 📮 📣 💬 ✉️ 📞 🧾 📚
💰 💳 💵 🪙 💎 🛒 🛍️ 🎁 🏷️ 🏆 🥇 👑 🤝 👔 👗 👟
🎨 🖌️ ✏️ 📷 🎬 🎥 🎵 🎤 🎧 🎮 🎲 🎉 🎓 ✈️ 🚗 🚚
☕ 🍰 🍞 🍔 🍕 🍜 🍣 🍗 🥗 🍎 🍊 🍓 🍺 🍷 🍸 🧋
🐶 🐱 🐰 🦊 🐻 🐼 🐯 🦁 🐧 🦉 🐳 🐬 🦋 🐝 🦄 🐥
🌱 🌿 🍀 🌸 🌷 🌹 🌻 🌳 🌈 ☀️ 🌙 ❄️ 🔥 💧 ⚡ 🌍
❤️ 🧡 💛 💚 💙 💜 🖤 🤍 😀 😎 😍 🥳 🤩 👻 👍 ✨
""".split(whereSeparator: \.isWhitespace).map(String.init)

extension Character {
    var isEmoji: Bool { unicodeScalars.contains { $0.properties.isEmojiPresentation || ($0.properties.isEmoji && $0.value > 0x238C) || $0.value == 0x20E3 } }
}

/// 카톡에서 내보낸 글 파일. cut = 너무 길어 앞쪽을 덜어 냄
struct AdmPaper: Equatable {
    let name: String
    let text: String
    let cut: Bool
    private static let long = 1_000_000

    init?(_ url: URL) {
        guard ["txt", "csv"].contains(url.pathExtension.lowercased()), let d = try? Data(contentsOf: url) else { return nil }
        let korean = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.dosKorean.rawValue)))
        guard let s = String(data: d, encoding: .utf8) ?? String(data: d, encoding: korean) else { return nil }
        name = url.lastPathComponent.precomposedStringWithCanonicalMapping
        cut = s.utf16.count > Self.long
        text = cut ? "\(s.prefix(3000))\n\(s.suffix(Self.long - 3000))" : s
    }
}
