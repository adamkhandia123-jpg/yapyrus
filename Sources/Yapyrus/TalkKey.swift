import AppKit
import Observation

/// The key that starts everything.
enum TalkKey: String, CaseIterable {
    case rightOption, rightCommand, rightControl, leftOption

    static let setting = "talkKey"
    static var chosen: TalkKey { UserDefaults.standard.string(forKey: setting).flatMap(Self.init) ?? .rightOption }

    var name: String {
        switch self {
        case .rightOption: "right Option"
        case .rightCommand: "right Command"
        case .rightControl: "right Control"
        case .leftOption: "left Option"
        }
    }

    var symbol: String {
        switch self {
        case .rightOption, .leftOption: "option"
        case .rightCommand: "command"
        case .rightControl: "control"
        }
    }

    var code: Int64 {
        switch self { case .rightOption: 61; case .rightCommand: 54; case .rightControl: 62; case .leftOption: 58 }
    }

    /// The bit macOS sets while this exact key is down, on this side of the keyboard.
    var flag: UInt64 {
        switch self { case .rightOption: 0x40; case .rightCommand: 0x10; case .rightControl: 0x2000; case .leftOption: 0x20 }
    }

    var modifier: CGEventFlags {
        switch self { case .rightOption, .leftOption: .maskAlternate; case .rightCommand: .maskCommand; case .rightControl: .maskControl }
    }
}

enum DoubleTap: String, CaseIterable {
    case note, assistant, nothing

    static let setting = "doubleTap"
    static var chosen: DoubleTap { UserDefaults.standard.string(forKey: setting).flatMap(Self.init) ?? .note }
    var name: String { switch self { case .note: "Save a note"; case .assistant: "Ask or command"; case .nothing: "Nothing" } }
}

/// Notices when another app reacts to the same key, by looking for a window that opens just after it.
/// It sees which app a window belongs to, never what's in it.
@MainActor @Observable
final class KeyClash {
    enum Press: String, CaseIterable { case tap, doubleTap }
    enum Status: Equatable { case untested, clear, taken(by: String) }

    struct Window: Equatable { var id: Int; var owner: pid_t; var name: String }

    private(set) var status: [Press: Status] = [.tap: .untested, .doubleTap: .untested]
    @ObservationIgnored private var before: Set<Int> = []
    @ObservationIgnored private var frontBefore: pid_t?
    @ObservationIgnored private var check: Task<Void, Never>?

    var culprit: String? {
        for press in Press.allCases { if case .taken(let app) = status[press] { return app } }
        return nil
    }

    /// Call as the key goes down for the first time.
    func keyDown() {
        before = Set(Self.windows().map(\.id))
        frontBefore = NSWorkspace.shared.frontmostApplication?.processIdentifier
    }

    func pressed(_ press: Press) {
        check?.cancel() // a second tap replaces the first
        check = Task {
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled else { return }
            var app = Self.culprit(before: before, after: Self.windows(), me: getpid())
            if app == nil, let front = NSWorkspace.shared.frontmostApplication, let frontBefore,
               front.processIdentifier != frontBefore, front.processIdentifier != getpid() { app = front.localizedName }
            status[press] = app.map(Status.taken) ?? .clear
        }
    }

    func forget() { status = [.tap: .untested, .doubleTap: .untested] }

    /// Parts of macOS that open little windows of their own, such as the orange microphone dot.
    nonisolated private static let system: Set<String> = ["Window Server", "Dock", "Control Centre", "Control Center", "Notification Centre", "Notification Center",
                                                          "SystemUIServer", "TextInputMenuAgent", "Spotlight", "screencapture", "loginwindow"]

    nonisolated static func culprit(before: Set<Int>, after: [Window], me: pid_t) -> String? {
        after.first { !before.contains($0.id) && $0.owner != me && !system.contains($0.name) }?.name
    }

    private static func windows() -> [Window] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { window in
            guard let id = window[kCGWindowNumber as String] as? Int, let owner = window[kCGWindowOwnerPID as String] as? pid_t,
                  let size = window[kCGWindowBounds as String] as? NSDictionary, let bounds = CGRect(dictionaryRepresentation: size),
                  bounds.width > 60, bounds.height > 24, (window[kCGWindowAlpha as String] as? Double ?? 1) > 0.05 else { return nil }
            return Window(id: id, owner: owner, name: window[kCGWindowOwnerName as String] as? String ?? "Another app")
        }
    }
}
