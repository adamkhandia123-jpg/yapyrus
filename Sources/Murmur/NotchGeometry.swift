import AppKit

enum DisplayStyle: String, CaseIterable {
    case automatic, notch, pill

    static let setting = "displayStyle"
    static var chosen: DisplayStyle { UserDefaults.standard.string(forKey: setting).flatMap(Self.init) ?? .automatic }
}

struct NotchGeometry: Equatable {
    var width: CGFloat
    var height: CGFloat
    /// A pill that drops in below the menu bar, for Macs without a notch or people who prefer it.
    var floating = false
    var gap: CGFloat = 0

    @MainActor
    init(screen: NSScreen, style: DisplayStyle = .chosen) {
        let notched = screen.safeAreaInsets.top > 0
        let menuBar = max(screen.frame.maxY - screen.visibleFrame.maxY, screen.safeAreaInsets.top)
        if style == .pill || (style == .automatic && !notched) {
            self.init(width: 124, height: 38, floating: true, gap: menuBar + 8)
        } else if notched, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            self.init(width: screen.frame.width - left.width - right.width, height: screen.safeAreaInsets.top)
        } else {
            self.init(width: 150, height: max(menuBar, 28))
        }
    }

    init(width: CGFloat, height: CGFloat, floating: Bool = false, gap: CGFloat = 0) {
        self.width = width
        self.height = height
        self.floating = floating
        self.gap = gap
    }
}
