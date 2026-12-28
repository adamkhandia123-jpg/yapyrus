import AppKit
import SwiftUI

/// The main window. Murmur sits in the Dock while it is open, and only in the menu bar otherwise.
@MainActor
final class MainWindow: NSObject, NSWindowDelegate {
    private let store: StatsStore
    private let content: () -> MainView
    private var window: NSWindow?

    init(store: StatsStore, content: @escaping () -> MainView) {
        self.store = store
        self.content = content
    }

    func show() {
        NSApp.setActivationPolicy(.regular)
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 920, height: 760),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Murmur"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.appearance = NSAppearance(named: .darkAqua)
            w.isReleasedWhenClosed = false
            w.contentViewController = NSHostingController(rootView: content())
            w.setContentSize(NSSize(width: 920, height: 760))
            w.center()
            w.setFrameAutosaveName("Main")
            w.delegate = self
            window = w
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
        Task { await store.reload() }
    }

    func windowDidBecomeKey(_ notification: Notification) { Task { await store.reload() } }
    func windowWillClose(_ notification: Notification) { NSApp.setActivationPolicy(.accessory) }
}
