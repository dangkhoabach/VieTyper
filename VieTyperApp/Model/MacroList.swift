import Foundation
import VieTyperCore

/// Why a text shortcut cannot be saved.
enum MacroProblem: Equatable {
    case noShortcut, notOneWord, tooLong, noText, duplicate

    var message: String {
        switch self {
        case .noShortcut: String(localized: "Type the shortcut.", bundle: AppLocale.bundle)
        case .notOneWord: String(localized: "A shortcut is one word of letters, with no spaces, digits or punctuation.", bundle: AppLocale.bundle)
        case .tooLong: String(localized: "A shortcut has 32 letters at most.", bundle: AppLocale.bundle)
        case .noText: String(localized: "Type the text the shortcut stands for.", bundle: AppLocale.bundle)
        case .duplicate: String(localized: "There is already a shortcut with these letters.", bundle: AppLocale.bundle)
        }
    }
}

/// The rules of the list of text shortcuts: what may be added, how the list is kept, and how it
/// is written to and read from a file.
enum MacroList {
    /// What is wrong with a shortcut about to be saved, or nil when nothing is. `original` is the
    /// shortcut being edited, which may keep its own letters.
    static func problem(
        shortcut: String, text: String, in macros: [Macro], replacing original: String? = nil, matchesCase: Bool
    ) -> MacroProblem? {
        if shortcut.isEmpty { return .noShortcut }
        if shortcut.count > 32 { return shortcut.allSatisfy(\.isLetter) ? .tooLong : .notOneWord }
        if !MacroTable.isUsable(shortcut) { return .notOneWord }
        if text.isEmpty { return .noText }
        let taken = macros.contains { $0.shortcut != original && same($0.shortcut, shortcut, matchesCase: matchesCase) }
        return taken ? .duplicate : nil
    }

    /// Whether two shortcuts would be typed the same way.
    static func same(_ lhs: String, _ rhs: String, matchesCase: Bool) -> Bool {
        matchesCase ? lhs == rhs : lhs.lowercased() == rhs.lowercased()
    }

    /// Adds `macro`, or puts it in the place of `original`, and keeps the list in order.
    static func saving(_ macro: Macro, replacing original: String? = nil, in macros: [Macro]) -> [Macro] {
        var macros = macros.filter { $0.shortcut != original && $0.shortcut != macro.shortcut }
        macros.append(macro)
        return sorted(macros)
    }

    static func sorted(_ macros: [Macro]) -> [Macro] {
        macros.sorted {
            let order = $0.shortcut.localizedCaseInsensitiveCompare($1.shortcut)
            return order == .orderedSame ? $0.shortcut < $1.shortcut : order == .orderedAscending
        }
    }

    /// The shortcuts whose letters or text contain `query`.
    static func filter(_ macros: [Macro], by query: String) -> [Macro] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return macros }
        return macros.filter {
            $0.shortcut.localizedCaseInsensitiveContains(query) || $0.text.localizedCaseInsensitiveContains(query)
        }
    }

    // MARK: File

    /// One shortcut a line, a tab between the shortcut and its text. A line break, a tab or a
    /// backslash inside the text is written as `\n`, `\t` or `\\`.
    static func tabSeparated(_ macros: [Macro]) -> String {
        macros.map { "\($0.shortcut)\t\(escaped($0.text))\n" }.joined()
    }

    /// Reads what `tabSeparated` writes. A line with no tab is split at its first colon, the way
    /// other Vietnamese input methods write their lists; a line starting with `;` is a comment.
    /// `skipped` counts the lines that held no usable shortcut.
    static func parse(_ contents: String) -> (macros: [Macro], skipped: Int) {
        var found: [String: String] = [:]
        var order: [String] = []
        var skipped = 0
        for line in contents.split(whereSeparator: \.isNewline) {
            let line = line.hasPrefix("\u{FEFF}") ? line.dropFirst() : line
            if line.hasPrefix(";") || line.allSatisfy(\.isWhitespace) { continue }
            let usesTab = line.contains("\t")
            guard let separator = line.firstIndex(of: usesTab ? "\t" : ":") else {
                skipped += 1
                continue
            }
            let shortcut = line[..<separator].trimmingCharacters(in: .whitespaces)
            let rest = String(line[line.index(after: separator)...])
            let text = usesTab ? unescaped(rest) : rest
            guard MacroTable.isUsable(shortcut), !text.isEmpty else {
                skipped += 1
                continue
            }
            if found[shortcut] == nil { order.append(shortcut) }
            found[shortcut] = text
        }
        return (order.map { Macro(shortcut: $0, text: found[$0] ?? "") }, skipped)
    }

    /// Puts `imported` into `macros`. A shortcut that is already there gets the imported text.
    static func merging(_ imported: [Macro], into macros: [Macro], matchesCase: Bool) -> (macros: [Macro], added: Int, updated: Int) {
        var result = macros
        var added = 0, updated = 0
        for macro in imported {
            if let index = result.firstIndex(where: { same($0.shortcut, macro.shortcut, matchesCase: matchesCase) }) {
                if result[index] != macro { updated += 1 }
                result[index] = macro
            } else {
                result.append(macro)
                added += 1
            }
        }
        return (sorted(result), added, updated)
    }

    private static func escaped(_ text: String) -> String {
        var result = ""
        for character in text {
            switch character {
            case "\\": result += "\\\\"
            case "\t": result += "\\t"
            case "\n", "\r", "\r\n": result += "\\n"
            default: result.append(character)
            }
        }
        return result
    }

    private static func unescaped(_ text: String) -> String {
        var result = ""
        var isEscaped = false
        for character in text {
            if isEscaped {
                switch character {
                case "n": result.append("\n")
                case "t": result.append("\t")
                default: result.append(character)
                }
                isEscaped = false
            } else if character == "\\" {
                isEscaped = true
            } else {
                result.append(character)
            }
        }
        if isEscaped { result.append("\\") }
        return result
    }
}
