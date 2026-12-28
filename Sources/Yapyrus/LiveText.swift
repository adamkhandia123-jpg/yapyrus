enum LiveText {
    /// The newest word is often half-spoken and guessed wrongly, so it waits until two looks agree on it.
    static func steady(_ text: String, previous: String) -> String {
        let words = text.split(separator: " ")
        let before = previous.split(separator: " ")
        guard let last = words.last else { return "" }
        func bare(_ word: Substring) -> String { word.lowercased().filter { $0.isLetter || $0.isNumber } }
        let agreed = before.count >= words.count && bare(before[words.count - 1]) == bare(last)
        return (agreed ? words : words.dropLast()).joined(separator: " ")
    }
}
