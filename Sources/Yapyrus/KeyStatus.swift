import SwiftUI

/// Draws the key twice, for one tap and two, and turns red when another app answers to it.
struct KeyStatus: View {
    let clash: KeyClash
    @AppStorage(TalkKey.setting) private var key = TalkKey.rightOption
    @AppStorage(DoubleTap.setting) private var doubleTap = DoubleTap.note

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            press(.tap, "Talk")
            press(.doubleTap, doubleTap.name)
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.65), value: clash.status)
    }

    private func press(_ press: KeyClash.Press, _ use: String) -> some View {
        let status = clash.status[press] ?? .untested
        var taken: String?
        if case .taken(let app) = status { taken = app }
        return HStack(spacing: 14) {
            ZStack {
                if press == .doubleTap { KeyCap(key: key, color: taken == nil ? Color(white: 0.2) : Theme.red.opacity(0.5)).offset(x: 9, y: -7) }
                KeyCap(key: key, color: taken == nil ? Color(white: 0.26) : Theme.red)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(press == .tap ? "Tap" : "Tap twice").font(.system(size: 14, weight: .medium))
                switch status {
                case .untested: Caption("\(use). Press it now to check.")
                case .clear: Label("\(use). All yours.", systemImage: "checkmark.circle.fill").font(.system(size: 12))
                case .taken(let app): Label("\(app) opens too", systemImage: "exclamationmark.triangle.fill").font(.system(size: 12, weight: .medium))
                }
            }
        }
        .padding(.leading, 2).padding(.top, 6)
        .accessibilityElement(children: .combine)
    }
}

struct KeyCap: View {
    let key: TalkKey
    var color = Color(white: 0.1)

    var body: some View {
        VStack(alignment: .trailing) {
            Image(systemName: key.symbol).font(.system(size: 14, weight: .medium))
            Spacer()
            Text(key.symbol).font(.system(size: 10, weight: .medium))
        }
        .padding(9)
        .frame(width: 66, height: 60, alignment: .trailing)
        .background(color, in: .rect(cornerRadius: 13, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.white.opacity(0.14)) }
        .accessibilityHidden(true)
    }
}

/// What to do about it.
struct ClashAdvice: View {
    let app: String

    var body: some View {
        Text(app == "Claude"
            ? "Claude opens with two taps of Option. In Claude, go to Settings > Desktop app and turn off Quick access shortcut, or choose a different key here."
            : "\(app) opens with the same key. Change its shortcut in its own settings, or choose a different key here.")
            .font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
    }
}
