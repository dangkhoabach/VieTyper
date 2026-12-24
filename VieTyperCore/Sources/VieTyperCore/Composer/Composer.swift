/// Turns keys into edits of an application's text, through the engine.
///
/// In `direct` mode the composer never trusts its own memory of the document: before each change
/// it reads back the letters before the caret and only replaces them when they are the word it
/// put there. A caret moved by the mouse, an autocompletion or anything else it cannot see makes
/// it start a new word instead of editing the wrong text.
///
/// One change made by the application is part of the word: a selection that begins where the
/// last write left the caret. The address field of a browser adds the rest of an address it
/// knows after each key and selects what it added. The word goes on before that completion, and
/// a replacement takes the completion with it.
///
/// An application that reports no selection at all cannot be read or replaced: a Windows program
/// run by Wine is one. When the owner can send keys (`rewritesWithKeys`), a word is corrected
/// there the way a hand would do it, with Backspace and the letters again, and the composer has
/// only its own memory of the word to go by.
public struct Composer {
    public var engine: Engine
    public private(set) var mode: OutputMode
    /// Says whether a string is a word of another language the user writes. See `Engine.finish`.
    public var isForeignWord: ((String) -> Bool)?
    /// Whether a tone or mark key typed right after a word already in the document edits that word.
    public var editsExistingWords = true
    /// Whether what the application says is around the caret is believed when a word begins.
    /// Chromium answers from a copy that a page's own script does not update: after a chat box
    /// empties itself it still reports the message just sent. There a word always starts from
    /// nothing, and only text the composer wrote itself is ever read back and replaced. The same
    /// copy can be one replacement behind (measured in the editor of Visual Studio Code: the caret
    /// is reported where it is, the text as it was before the last replacement, until the next
    /// letter is added), so an answer that shows the word as it was before is accepted there too.
    public var trustsSurroundingText = true
    /// The user's text shortcuts. A shortcut is replaced when its word ends with a typed
    /// character, Return or Tab, never when the caret simply moves away.
    public var macros = MacroTable()
    /// The mode to change to when an application cannot be driven in `direct` mode.
    public var fallbackMode = OutputMode.composition
    /// Whether wrong answers from the application make the composer leave `direct` mode. Off when
    /// the user chose that mode for the application; an application that reports no selection at
    /// all is left in any case, since nothing can be replaced in it.
    public var allowsFallback = true
    /// Whether an application that reports no selection is typed in with keys: letters go to it
    /// as they are typed, and a change to letters already there is made by `TextClient.rewrite`.
    /// Without it such an application gets a composition, which it may not show.
    public var rewritesWithKeys = false
    /// Set when an application could not be driven in `direct` mode and the composer changed to
    /// `fallbackMode` on its own. The owner reads it to remember that for the application.
    public private(set) var gaveUpDirectMode = false

    /// Direct mode: the current word as the composer last wrote it.
    private var shown = ""
    /// Direct mode: where the last write left the caret.
    private var caretAfterWrite: Int?
    /// Direct mode: what the word was before each replacement the application has not shown yet.
    private var notYetShown: [String] = []
    /// The word is in an application that is typed in with keys. Such an application can ask for
    /// a commit after every key it takes itself (Wine does), which says nothing about the word.
    public private(set) var keyed = false
    /// Direct mode: read-backs that did not match in a row.
    private var mismatches = 0
    /// Direct mode: read-backs that did not match although the key came too soon after the last
    /// one for the user to have moved the caret. The application's answers cannot be trusted.
    private var unexplained = 0
    /// Composition mode: the rest of this word is plain text and goes straight to the application.
    private var passingThrough = false
    /// Composition mode: where the caret has to be for the word that is passing through to still
    /// be the one being typed.
    private var passingCaret = 0
    /// Composition mode: the text last shown as the composition.
    private var composed = ""
    /// The user asked for the rest of this word as plain keys (`leaveWordPlain`).
    private var plain = false
    /// Where the caret has to be for that word to still be the one being typed; nil when the
    /// application does not say where the caret is.
    private var plainCaret: Int?
    private var lastKeyTime: Double?
    /// This key came too soon after the last one for a hand to have used the mouse in between.
    private var followsQuickly = false

    /// How many read-backs may fail in a row before the application is taken to be unable to
    /// report its text. A person cannot move the caret mid-word that many times running.
    static let mismatchLimit = 3
    /// How many read-backs may fail with no time for the caret to have been moved.
    static let unexplainedLimit = 2
    /// The shortest time, in seconds, in which a hand can leave the keys, click and type again.
    static let reachTime = 0.25
    /// How far the reported caret may be from the expected one while a plain word passes through.
    static let caretSlack = 2
    /// How far back the composer looks for a word to pick up. Longer than any Vietnamese word.
    static let lookBehind = 12

