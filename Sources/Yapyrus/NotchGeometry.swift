import AppKit

enum DisplayStyle: String, CaseIterable {
    case automatic, notch, pill, bottom, cursor, orb, edge

    static let setting = "displayStyle"
    static var chosen: DisplayStyle { UserDefaults.standard.string(forKey: setting).flatMap(Self.init) ?? .automatic }

    var name: String {
        switch self {
        case .automatic: "Automatic"
        case .notch: "Notch"
        case .pill: "Pill"
        case .bottom: "Bottom bar"
        case .cursor: "By your cursor"
        case .orb: "Corner orb"
        case .edge: "Screen edge"
        }
    }
}

struct NotchGeometry: Equatable {
    var width: CGFloat
    var height: CGFloat
    /// Never `.automatic`: that has been worked out by now.
    var style = DisplayStyle.notch
    var gap: CGFloat = 0
    /// Grows from its bottom edge, for places with no room underneath.
    var growsUp = false

    var floating: Bool { style != .notch }

    @MainActor
    init(screen: NSScreen, style: DisplayStyle = .chosen, caret: CGRect? = nil) {
        let notched = screen.safeAreaInsets.top > 0
        var style = style
        if style == .cursor, caret == nil { style = .automatic }
        if style == .automatic { style = notched ? .notch : .pill }

        switch style {
        case .notch:
            if notched, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
                self.init(width: screen.frame.width - left.width - right.width, height: screen.safeAreaInsets.top)
            } else {
                self.init(width: 150, height: max(Self.menuBar(screen), 28))
            }
        case .pill, .automatic:
            self.init(width: 124, height: 38, style: .pill, gap: Self.menuBar(screen) + 8)
        case .bottom:
            self.init(width: 124, height: 38, style: .bottom, gap: 14, growsUp: true)
        case .cursor:
            let roomBelow = (caret?.minY ?? 0) - screen.visibleFrame.minY
            self.init(width: 124, height: 38, style: .cursor, gap: 10, growsUp: roomBelow < 190)
        case .orb, .edge:
            self.init(width: 0, height: 0, style: style)
        }
    }

    init(width: CGFloat, height: CGFloat, style: DisplayStyle = .notch, gap: CGFloat = 0, growsUp: Bool = false) {
        self.width = width
        self.height = height
        self.style = style
        self.gap = gap
        self.growsUp = growsUp
    }

    @MainActor
    private static func menuBar(_ screen: NSScreen) -> CGFloat {
        max(screen.frame.maxY - screen.visibleFrame.maxY, screen.safeAreaInsets.top)
    }

    /// Where the panel's window goes on this screen.
    @MainActor
    func frame(on screen: NSScreen, caret: CGRect?) -> NSRect {
        let size = NSSize(width: 560, height: 270)
        switch style {
        case .automatic, .notch, .pill:
            return NSRect(x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height, width: size.width, height: size.height)
        case .bottom:
            return NSRect(x: screen.frame.midX - size.width / 2, y: screen.visibleFrame.minY, width: size.width, height: size.height)
        case .cursor:
            let caret = caret ?? .zero
            // Half the widest the panel gets, so it never runs off either side.
            let x = min(max(caret.midX, screen.frame.minX + 210), screen.frame.maxX - 210)
            return NSRect(x: x - size.width / 2, y: growsUp ? caret.maxY : caret.minY - size.height, width: size.width, height: size.height)
        case .orb:
            return NSRect(x: screen.visibleFrame.maxX - 400, y: screen.visibleFrame.minY, width: 400, height: 130)
        case .edge:
            return screen.frame
        }
    }
}

enum Caret {
    /// The text cursor of the active app, in screen coordinates. Some apps don't share it.
    @MainActor
    static func find() -> CGRect? {
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.08) // a slow app mustn't hold up the recording
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedUIElementAttribute as CFString, &focused) == .success, let focused else { return nil }
        let field = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(field, 0.08)
        var range: CFTypeRef?
        var bounds: CFTypeRef?
        guard AXUIElementCopyAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, &range) == .success, let range,
              AXUIElementCopyParameterizedAttributeValue(field, kAXBoundsForRangeParameterizedAttribute as CFString, range, &bounds) == .success,
              let bounds else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(bounds as! AXValue, .cgRect, &rect), rect.height > 0, rect.height < 200 else { return nil }
        rect = Windows.flipped(rect) // Accessibility measures down from the top
        return NSScreen.screens.contains { $0.frame.contains(CGPoint(x: rect.midX, y: rect.midY)) } ? rect : nil
    }
}
