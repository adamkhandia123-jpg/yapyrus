import AppKit

@MainActor
enum Paster {
    /// Pastes into the active text box, then puts back whatever was on the clipboard.
    static func paste(_ text: String) {
        let board = NSPasteboard.general
        let saved = contents(of: board)
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        // Asks clipboard-history apps not to keep it.
        item.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        board.clearContents()
        board.writeObjects([item])
        let change = board.changeCount
        press(key: 9, flags: .maskCommand) // V

        Task {
            try? await Task.sleep(for: .milliseconds(900))
            guard board.changeCount == change else { return } // something newer was copied
            board.clearContents()
            if !saved.isEmpty { board.writeObjects(saved) }
        }
    }

    /// Copies whatever is selected in the active app, leaving the clipboard as it was.
    static func selection() async -> String? {
        let board = NSPasteboard.general
        let saved = contents(of: board)
        let before = board.changeCount
        press(key: 8, flags: .maskCommand)
        var text: String?
        for _ in 0..<30 {
            try? await Task.sleep(for: .milliseconds(20))
            if board.changeCount != before { text = board.string(forType: .string); break }
        }
        if board.changeCount != before {
            board.clearContents()
            if !saved.isEmpty { board.writeObjects(saved) }
        }
        return text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? text : nil
    }

    private static func contents(of board: NSPasteboard) -> [NSPasteboardItem] {
        (board.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types { if let data = item.data(forType: type) { copy.setData(data, forType: type) } }
            return copy
        }
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func pressReturn() { press(key: 36, flags: []) }

    static func press(key: CGKeyCode, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { continue }
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: KeyListener.ownEventTag)
            event.post(tap: .cgSessionEventTap)
        }
    }
}
