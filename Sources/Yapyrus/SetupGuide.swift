import AppKit
import Observation
import SwiftUI

/// A small panel that sits under System Settings, shows the one switch to press, and goes away once it's on.
@MainActor
final class SetupGuide {
    enum Permission { case microphone, accessibility }

    @MainActor @Observable
    final class Progress {
        var permission = Permission.accessibility
        var settingsOpen = false
        var done = false
    }

    private let progress = Progress()
    private var panel: NSPanel?
    private var watch: Task<Void, Never>?
    private static let size = NSSize(width: 470, height: 132)

    func show(_ permission: Permission, isOn: @escaping () -> Bool, openPane: @escaping () -> Void) {
        watch?.cancel()
        progress.permission = permission
        progress.done = false
        progress.settingsOpen = false
        let panel = panel ?? make(openPane: openPane)
        self.panel = panel
        panel.contentViewController = NSHostingController(rootView: SetupGuideView(progress: progress, openPane: openPane) { [weak self] in self?.close() })
        panel.setContentSize(Self.size)
        place(under: nil, moving: false)
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        watch = Task { [weak self] in
            var seen = false
            let start = Date.now
            while !Task.isCancelled, let self {
                if isOn() {
                    self.progress.done = true
                    try? await Task.sleep(for: .milliseconds(1100))
                    guard !Task.isCancelled else { return }
                    self.close()
                    NSApp.activate() // back to where they were
                    return
                }
                let settings = Self.settingsWindow()
                if self.progress.settingsOpen != (settings != nil) { self.progress.settingsOpen = settings != nil }
                self.place(under: settings, moving: true)
                // They closed System Settings, or never opened it: don't hang around.
                if settings != nil { seen = true } else if seen || -start.timeIntervalSinceNow > 90 { self.close(); return }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    func close() {
        watch?.cancel()
        watch = nil
        panel?.orderOut(nil)
    }

    private func make(openPane: () -> Void) -> NSPanel {
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .floating
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.appearance = NSAppearance(named: .darkAqua)
        return p
    }

    private func place(under window: CGRect?, moving: Bool) {
        guard let panel, let main = NSScreen.screens.first else { return }
        // Window positions count down from the top of the main screen, and panels count up from its bottom.
        let settings = window.map { CGRect(x: $0.minX, y: main.frame.height - $0.maxY, width: $0.width, height: $0.height) }
        let screen = settings.flatMap { s in NSScreen.screens.first { $0.frame.contains(CGPoint(x: s.midX, y: s.midY)) } } ?? NSScreen.main ?? main
        let spot = Self.spot(size: Self.size, settings: settings, area: screen.visibleFrame)
        guard abs(panel.frame.minX - spot.x) > 1 || abs(panel.frame.minY - spot.y) > 1 else { return }
        panel.setFrameOrigin(spot)
    }

    /// Just under the window if there's room, or over its bottom edge if not. At the foot of the screen before it opens.
    nonisolated static func spot(size: CGSize, settings: CGRect?, area: CGRect) -> CGPoint {
        guard let settings else { return CGPoint(x: area.midX - size.width / 2, y: area.minY + 60) }
        return CGPoint(x: min(max(settings.midX - size.width / 2, area.minX + 8), area.maxX - size.width - 8),
                       y: max(settings.minY - size.height - 10, area.minY + 10))
    }

    /// Only its position is read. macOS doesn't share what's inside without screen recording permission.
    private static func settingsWindow() -> CGRect? {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        return list.filter { ($0[kCGWindowOwnerPID as String] as? pid_t) == app.processIdentifier && ($0[kCGWindowLayer as String] as? Int) == 0 }
            .compactMap { ($0[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } }
            .filter { $0.width > 300 && $0.height > 300 }
            .max { $0.width * $0.height < $1.width * $1.height }
    }
}

struct SetupGuideView: View {
    let progress: SetupGuide.Progress
    let openPane: () -> Void
    let close: () -> Void

    var body: some View {
        HStack(spacing: 18) {
            if progress.done {
                Image(systemName: "checkmark").font(.system(size: 30, weight: .medium)).frame(width: 72, height: 72)
                    .background(Theme.red, in: .circle).transition(.scale(scale: 0.5).combined(with: .opacity))
                Text("That’s on. All done here.").font(.system(size: 20, weight: .light))
                Spacer(minLength: 0)
            } else {
                if progress.permission == .accessibility {
                    AppIconDrag().frame(width: 72, height: 72).accessibilityLabel("Yapyrus. Drag into the list in System Settings.")
                } else {
                    Image(systemName: "mic.fill").font(.system(size: 28)).frame(width: 72, height: 72).background(Theme.red, in: .circle)
                }
                VStack(alignment: .leading, spacing: 7) {
                    Text(title).font(.system(size: 18, weight: .medium))
                    Text(detail).font(.system(size: 13)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                    if !progress.settingsOpen { Button("Open System Settings", action: openPane).buttonStyle(PillButton(prominent: true)) }
                }
                Spacer(minLength: 0)
                if progress.settingsOpen { FlickingSwitch() }
            }
        }
        .padding(.horizontal, 22)
        .frame(width: 470, height: 132)
        .foregroundStyle(.white)
        .background(Color(white: 0.09), in: .rect(cornerRadius: 30, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(.white.opacity(0.16)) }
        .overlay(alignment: .topTrailing) {
            Button(action: close) { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.quiet).frame(width: 28, height: 28).contentShape(.circle) }
                .buttonStyle(.plain).padding(8).accessibilityLabel("Close")
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: progress.done)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: progress.settingsOpen)
        .environment(\.colorScheme, .dark)
    }

    private var title: String { progress.settingsOpen ? "Switch on Yapyrus" : "One switch to press" }
    private var detail: String {
        guard progress.settingsOpen else { return "It’s in System Settings. This will point to it." }
        return progress.permission == .accessibility ? "It’s in the list above. Not there? Drag this icon into the list." : "It’s in the list above."
    }
}

/// Shows the movement to copy.
private struct FlickingSwitch: View {
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Capsule().fill(on ? Theme.red : .white.opacity(0.22)).frame(width: 58, height: 34)
            .overlay(alignment: on ? .trailing : .leading) { Circle().fill(.white).padding(3) }
            .padding(.trailing, 14)
            .accessibilityHidden(true)
            .task {
                if reduceMotion { on = true; return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(on ? 1300 : 700))
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { on.toggle() }
                }
            }
    }
}

/// Yapyrus's own icon, which can be dragged into the list in System Settings.
private struct AppIconDrag: NSViewRepresentable {
    func makeNSView(context: Context) -> IconView { IconView() }
    func updateNSView(_ view: IconView, context: Context) {}

    final class IconView: NSImageView, NSDraggingSource {
        init() {
            super.init(frame: .zero)
            image = NSApp.applicationIconImage
            imageScaling = .scaleProportionallyUpOrDown
            unregisterDraggedTypes()
            setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        }

        required init?(coder: NSCoder) { fatalError("not used") }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
        override func mouseDown(with event: NSEvent) {}
        override func mouseDragged(with event: NSEvent) {
            let item = NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
            item.setDraggingFrame(bounds, contents: image)
            beginDraggingSession(with: [item], event: event, source: self)
        }

        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { [.copy, .link, .generic] }
    }
}
