/// One text shortcut: typing `shortcut` and ending the word writes `text` instead.
public struct Macro: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var shortcut: String
    public var text: String

    public var id: String { shortcut }

    public init(shortcut: String, text: String) {
        self.shortcut = shortcut
        self.text = text
    }
}

/// The user's text shortcuts, ready to be looked up while typing.
public struct MacroTable: Sendable {
    private var exact: [String: String] = [:]
    private var folded: [String: String] = [:]
    private var prefixes: Set<String> = []
    /// When false, "Vn" and "VN" also find the shortcut "vn" and the text follows their capitals.
    public var matchesCase: Bool

    public var isEmpty: Bool { exact.isEmpty }

    public init(_ macros: [Macro] = [], matchesCase: Bool = false) {
        self.matchesCase = matchesCase
        for macro in macros where MacroTable.isUsable(macro.shortcut) && !macro.text.isEmpty {
            exact[macro.shortcut] = macro.text
            let lowered = macro.shortcut.lowercased()
            if folded[lowered] == nil { folded[lowered] = macro.text }
            var prefix = ""
            for character in lowered {
                prefix.append(character)
                prefixes.insert(prefix)
            }
        }
    }

    /// A shortcut is one word of letters, so that it is typed like any other word.
    public static func isUsable(_ shortcut: String) -> Bool {
        !shortcut.isEmpty && shortcut.count <= 32 && shortcut.allSatisfy { $0.isLetter }
    }

    /// Whether some shortcut starts with `word`, which means the word is not finished yet.
    public func couldStart(with word: String) -> Bool {
        prefixes.contains(word.lowercased())
    }

    /// The text for `word`, or nil when it is no shortcut.
    public func text(for word: String) -> String? {
        if let text = exact[word] { return text }
        guard !matchesCase, let text = folded[word.lowercased()] else { return nil }
        if word.count > 1, word == word.uppercased(), word != word.lowercased() { return text.uppercased() }
        if let first = word.first, first.isUppercase { return text.prefix(1).uppercased() + text.dropFirst() }
        return text
    }
}
