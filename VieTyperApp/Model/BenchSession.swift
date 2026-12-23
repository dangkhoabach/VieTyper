import AppKit
import Observation
import VieTyperCore

/// A line of text held in memory, standing for an application's document in the try-it field.
/// The caret is always at its end.
final class BenchClient: TextClient {
    private(set) var text = ""

    func selection() -> TextSpan? {
        TextSpan(location: (text as NSString).length, length: 0)
    }

    func text(in range: TextSpan) -> String? {
        let whole = text as NSString
        guard range.location >= 0, range.length >= 0, range.location + range.length <= whole.length else { return nil }
        return whole.substring(with: NSRange(location: range.location, length: range.length))
    }

    func insert(_ inserted: String, replacing range: TextSpan?) {
        let whole = text as NSString
        guard let range, range.location >= 0, range.length >= 0, range.location + range.length <= whole.length else {
            text += inserted
            return
        }
        text = whole.replacingCharacters(in: NSRange(location: range.location, length: range.length), with: inserted)
    }

    /// The try-it field types in place, so nothing is ever shown as a composition.
    func setComposition(_ text: String) {}

    func deleteBackward() {
        if !text.isEmpty { text.removeLast() }
    }

    func clear() { text = "" }

    /// Keeps the line from growing without end. Only between words, when nothing tracks its tail.
    func trim(to limit: Int) {
        if text.count > limit { text = String(text.suffix(limit)) }
    }
}

/// The try-it field: the same engine and composer the input method uses, typing into a line of
/// text in memory. It works before the input method is installed, and what is typed here is
/// never stored or sent anywhere.
@MainActor
@Observable
final class BenchSession {
    /// The words already finished.
    private(set) var sentence = ""
    /// The word being typed, as it stands now.
    private(set) var word = ""
    /// The keys pressed for that word, one string a key.
    private(set) var keys: [String] = []

    private var composer = Composer(mode: .direct)
    private let client = BenchClient()

    static let backspaceCap = "⌫"
    private static let limit = 400

    var isEmpty: Bool { client.text.isEmpty }

    /// Types by the user's settings from the next key on.
    func apply(_ settings: Settings) {
        if composer.engine.config != settings.engineConfig {
            composer.reset()
            composer.engine.config = settings.engineConfig
            keys = []
        }
        composer.editsExistingWords = settings.editsExistingWords
        composer.macros = settings.macroTable
        composer.allowsFallback = false
        composer.isForeignWord = settings.consultsDictionary ? { EnglishWords.contains($0) } : nil
        publish()
    }

    func press(_ key: Key) {
        let handled = composer.handle(key, client: client)
        if !handled {
            // What the application would do with a key the composer leaves to it.
            switch key {
            case .character(let character): client.insert(String(character), replacing: nil)
            case .backspace: client.deleteBackward()
            case .control("\r"), .control("\u{1B}"): return clear()
            case .control, .other: break
            }
        }
        if composer.engine.isEmpty {
            keys = []
            client.trim(to: Self.limit)
        } else {
            switch key {
            case .character(let character): keys.append(String(character))
            case .backspace: keys.append(Self.backspaceCap)
            case .control, .other: break
            }
        }
        publish()
    }

    /// Presses each character of `text` as a key.
    func type(_ text: String) {
        for character in text { press(.character(character)) }
    }

    func clear() {
        composer.reset()
        client.clear()
        keys = []
        publish()
    }

    private func publish() {
        let current = composer.engine.text
        let text = client.text
        if !current.isEmpty, text.hasSuffix(current) {
            word = current
            sentence = String(text.dropLast(current.count))
        } else {
            word = ""
            sentence = text
        }
    }
}

/// Asks the system's spelling checker whether a word is English, as the input method does for a
/// word in which a doubled key took a mark back.
enum EnglishWords {
    static func contains(_ word: String) -> Bool {
        guard word.count > 1 else { return false }
        let misspelled = NSSpellChecker.shared.checkSpelling(
            of: word, startingAt: 0, language: "en", wrap: false, inSpellDocumentWithTag: 0, wordCount: nil)
        return misspelled.location == NSNotFound
    }
}

extension Key {
    /// What a key press means to the composer. Shortcuts and navigation keys are `other`.
    init(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if modifiers.contains(.command) {
            self = .other
            return
        }
        switch event.keyCode {
        case 51:
            self = modifiers.isDisjoint(with: [.option, .control]) ? .backspace : .other
            return
        case 36, 76:
            self = .control("\r")
            return
        case 48:
            self = modifiers.contains(.shift) ? .other : .control("\t")
            return
        case 53:
            self = .control("\u{1B}")
            return
        default:
            break
        }
        guard !modifiers.contains(.control),
              let characters = event.characters, characters.count == 1, let character = characters.first,
              !character.isNewline,
              character.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value != 0x7F && !(0xF700...0xF8FF).contains($0.value) })
        else {
            self = .other
            return
        }
        self = .character(character)
    }
}