    public init(engine: Engine = Engine(), mode: OutputMode = .direct) {
        self.engine = engine
        self.mode = mode
    }

    public mutating func setMode(_ newMode: OutputMode) {
        guard newMode != mode else { return }
        reset()
        mode = newMode
        // Asked to try again: what went wrong before no longer counts.
        if newMode == .direct {
            gaveUpDirectMode = false
            mismatches = 0
            unexplained = 0
        }
    }

    /// Handles one key. Returns true when the key is used up; false when the application should
    /// handle it as usual. `time` is when the key was pressed, in seconds on any clock; without
    /// it every key counts as pressed long after the one before.
    public mutating func handle(_ key: Key, client: TextClient, at time: Double? = nil) -> Bool {
        if let time, let lastKeyTime {
            followsQuickly = time - lastKeyTime < Composer.reachTime && time >= lastKeyTime
        } else {
            followsQuickly = false
        }
        lastKeyTime = time
        if plain {
            if staysPlain(key, client) { return false }
            plain = false
        }
        // A terminal reports no selection either, and has a mode of its own.
        if rewritesWithKeys, mode != .terminal, client.selection() == nil { return handleWithKeys(key, client) }
        switch mode {
        case .direct: return handleDirect(key, client)
        case .composition: return handleComposition(key, client)
        case .terminal: return handleComposition(key, client, typesControlKeys: true)
        }
    }

    /// Ends the word without a key: the application lost the keyboard or asked for a commit.
    public mutating func commit(client: TextClient) {
        if mode != .direct, !keyed, !engine.isEmpty {
            client.insert(engine.finish(isForeignWord: isForeignWord), replacing: nil)
        }
        reset()
    }

    /// Forgets the word being typed without touching the application.
    public mutating func reset() {
        engine.reset()
        forgetWord()
        passingThrough = false
        composed = ""
        plain = false
    }

    // MARK: A word left plain

    /// Turns the word being typed back into the keys as they were typed and leaves the rest of
    /// it alone, for a word that is spelled like a Vietnamese one but is not meant as one.
    /// Returns false when no word was being typed.
    @discardableResult
    public mutating func leaveWordPlain(client: TextClient) -> Bool {
        guard !engine.isEmpty else { return false }
        let typed = engine.typedKeys ?? engine.text
        let selection = client.selection()
        let caret: Int?
        if keyed {
            if typed != shown { rewrite(typed, over: shown, client) }
            caret = nil
        } else if mode == .direct {
            guard let selection, selection.length == 0, confirmShown(before: selection, client) else {
                reset()
                return false
            }
            caret = selection.location - shown.utf16.count + typed.utf16.count
            if typed != shown { write(typed, over: shown, at: selection, client) }
        } else {
            caret = selection.map { $0.location - composed.utf16.count + typed.utf16.count }
            client.insert(typed, replacing: nil)
        }
        reset()
        plain = true
        plainCaret = caret
        return true
    }

    /// Whether `key` still belongs to the word that was left plain.
    private mutating func staysPlain(_ key: Key, _ client: TextClient) -> Bool {
        let step: Int
        switch key {
        case .character(let character) where character.isASCII && (character.isLetter || character.isNumber): step = 1
        case .backspace: step = -1
        case .character, .control, .other: return false
        }
        guard let expected = plainCaret else { return true }
        if !followsQuickly {
            // As for a word that passes through: a caret this close is the same word.
            guard let selection = client.selection(), selection.length == 0,
                  abs(selection.location - expected) <= Composer.caretSlack else { return false }
            plainCaret = selection.location + step
        } else {
            plainCaret = expected + step
        }
        return true
    }

    // MARK: Direct mode

    private mutating func forgetWord() {
        shown = ""
        keyed = false
        caretAfterWrite = nil
        notYetShown.removeAll()
    }

