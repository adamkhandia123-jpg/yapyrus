import AppKit
import Observation

enum PanelPhase: Equatable {
    case hidden, listening, transcribing, answering, sent, pasted
    case message(String)
}

/// Everything the notch panel draws. Recording code only has to drive this.
@MainActor @Observable
final class PanelModel {
    var phase: PanelPhase = .hidden
    var appName = ""
    var appIcon: NSImage?
    var isNote = false
    var isCommand = false
    private var appID: pid_t?
    /// Whole seconds, so the panel redraws only when the clock changes.
    var elapsed = 0
    private(set) var liveText = ""
    private(set) var liveLines = 0
    static let liveFont = NSFont.systemFont(ofSize: 13, weight: .medium)
    static let liveWidth: CGFloat = 348
    static let liveLineHeight: CGFloat = 17
    static let maxLiveLines = 3
    @ObservationIgnored let track = LevelTrack()

    func begin(for app: NSRunningApplication?) {
        isNote = false
        isCommand = false
        follow(app)
        elapsed = 0
        forgetWords()
        track.reset()
        phase = .listening
    }

    /// Shrinks the icon once, instead of every time it is drawn.
    private static func small(_ icon: NSImage) -> NSImage {
        let points = NSSize(width: 22, height: 22)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 66, pixelsHigh: 66, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return icon }
        rep.size = points
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        icon.draw(in: NSRect(origin: .zero, size: points))
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: points)
        image.addRepresentation(rep)
        return image
    }

    /// Only the last lines are visible, so long dictations drop old words, 40 at a time.
    static func tail(_ text: String) -> String {
        let words = text.split(separator: " ")
        guard words.count > 90 else { return text }
        return words.dropFirst((words.count - 50) / 40 * 40).joined(separator: " ")
    }

    func showLive(_ full: String) {
        let text = Self.tail(full)
        guard text != liveText else { return }
        if liveLines == Self.maxLiveLines { liveText = text; return }
        let height = (text as NSString).boundingRect(
            with: NSSize(width: Self.liveWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: Self.liveFont]).height
        liveText = text
        // Never shrinks, so the panel doesn't bob as words are corrected.
        let lines = max(liveLines, text.isEmpty ? 0 : min(Self.maxLiveLines, max(1, Int((height / 16).rounded()))))
        if lines != liveLines { liveLines = lines }
    }

    /// The words or message for styles that show a single line.
    var notice: String? {
        if case .message(let text) = phase { return text }
        return (phase == .listening || phase == .answering) && !liveText.isEmpty ? liveText : nil
    }

    var spokenStatus: String {
        switch phase {
        case .hidden: ""
        case .listening: isNote ? "Listening for a note" : "Listening for \(appName)"
        case .answering: "Answering"
        case .transcribing: "Writing your words"
        case .sent: "Sent to \(appName)"
        case .pasted: isCommand ? "Done" : isNote ? "Note saved" : "Pasted into \(appName)"
        case .message(let text): text
        }
    }

    func forgetWords() {
        liveText = ""
        liveLines = 0
    }

    func tick(since start: Date) {
        let seconds = Int(Date().timeIntervalSince(start))
        if seconds != elapsed { elapsed = seconds }
    }

    func follow(_ app: NSRunningApplication?) {
        guard appID != app?.processIdentifier else { return }
        appID = app?.processIdentifier
        appName = app?.localizedName ?? "this app"
        appIcon = app?.icon.map(Self.small)
    }
}
