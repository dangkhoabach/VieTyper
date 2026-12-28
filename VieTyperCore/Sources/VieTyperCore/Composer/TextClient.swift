/// A stretch of the application's text, in UTF-16 units.
public struct TextSpan: Equatable, Sendable {
    public var location: Int
    public var length: Int

    public init(location: Int, length: Int) {
        self.location = location
        self.length = length
    }
}

/// What the composer needs from the application that has the keyboard.
public protocol TextClient {
    /// The selection, or nil when the application does not report one.
    func selection() -> TextSpan?
    /// The text in `range`, or nil when the application cannot read it back.
    func text(in range: TextSpan) -> String?
    /// Inserts `text` over `range`, or at the selection when `range` is nil.
    func insert(_ text: String, replacing range: TextSpan?)
    /// Shows `text` as the word still being composed. An empty string removes it.
    func setComposition(_ text: String)
    /// Opens a composition that shows nothing, or with `false` closes it. A terminal passes
    /// Backspace, Return and the arrows on to the input method only while a composition is open.
    func holdComposition(_ open: Bool)
    /// Has the application take away the `count` characters before the caret the way the Backspace
    /// key does, and writes `text` where they were. For an application whose text cannot be
    /// replaced from outside. With `repeatsKey` the key being handled is not used up by this: it
    /// is pressed again once the text is in.
    func rewrite(last count: Int, with text: String, repeatsKey: Bool)
}

extension TextClient {
    /// Only an application that reports no selection is rewritten with keys.
    public func rewrite(last count: Int, with text: String, repeatsKey: Bool) {}
    /// Only a terminal is typed in with a composition that shows nothing.
    public func holdComposition(_ open: Bool) {}
}

/// A key as the composer sees it.
public enum Key: Equatable, Sendable {
    case character(Character)
    case backspace
    /// Return, Tab, Escape or a Control key: ends the word and belongs to the application. The
    /// character is the one the key stands for ("\r", "\t", "\u{1B}", "\u{03}" for Control-C).
    case control(Character)
    /// Arrows, shortcuts: anything else that ends the word and belongs to the application.
    case other

    /// Whether the key ends a word the way a space does. Only such a key expands a text shortcut.
    var isSeparator: Bool {
        switch self {
        case .character: true
        case .control(let character): character == "\r" || character == "\t"
        case .backspace, .other: false
        }
    }
}

/// How the word being typed reaches the application.
public enum OutputMode: String, Codable, Sendable, CaseIterable {
    /// Each change replaces the letters already in the document. Nothing is underlined.
    case direct
    /// The word stays in the application's composition area until it ends.
    case composition
    /// For terminals: as `composition`, and a Return, Tab, Escape or Control key that ends the word
    /// is typed after it as its character. A terminal drops such a key when it is pressed while a
    /// composition is open, and tells the input method nothing about keys pressed outside one.
    case terminal
    /// For a terminal that draws nothing for a composition without visible text: each change is
    /// typed over the letters already there, with a delete character for every one that goes, and
    /// such a composition is kept open while the word lasts, so that the terminal goes on passing
    /// every key to the input method. Nothing is underlined.
    case terminalInPlace
}