    private mutating func handleDirect(_ key: Key, _ client: TextClient) -> Bool {
        guard let selection = client.selection() else {
            giveUpDirectMode()
            return handleComposition(key, client, typesControlKeys: mode == .terminal)
        }
        if selection.length > 0, shown.isEmpty || selection.location != caretAfterWrite {
            // Typing replaces the selection; whatever word was tracked is gone.
            engine.reset()
            forgetWord()
        } else if !confirmShown(before: selection, client) {
            if mode != .direct { return handleComposition(key, client, typesControlKeys: mode == .terminal) }
        }

        switch key {
        case .character(let character) where engine.accepts(character):
            var continuesWord = false
            if engine.isEmpty, selection.length == 0, trustsSurroundingText {
                switch wordAtCaret(selection, client) {
                case .none: break
                case .vietnamese(let word) where editsExistingWords && engine.load(word) && engine.canStillChange:
                    shown = word
                    continuesWord = true
                case .vietnamese, .other:
                    // The key goes into a word that is not VieTyper's to change.
                    return leavePlain(from: selection.location + 1)
                }
            }
            let old = shown
            engine.type(character)
            if continuesWord, !engine.canStillChange {
                // With this key the word is no longer Vietnamese, and what it was before it came
                // into the document is not known: it stays as it is.
                return leavePlain(from: selection.location + 1)
            }
            write(engine.text, over: old, at: selection, client)
            return true
        case .backspace:
            guard !engine.isEmpty else { return false }
            // The application takes away the completion it added, and the word stays as it is.
            if selection.length > 0 { return false }
            let old = shown
            engine.deleteBackward()
            if engine.text == String(old.dropLast()) {
                // One letter less: the application deletes it the way it always does.
                shown = engine.text
                caretAfterWrite = selection.location - (old.utf16.count - shown.utf16.count)
                return false
            }
            write(engine.text, over: old, at: selection, client)
            return true
        case .character, .control, .other:
            guard !engine.isEmpty else { return false }
            let old = shown
            let final = finished(by: key)
            // A completion is left for Return or an arrow to take; a character replaces it anyway.
            var keepsCompletion = selection.length > 0
            if case .character = key { keepsCompletion = false }
            if final != old, !keepsCompletion { write(final, over: old, at: selection, client) }
            forgetWord()
            return false
        }
    }

    /// The word as it is left in the document when `key` ends it.
    private mutating func finished(by key: Key) -> String {
        let word = engine.finish(isForeignWord: isForeignWord)
        if key.isSeparator, let text = macros.text(for: word) { return text }
        return word
    }

    /// Checks that the word the composer wrote is still right before the caret. When it is not,
    /// the word is forgotten. Returns false when anything was forgotten.
    private mutating func confirmShown(before selection: TextSpan, _ client: TextClient) -> Bool {
        guard !shown.isEmpty else { return true }
        let length = shown.utf16.count
        let start = selection.location - length
        if start >= 0 {
            if client.text(in: TextSpan(location: start, length: length)) == shown {
                mismatches = 0
                notYetShown.removeAll()
                return true
            }
            // The caret is where the last write left it and the word reads as it did before a
            // replacement: the application has not caught up with its own text.
            if !trustsSurroundingText, selection.location == caretAfterWrite,
               notYetShown.contains(where: { client.text(in: TextSpan(location: start, length: $0.utf16.count)) == $0 }) {
                return true
            }
        }
        engine.reset()
        forgetWord()
        mismatches += 1
        if followsQuickly { unexplained += 1 }
        if allowsFallback, mismatches >= Composer.mismatchLimit || unexplained >= Composer.unexplainedLimit {
            giveUpDirectMode()
        }
        return false
    }

    /// What the caret stands in or right after.
    private enum WordAtCaret {
        /// No word: the caret follows a space, a mark or nothing.
        case none
        /// The caret is at the end of a word in Vietnamese letters, which the engine may take over.
        case vietnamese(String)
        /// The caret is inside a word, or after one too long or too strange to be Vietnamese.
        case other
    }

    private func wordAtCaret(_ selection: TextSpan, _ client: TextClient) -> WordAtCaret {
        let start = max(0, selection.location - Composer.lookBehind)
        guard start < selection.location,
              let before = client.text(in: TextSpan(location: start, length: selection.location - start))
        else { return .none }
        let word = String(before.reversed().prefix(while: Composer.isWordLetter).reversed())
        let follows = client.text(in: TextSpan(location: selection.location, length: 1))?.first
        let insideWord = follows.map(Composer.isWordLetter) ?? false
        if word.isEmpty { return insideWord ? .other : .none }
        // A word that fills the whole look-behind began before it.
        if insideWord || (start > 0 && word.count == before.count) { return .other }
        return .vietnamese(word)
    }

    /// Forgets the word and lets the rest of it go to the application untouched.
    private mutating func leavePlain(from caret: Int) -> Bool {
        engine.reset()
        forgetWord()
        plain = true
        plainCaret = caret
        return false
    }

    private static func isWordLetter(_ character: Character) -> Bool {
        (character.isASCII && character.isLetter) || Letter.decomposed[Character(character.lowercased())] != nil
    }

