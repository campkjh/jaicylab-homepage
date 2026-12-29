import AppKit
import SwiftUI

// 계정 폴더 · 프로젝트의 아이콘 — 이모지 한 글자나 사진. 누르면 고르는 말풍선이 열린다.

/// 고르는 이모지(웹 src/lib/emoji.ts 와 같은 목록)
private let emojis = """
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

/// 동그라미를 누르면 고르는 말풍선. content = 오른쪽 이름 칸
struct MarkField<V: View>: View {
    let name: String
    let icon: String?
    let pick: (String?) -> Void
    @ViewBuilder var content: V
    @State private var open = false
    @State private var over = false
    @State private var busy = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            Button { open = true } label: {
                Avatar(name: name.isEmpty ? "?" : name, url: icon, size: 56).opacity(over || busy ? 0.75 : 1).overlay { if busy { ProgressView().controlSize(.small) } }.contentShape(Circle())
            }
            .buttonStyle(.plain).onHover { over = $0 }.disabled(busy).help("아이콘 바꾸기").accessibilityLabel("아이콘 바꾸기")
            .popover(isPresented: $open, arrowEdge: .bottom) { MarkPopover(icon: icon, pick: { choose($0) }, photo: { open = false; choosePicture(upload) }) }
            .padding(.bottom, -4)
            content
        }
    }

    private func choose(_ v: String?) { open = false; pick(v) }

    private func upload(_ i: NSImage) {
        busy = true
        Desk.shared.run({
            let url = try await API.upload(i.square(256), folder: "avatar")
            busy = false
            pick(url)
        }, failed: { busy = false })
    }
}

private struct MarkPopover: View {
    let icon: String?
    let pick: (String?) -> Void
    let photo: () -> Void
    @State private var text = ""

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                // 맥의 이모지 창(⌃⌘스페이스)으로 친 것도 받는다
                Input(placeholder: "이모지", text: $text, height: 36)
                    .onChange(of: text) { if let c = text.trimmingCharacters(in: .whitespacesAndNewlines).first, c.isEmoji { pick(String(c)) } }
                Button("더 보기") { NSApp.orderFrontCharacterPalette(nil) }.buttonStyle(MainButton(height: 36))
                Button("사진", action: photo).buttonStyle(MainButton(height: 36))
                if icon != nil { Button("지우기") { pick(nil) }.buttonStyle(MainButton(danger: true, height: 36)) }
            }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 9), spacing: 2) {
                    ForEach(emojis, id: \.self) { e in EmojiButton(emoji: e, on: e == icon) { pick(e) } }
                }
            }
            .frame(height: 236)
        }
        .padding(14).frame(width: 380).popoverFace()
    }
}

private struct EmojiButton: View {
    let emoji: String
    let on: Bool
    let action: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: action) {
            Text(emoji).font(.system(size: 22)).frame(maxWidth: .infinity).frame(height: 36).background(rr(12).fill(on ? C.press : over ? C.hover : .clear)).contentShape(rr(12))
        }
        .buttonStyle(.plain).onHover { over = $0 }
    }
}

extension Character {
    var isEmoji: Bool { unicodeScalars.contains { $0.properties.isEmojiPresentation || ($0.properties.isEmoji && $0.value > 0x238C) || $0.value == 0x20E3 } }
}

extension NSImage {
    /// 가운데를 정사각으로 잘라 줄인다
    func square(_ side: Int) -> NSImage {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return self }
        let s = min(cg.width, cg.height), out = min(side, s)
        guard let cut = cg.cropping(to: CGRect(x: (cg.width - s) / 2, y: (cg.height - s) / 2, width: s, height: s)),
              let ctx = CGContext(data: nil, width: out, height: out, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return self }
        ctx.interpolationQuality = .high
        ctx.draw(cut, in: CGRect(x: 0, y: 0, width: out, height: out))
        return ctx.makeImage().map { NSImage(cgImage: $0, size: NSSize(width: out, height: out)) } ?? self
    }
}
