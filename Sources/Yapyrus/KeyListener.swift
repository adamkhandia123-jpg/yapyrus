import AppKit

/// Watches for the talk key. Letters and other keys are only visible to Yapyrus during a dictation,
/// when it needs Enter and Escape. Nothing typed is ever stored.
@MainActor
final class KeyListener {
    /// Marks key presses Yapyrus makes itself, so it ignores them.
    nonisolated static let ownEventTag: Int64 = 0x59415059

    var mode: () -> DictationMode = { .idle }
    var onAction: (KeyAction) -> Void = { _ in }
    var onKeyDown: () -> Void = {}

    private var gesture = KeyGesture()
    private var modifierTap: CFMachPort?
    private var keyTap: CFMachPort?

    var isRunning: Bool { modifierTap != nil && keyTap != nil }

    func start() -> Bool {
        if isRunning { return true }
        if modifierTap == nil { modifierTap = makeTap([.flagsChanged]) }
        if keyTap == nil { keyTap = makeTap([.keyDown, .keyUp]) }
        modeChanged()
        return isRunning
    }

    /// Call when Accessibility is switched off. macOS never revives the old taps, so new ones are made when it's back on.
    func stop() {
        for tap in [modifierTap, keyTap].compactMap({ $0 }) { CFMachPortInvalidate(tap) }
        modifierTap = nil
        keyTap = nil
        gesture = KeyGesture()
    }

    func modeChanged() {
        guard let keyTap else { return }
        let needed = mode() != .idle || gesture.isHoldingKey
        if CGEvent.tapIsEnabled(tap: keyTap) != needed { CGEvent.tapEnable(tap: keyTap, enable: needed) }
    }

    private func makeTap(_ types: [CGEventType]) -> CFMachPort? {
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        let callback: CGEventTapCallBack = { _, type, event, info in
            guard let info else { return Unmanaged.passUnretained(event) }
            let swallow = MainActor.assumeIsolated {
                Unmanaged<KeyListener>.fromOpaque(info).takeUnretainedValue().receive(type, event)
            }
            return swallow ? nil : Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                          options: .defaultTap, eventsOfInterest: mask, callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return nil }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        return tap
    }

    private func receive(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let modifierTap { CGEvent.tapEnable(tap: modifierTap, enable: true) }
            modeChanged()
            return false
        }
        guard event.getIntegerValueField(.eventSourceUserData) != Self.ownEventTag else { return false }
        let key = event.getIntegerValueField(.keyboardEventKeycode)
        gesture.talkKey = .chosen
        if type == .flagsChanged, mode() == .idle, key == gesture.talkKey.code, event.flags.rawValue & gesture.talkKey.flag != 0 {
            DispatchQueue.main.async { self.onKeyDown() }
        }
        let result = gesture.handle(type: type,
                                    key: key,
                                    flags: event.flags,
                                    time: ProcessInfo.processInfo.systemUptime,
                                    presses: type == .flagsChanged ? Self.pressCount() : 0,
                                    mode: mode())
        if let action = result.action {
            // Leave the callback at once: the whole keyboard waits on it.
            DispatchQueue.main.async { self.onAction(action) }
        }
        if type == .keyUp { DispatchQueue.main.async { self.modeChanged() } }
        return result.swallow
    }

    /// How many keys and clicks there have been in total. macOS gives the count, not which keys.
    private static func pressCount() -> UInt32 {
        [CGEventType.keyDown, .leftMouseDown, .rightMouseDown].reduce(0) {
            $0 &+ CGEventSource.counterForEventType(.combinedSessionState, eventType: $1)
        }
    }
}