    /// Replaces `old`, which ends at the caret, with `new`, touching only the part that differs.
    /// What is selected after the caret, a completion, goes with the part that is replaced.
    private mutating func write(_ new: String, over old: String, at selection: TextSpan, _ client: TextClient) {
        let kept = zip(old, new).prefix { $0 == $1 }.count
        let removed = String(old.dropFirst(kept)).utf16.count
        let added = String(new.dropFirst(kept))
        if removed == 0 {
            if !added.isEmpty { client.insert(added, replacing: nil) }
        } else {
            client.insert(added, replacing: TextSpan(location: selection.location - removed, length: removed + selection.length))
            notYetShown.append(old)
        }
        shown = new
        caretAfterWrite = selection.location - removed + added.utf16.count
    }

    private mutating func giveUpDirectMode() {
        reset()
        mismatches = 0
        unexplained = 0
        mode = fallbackMode == .direct ? .composition : fallbackMode
        gaveUpDirectMode = true
    }

    // MARK: Typing with keys

    /// The pointer was pressed somewhere: the caret may be in another place, and a word typed
    /// with keys cannot be checked against the application.
    public mutating func pointerPressed() {
        if keyed { reset() }
    }

    private mutating func handleWithKeys(_ key: Key, _ client: TextClient) -> Bool {
        if !keyed {
            // Whatever was being typed another way does not belong to this application.
            reset()
        }
        switch key {
        case .character(let character) where engine.accepts(character):
            let old = shown
            engine.type(character)
            keyed = true
            if engine.text == old + String(character) {
                // One letter more: the key types it.
                shown = engine.text
                return false
            }
            rewrite(engine.text, over: old, client)
            return true
        case .backspace:
            guard !engine.isEmpty else { return false }
            let old = shown
            engine.deleteBackward()
            if engine.text == String(old.dropLast()) {
                shown = engine.text
                if engine.isEmpty { keyed = false }
                return false
            }
            rewrite(engine.text, over: old, client)
            return true
        case .character, .control, .other:
            guard !engine.isEmpty else { return false }
            let old = shown
            let final = finished(by: key)
            // The key comes after the word it ends, so it is pressed again behind the letters.
            // Only a key that types something is: a shortcut pressed again could mean another
            // thing, so before one the word stays as it is.
            let changes = final != old && key.isSeparator
            if changes { rewrite(final, over: old, client, repeatsKey: true) }
            forgetWord()
            return changes
        }
    }

    /// Changes `old`, which the application has before its caret, into `new` with keys.
    private mutating func rewrite(_ new: String, over old: String, _ client: TextClient, repeatsKey: Bool = false) {
        let kept = zip(old, new).prefix { $0 == $1 }.count
        client.rewrite(last: old.count - kept, with: String(new.dropFirst(kept)), repeatsKey: repeatsKey)
        shown = new
    }

    // MARK: Composition mode

    private mutating func handleComposition(_ key: Key, _ client: TextClient, typesControlKeys: Bool = false) -> Bool {
        if passingThrough, !followsQuickly {
            // Chromium answers from a copy of its text that can be a key or two behind, so a caret
            // that close to where it should be is taken as the same word; anything farther was
            // moved by something the composer did not see, and starts another word.
            if let selection = client.selection(), selection.length == 0,
               abs(selection.location - passingCaret) <= Composer.caretSlack {
                passingCaret = selection.location
            } else {
                passingThrough = false
            }
        }
        switch key {
        case .character(let character) where engine.accepts(character) && !passingThrough:
            engine.type(character)
            if engine.isPlainText, !typesControlKeys, !macros.couldStart(with: engine.text),
               let caret = client.selection()?.location {
                // Not Vietnamese: no reason to hold the word back from the application. A terminal
                // is the exception, because it would not say when the word ends.
                let word = engine.finish()
                client.insert(word, replacing: nil)
                passingThrough = true
                passingCaret = caret - composed.utf16.count + word.utf16.count
                composed = ""
            } else {
                show(engine.text, client)
            }
            return true
        case .backspace:
            if passingThrough { passingCaret -= 1 }
            guard !engine.isEmpty else { return false }
            engine.deleteBackward()
            show(engine.text, client)
            return true
        case .character(let character):
            if passingThrough, character.isASCII, character.isLetter {
                passingCaret += 1
                return false
            }
            fallthrough
        case .control, .other:
            let wasComposing = !engine.isEmpty
            passingThrough = false
            composed = ""
            guard wasComposing else { return false }
            let word = finished(by: key)
            if typesControlKeys, case .control(let character) = key {
                // The terminal would drop the key: it goes in with the word.
                client.insert(word + String(character), replacing: nil)
                return true
            }
            client.insert(word, replacing: nil)
            return false
        }
    }

    private mutating func show(_ text: String, _ client: TextClient) {
        client.setComposition(text)
        composed = text
    }
}
