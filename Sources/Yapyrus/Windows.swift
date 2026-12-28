import AppKit

/// Where a window can be sent by voice.
enum Place: Equatable {
    case left, right, top, bottom, topLeft, topRight, bottomLeft, bottomRight
    case full, centre, bigger, smaller, nextScreen, away

    /// Works in any coordinates where y goes down, which is how Accessibility measures.
    func frame(in area: CGRect, from now: CGRect) -> CGRect {
        let half = CGSize(width: area.width / 2, height: area.height / 2)
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: area.minX + x, y: area.minY + y, width: w, height: h) }
        switch self {
        case .left: return box(0, 0, half.width, area.height)
        case .right: return box(half.width, 0, half.width, area.height)
        case .top: return box(0, 0, area.width, half.height)
        case .bottom: return box(0, half.height, area.width, half.height)
        case .topLeft: return box(0, 0, half.width, half.height)
        case .topRight: return box(half.width, 0, half.width, half.height)
        case .bottomLeft: return box(0, half.height, half.width, half.height)
        case .bottomRight: return box(half.width, half.height, half.width, half.height)
        case .full: return area
        case .centre: return Self.scaled(now, by: 1, around: CGPoint(x: area.midX, y: area.midY), in: area)
        case .bigger: return Self.scaled(now, by: 1.25, around: CGPoint(x: now.midX, y: now.midY), in: area)
        case .smaller: return Self.scaled(now, by: 0.8, around: CGPoint(x: now.midX, y: now.midY), in: area)
        case .nextScreen, .away: return now
        }
    }

    private static func scaled(_ frame: CGRect, by scale: CGFloat, around middle: CGPoint, in area: CGRect) -> CGRect {
        let size = CGSize(width: min(area.width, frame.width * scale), height: min(area.height, frame.height * scale))
        return CGRect(x: min(max(middle.x - size.width / 2, area.minX), area.maxX - size.width),
                      y: min(max(middle.y - size.height / 2, area.minY), area.maxY - size.height), width: size.width, height: size.height)
    }
}

/// Moves windows and presses buttons through Accessibility. It never looks at the screen.
@MainActor
enum Windows {
    static func move(_ app: NSRunningApplication, to place: Place) async -> Bool {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 1)
        guard let window = await window(of: element) else { return false }

        if place == .away { return set(window, kAXMinimizedAttribute, kCFBooleanTrue) }
        if (value(window, "AXFullScreen") as? Bool) == true {
            _ = set(window, "AXFullScreen", kCFBooleanFalse)
            try? await Task.sleep(for: .milliseconds(900)) // macOS animates out of full screen
        }
        guard let now = frame(of: window) else { return false }
        let screens = NSScreen.screens.map { flipped($0.visibleFrame) }
        guard let here = Displays.best(for: now, in: screens) else { return false }

        var target = place.frame(in: screens[here], from: now)
        if place == .nextScreen {
            guard screens.count > 1 else { return false }
            let from = screens[here], to = screens[(here + 1) % screens.count]
            // Same spot and share of the screen as before.
            target = CGRect(x: to.minX + (now.minX - from.minX) / from.width * to.width, y: to.minY + (now.minY - from.minY) / from.height * to.height,
                            width: min(to.width, now.width / from.width * to.width), height: min(to.height, now.height / from.height * to.height))
        }
        // Size is limited by where the window is, so it goes in between two moves.
        let moved = setPoint(window, target.origin)
        _ = setSize(window, target.size)
        return setPoint(window, target.origin) && moved
    }

    /// Presses the button, link, tab or menu with exactly this name in the front window.
    static func press(_ name: String, in app: NSRunningApplication) async -> Bool {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.5)
        guard let window = await window(of: element) else { return false }
        let wanted = plain(name)
        let pressable: Set<String> = [kAXButtonRole, "AXLink", kAXMenuButtonRole, kAXPopUpButtonRole, kAXRadioButtonRole, kAXCheckBoxRole, "AXTab", kAXCellRole]
        var queue = [window]
        var seen = 0
        let limit = Date.now.addingTimeInterval(2.5)
        while !queue.isEmpty, seen < 6000, Date.now < limit {
            let item = queue.removeFirst()
            seen += 1
            if let role = value(item, kAXRoleAttribute) as? String, pressable.contains(role) {
                let names = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute].compactMap { value(item, $0) as? String }
                if names.contains(where: { plain($0) == wanted }) {
                    return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
                }
            }
            queue += value(item, kAXChildrenAttribute) as? [AXUIElement] ?? []
            if seen.isMultiple(of: 200) { await Task.yield() }
        }
        return false
    }

    private static func plain(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }

    /// Waits a little, because an app that has only just opened has no window yet.
    private static func window(of app: AXUIElement) async -> AXUIElement? {
        for _ in 0..<20 {
            for name in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
                if let found = value(app, name) { return (found as! AXUIElement) }
            }
            if let first = (value(app, kAXWindowsAttribute) as? [AXUIElement])?.first { return first }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return nil
    }

    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var out: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &out) == .success ? out : nil
    }

    private static func set(_ element: AXUIElement, _ name: String, _ value: CFTypeRef) -> Bool {
        AXUIElementSetAttributeValue(element, name as CFString, value) == .success
    }

    private static func setPoint(_ window: AXUIElement, _ point: CGPoint) -> Bool {
        var point = point
        return AXValueCreate(.cgPoint, &point).map { set(window, kAXPositionAttribute, $0) } ?? false
    }

    private static func setSize(_ window: AXUIElement, _ size: CGSize) -> Bool {
        var size = size
        return AXValueCreate(.cgSize, &size).map { set(window, kAXSizeAttribute, $0) } ?? false
    }

    private static func frame(of window: AXUIElement) -> CGRect? {
        guard let position = value(window, kAXPositionAttribute), let extent = value(window, kAXSizeAttribute) else { return nil }
        var point = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point), AXValueGetValue(extent as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }

    /// Between macOS's two ways of measuring: up from the bottom, and down from the top.
    static func flipped(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - rect.maxY, width: rect.width, height: rect.height)
    }
}

enum Displays {
    /// The display holding most of this rectangle.
    static func best(for rect: CGRect, in displays: [CGRect]) -> Int? {
        func shared(_ i: Int) -> CGFloat {
            let both = displays[i].intersection(rect)
            return both.isNull ? 0 : both.width * both.height
        }
        return displays.indices.max { shared($0) < shared($1) }.flatMap { shared($0) > 0 ? $0 : nil }
    }

    /// The display with the window being used, or the pointer if there isn't one.
    @MainActor
    static var inUse: NSScreen? {
        let screens = NSScreen.screens
        if let app = NSWorkspace.shared.frontmostApplication?.processIdentifier,
           let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
           // Front to back, so the first is the one in use.
           let front = list.first(where: { $0[kCGWindowOwnerPID as String] as? pid_t == app && $0[kCGWindowLayer as String] as? Int == 0 }),
           let bounds = front[kCGWindowBounds as String] as? NSDictionary, let rect = CGRect(dictionaryRepresentation: bounds),
           let index = best(for: Windows.flipped(rect), in: screens.map(\.frame)) {
            return screens[index]
        }
        return screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? screens.first
    }
}
