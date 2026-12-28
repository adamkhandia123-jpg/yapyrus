import AppKit

@MainActor
enum Paster {
    /// Pastes into the active text box, then puts back whatever was on the clipboard.
    static func paste(_ text: String) {
        let board = NSPasteboard.general
        let saved = (board.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types { if let data = item.data(forType: type) { copy.setData(data, forType: type) } }
            return copy
        }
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

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func pressReturn() { press(key: 36, flags: []) }

    private static func press(key: CGKeyCode, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { continue }
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: KeyListener.ownEventTag)
            event.post(tap: .cgSessionEventTap)
        }
    }
}
