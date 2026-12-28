import AppKit
import SwiftUI

/// A see-through window over the notch. It never takes focus or clicks, so the
/// text box being dictated into stays active.
@MainActor
final class NotchPanel {
    private let model: PanelModel
    private var panel: NSPanel
    private var warming: Task<Void, Never>?
    private var shownNotch: NotchGeometry?
    private static let size = NSSize(width: 560, height: 230)
    private var restingAlpha: CGFloat = 1

    init(model: PanelModel) {
        self.model = model
        panel = Self.makePanel()
    }

    private static func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.canHide = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return panel
    }

    /// Call before the model opens, so the panel sits on the screen in use.
    func present() {
        warming?.cancel()
        place()
        panel.alphaValue = restingAlpha
        if !isOnScreen {
            // macOS can leave a window behind on another desktop, such as when a full-screen
            // app is in front. A new window always opens on the current one.
            let old = panel
            let content = old.contentView
            old.contentView = nil
            old.orderOut(nil)
            panel = Self.makePanel()
            panel.contentView = content
            place()
            panel.alphaValue = restingAlpha
            NSLog("Murmur: notch was on another desktop, reopened it here")
        }
    }

    private func place() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let notch = NotchGeometry(screen: screen)
        if notch != shownNotch { // built once per screen, so opening never waits for it
            let host = NSHostingView(rootView: NotchView(model: model, notch: notch))
            host.sizingOptions = []
            host.safeAreaRegions = []
            panel.contentView = host
            shownNotch = notch
        }
        panel.setFrame(NSRect(x: screen.frame.midX - Self.size.width / 2,
                              y: screen.frame.maxY - Self.size.height,
                              width: Self.size.width, height: Self.size.height), display: true)
        panel.orderFrontRegardless()
        panel.contentView?.layoutSubtreeIfNeeded()
    }

    /// Asks the window server what is really showing, rather than trusting the window's own flags.
    var isOnScreen: Bool {
        let shown = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        return shown.contains { $0[kCGWindowNumber as String] as? Int == panel.windowNumber }
    }

    /// Opens and closes the real panel once, invisibly, so the first use is as smooth as the rest.
    func warmUp() {
        place()
        panel.alphaValue = 0
        model.begin(for: NSWorkspace.shared.frontmostApplication)
        model.showLive("Warming up")
        warming = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            model.phase = .hidden
        }
    }

    /// Test runs are practically invisible, or tucked behind every other window for a picture.
    func hideForTesting(behind: Bool) {
        if behind { panel.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 1) } else { restingAlpha = 0.01 }
    }

    var contentView: NSView? { panel.contentView }
    var windowNumber: Int { panel.windowNumber }

    /// Turns clear but stays in place on every desktop, ready to open at once.
    func dismiss() { panel.alphaValue = 0 }
}
