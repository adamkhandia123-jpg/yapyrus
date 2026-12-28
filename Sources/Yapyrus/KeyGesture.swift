import CoreGraphics
import Foundation

enum DictationMode { case idle, listening, transcribing, answering }

enum KeyAction: Equatable { case toggle, note, send, cancel }

/// Decides what each key press means. Pure logic, so it can be tested without a keyboard.
struct KeyGesture {
    static let rightOption: Int64 = 61
    static let returnKeys: Set<Int64> = [36, 76]
    static let escape: Int64 = 53
    static let rightOptionFlag: UInt64 = 0x40
    static let maxTap: TimeInterval = 0.5
    static let doubleTap: TimeInterval = 0.4
    static let otherModifiers: CGEventFlags = [.maskCommand, .maskControl, .maskShift]

    private var optionDown: (time: TimeInterval, presses: UInt32)?
    private var lastTap: TimeInterval?
    private var swallowedKeys: Set<Int64> = []

    var isHoldingKey: Bool { !swallowedKeys.isEmpty }

    /// `presses` counts every key and click so far; if it moved, Option was used with something else.
    /// Returns the action, if any, and whether to hide the key from other apps.
    mutating func handle(type: CGEventType, key: Int64, flags: CGEventFlags,
                         time: TimeInterval, presses: UInt32, mode: DictationMode) -> (action: KeyAction?, swallow: Bool) {
        switch type {
        case .flagsChanged:
            guard key == Self.rightOption else { optionDown = nil; return (nil, false) }
            if flags.rawValue & Self.rightOptionFlag != 0 {
                let clean = flags.intersection(Self.otherModifiers).isEmpty
                optionDown = clean ? (time, presses) : nil
                return (nil, false)
            }
            defer { optionDown = nil }
            guard let down = optionDown, time - down.time <= Self.maxTap, presses == down.presses else { return (nil, false) }
            // The first tap has already started listening, so a second one only changes where the words go.
            if mode == .listening, let last = lastTap, time - last <= Self.doubleTap {
                lastTap = nil
                return (.note, false)
            }
            lastTap = time
            return (.toggle, false)

        case .keyDown:
            if swallowedKeys.contains(key) { return (nil, true) } // key repeat
            guard mode != .idle,
                  flags.intersection(Self.otherModifiers.union(.maskAlternate)).isEmpty else { return (nil, false) }
            if Self.returnKeys.contains(key), mode != .answering {
                swallowedKeys.insert(key)
                return (.send, true)
            }
            if key == Self.escape, mode != .transcribing {
                swallowedKeys.insert(key)
                return (.cancel, true)
            }
            return (nil, false)

        case .keyUp:
            return (nil, swallowedKeys.remove(key) != nil)

        default:
            return (nil, false)
        }
    }
}
