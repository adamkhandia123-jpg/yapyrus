import AppKit
import SwiftUI

/// The dashboard. Murmur sits in the Dock while it is open, and only in the menu bar otherwise.
@MainActor
final class DashboardWindow: NSObject, NSWindowDelegate {
    private let store: StatsStore
    private let setup: Setup
    private let history: History
    private let openNotes: () -> Void
    private var window: NSWindow?

    init(store: StatsStore, setup: Setup, history: History, openNotes: @escaping () -> Void) {
        self.store = store
        self.setup = setup
        self.history = history
        self.openNotes = openNotes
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
            w.contentViewController = NSHostingController(rootView: DashboardView(store: store, setup: setup, history: history, openNotes: openNotes))
            w.setContentSize(NSSize(width: 920, height: 760))
            w.center()
            w.setFrameAutosaveName("Dashboard")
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
