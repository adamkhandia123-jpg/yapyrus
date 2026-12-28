import AppKit

struct NotchGeometry: Equatable {
    var width: CGFloat
    var height: CGFloat

    /// Measures the real notch. Screens without one get a pill the height of the menu bar.
    @MainActor
    init(screen: NSScreen) {
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea,
           screen.safeAreaInsets.top > 0 {
            width = screen.frame.width - left.width - right.width
            height = screen.safeAreaInsets.top
        } else {
            width = 150
            height = max(screen.frame.maxY - screen.visibleFrame.maxY, 28)
        }
    }

    init(width: CGFloat, height: CGFloat) {
        self.width = width
        self.height = height
    }
}
