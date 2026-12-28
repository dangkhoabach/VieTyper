/// Turns keys into edits of an application's text, through the engine.
///
/// In `direct` mode the composer never trusts its own memory of the document: before each change
/// it reads back the letters before the caret and only replaces them when they are the word it
/// put there. A caret moved by the mouse, an autocompletion or anything else it cannot see makes
/// it start a new word instead of editing the wrong text.
///
/// An application can answer from what it knew a few keys ago: a browser does while its page is
/// busy, and then both the caret and the text it reports are old, by a word or more when the page
/// is slower than the typing. The composer keeps the forms that the word, and the words typed
/// before it without a pause, have had in the document. An answer that ends with an older form,
/// to a key that came too soon for a hand to have moved the caret, means the application is
/// behind: the word goes on from where the composer left it. With no form in the answer, nothing
/// already written is touched: letters go in as typed, and the words are put right at the first
/// key whose answer shows where they stand, or by `settle` a moment after the last key.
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
    /// Whether the application gives the composer every key it takes. A terminal handles
    /// Backspace, Return and the arrows without a word to the input method. There an answer that
    /// shows an older form of the word is not taken for a late one: a letter may have been deleted.
    public var seesEveryKey = true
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
    /// Direct mode: the words typed before this one without a pause, each with what ended it:
    /// `shown` as it stands in the document and `wanted` as it is to stand there. The two differ
    /// for a word that ended before it could be put right. An application that answers late can
    /// be a word or more behind.
    private var earlier: [(shown: String, wanted: String)] = []
    /// Direct mode: the text of `earlier` as it stands in the document.
    private var lead: String { earlier.map(\.shown).joined() }
    /// Direct mode: every form the lead and the word together have had in the document, oldest
    /// first. The last is `lead` followed by `shown`.
    private var forms: [String] = []
    /// Direct mode: where the lead begins, as far as the application's answers have shown.
    private var lineStart: Int?
    /// Direct mode: an answer without any form of the word was already counted for this word.
    private var counted = false
    /// The word is in an application that is typed in with keys. Such an application can ask for
    /// a commit after every key it takes itself (Wine does), which says nothing about the word.
    public private(set) var keyed = false
    /// Direct mode: answers in a row in which the word was not found, once a word for keys that
    /// came too soon for the caret to have been moved. The application's text cannot be followed.
    private var mismatches = 0
    /// Direct mode: when the first of those answers came.
    private var unfollowedSince: Double?
    /// Direct mode: replacements after which the letters that were to go were still there, since
    /// the last replacement that was seen to arrive. The application does not replace what it is
    /// asked to.
    private var unexplained = 0
    /// Direct mode: the last change, when it replaced letters: where it left the caret, how many
    /// UTF-16 units it took away and what it put in their place.
    private var replacement: (caret: Int, removed: Int, added: String)?
    /// A terminal typed in place: the composition that shows nothing is open, as far as the
    /// composer knows. While it is, the input method opens it again a moment after each key.
    public private(set) var holdsComposition = false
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

    /// How many forms of what was typed are kept: an answer older than that is not recognised.
    static let formLimit = 24
    /// How long the lead may get, in UTF-16 units, before its oldest words are dropped.
    static let leadLimit = 32
    /// How many answers may fail in a row before the application is taken to be unable to
    /// report its text. A person cannot move the caret mid-word that many times running.
    static let mismatchLimit = 3
    /// How long, in seconds, an application that is typed in quickly may show nothing of it before
    /// it is taken to be unable to report its text, and not just late.
    static let lateTime = 2.0
    /// How many replacements may be found not made before the application is taken not to make them.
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
        // A terminal reports no selection either, and has modes of its own.
        if rewritesWithKeys, mode != .terminal, mode != .terminalInPlace, client.selection() == nil {
            return handleWithKeys(key, client)
        }
        // Left open by a terminal typed in place whose mode was changed in the middle of a word.
        if mode != .terminalInPlace { release(client) }
        switch mode {
        case .direct: return handleDirect(key, client)
        case .composition: return handleComposition(key, client)
        case .terminal: return handleComposition(key, client, typesControlKeys: true)
        case .terminalInPlace: return handleTerminalInPlace(key, client)
        }
    }

    /// Ends the word without a key: the application lost the keyboard or asked for a commit.
    public mutating func commit(client: TextClient) {
        if mode != .direct, mode != .terminalInPlace, !keyed, !engine.isEmpty {
            client.insert(engine.finish(isForeignWord: isForeignWord), replacing: nil)
        }
        release(client)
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
            guard let selection, selection.length == 0, case .current = standing(at: selection, client) else {
                reset()
                return false
            }
            caret = selection.location - shown.utf16.count + typed.utf16.count
            if typed != shown { write(typed, over: shown, at: selection, placed: true, client) }
        } else if mode == .terminalInPlace {
            retype(typed, client)
            release(client)
            caret = nil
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
        endWord()
        earlier.removeAll()
        forms.removeAll()
        lineStart = nil
    }

    /// The word is over. What is known about the text before the caret stays.
    private mutating func endWord() {
        shown = ""
        keyed = false
        caretAfterWrite = nil
        notYetShown.removeAll()
        replacement = nil
        counted = false
    }

    /// Makes the word that `character` ended, and that character, the last of the earlier words.
    /// `final` is the word as it was to be left.
    private mutating func carryWord(_ final: String, endedBy character: Character) {
        earlier.append((shown + String(character), final + String(character)))
        endWord()
        forms.append(lead)
        trimLine()
    }

    /// Keeps the earlier words and the forms as short as an answer can be late: the oldest go.
    private mutating func trimLine() {
        if forms.count > Composer.formLimit { forms.removeFirst(forms.count - Composer.formLimit) }
        var gone: [UInt16] = []
        var left = lead.utf16.count
        while left > Composer.leadLimit, let first = earlier.first {
            earlier.removeFirst()
            gone += first.shown.utf16
            left -= first.shown.utf16.count
        }
        guard !gone.isEmpty else { return }
        lineStart = lineStart.map { $0 + gone.count }
        forms = forms.compactMap { form in
            guard form.utf16.count > gone.count, form.utf16.starts(with: gone) else { return nil }
            return String(decoding: Array(form.utf16.dropFirst(gone.count)), as: UTF16.self)
        }
    }

    private mutating func handleDirect(_ key: Key, _ client: TextClient) -> Bool {
        guard var selection = client.selection() else {
            giveUpDirectMode()
            return handleComposition(key, client, typesControlKeys: mode == .terminal)
        }
        // Whether it is known where the word stands, so that letters already written can be replaced.
        var placed = true
        if selection.length > 0, shown.isEmpty || selection.location != caretAfterWrite {
            // Typing replaces the selection; whatever word was tracked is gone.
            engine.reset()
            forgetWord()
        } else {
            switch standing(at: selection, client) {
            case .current: break
            case .behind(let caret): selection = TextSpan(location: caret, length: 0)
            case .unknown: placed = false
            case .gone:
                if mode != .direct { return handleComposition(key, client, typesControlKeys: mode == .terminal) }
            }
        }

        switch key {
        case .character(let character) where engine.accepts(character):
            var continuesWord = false
            // After an earlier word the caret follows the character that ended it.
            if engine.isEmpty, selection.length == 0, trustsSurroundingText, earlier.isEmpty {
                switch wordAtCaret(selection, client) {
                case .none: break
                case .vietnamese(let word) where editsExistingWords && engine.load(word) && engine.canStillChange:
                    shown = word
                    forms = [word]
                    lineStart = selection.location - word.utf16.count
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
            if placed || Composer.extends(old, to: engine.text) {
                write(engine.text, over: old, at: selection, placed: placed, client)
            } else {
                // The letter goes in as typed. The word is put right once it is known where it stands.
                client.insert(String(character), replacing: nil)
                shown = old + String(character)
                forms.append(lead + shown)
                caretAfterWrite = nil
                replacement = nil
            }
            return true
        case .backspace:
            guard !engine.isEmpty else {
                // The application deletes what ended the word before, or something else.
                forgetWord()
                return false
            }
            // The application takes away the completion it added, and the word stays as it is.
            if selection.length > 0 { return false }
            let old = shown
            engine.deleteBackward()
            if engine.text == String(old.dropLast()) {
                // One letter less: the application deletes it the way it always does.
                shown = engine.text
                caretAfterWrite = placed ? selection.location - (old.utf16.count - shown.utf16.count) : nil
                if earlier.isEmpty, shown.isEmpty { forms.removeAll() } else { forms.append(lead + shown) }
                replacement = nil
                return false
            }
            guard placed else {
                // The application deletes a letter, and what is left is not the engine's word any more.
                engine.reset()
                forgetWord()
                return false
            }
            write(engine.text, over: old, at: selection, placed: true, client)
            return true
        case .character, .control, .other:
            guard !engine.isEmpty else {
                // A second space or a mark after one goes with the word before.
                if case .character(let character) = key, !earlier.isEmpty {
                    earlier[earlier.count - 1].shown.append(character)
                    earlier[earlier.count - 1].wanted.append(character)
                    forms.append(lead)
                    trimLine()
                } else {
                    forgetWord()
                }
                return false
            }
            let old = shown
            let final = finished(by: key)
            // A completion is left for Return or an arrow to take; a character replaces it anyway.
            var keepsCompletion = selection.length > 0
            if case .character = key { keepsCompletion = false }
            if final != old, !keepsCompletion, placed || Composer.extends(old, to: final) {
                write(final, over: old, at: selection, placed: placed, client)
            }
            // A character goes in after the word, and the next word can follow at once. Any other
            // key can do anything to the text.
            if case .character(let character) = key { carryWord(final, endedBy: character) } else { forgetWord() }
            return false
        }
    }

    /// Words stand in the document as they were typed, because the application had not shown
    /// where they stood by the time their keys came.
    public var hasUnsettledWords: Bool {
        mode == .direct && !keyed && (shown != engine.text || earlier.contains { $0.shown != $0.wanted })
    }

    /// Puts those words right, when the application now shows the text as the composer left it.
    /// To be called a moment after the last key. Returns whether they are still as typed, which
    /// is the case while the application is behind: it is worth trying again a little later.
    public mutating func settle(client: TextClient) -> Bool {
        guard hasUnsettledWords else { return false }
        let line = lead + shown
        let length = line.utf16.count
        guard let selection = client.selection(), selection.length == 0, selection.location >= length,
              client.text(in: TextSpan(location: selection.location - length, length: length)) == line
        else { return true }
        lineStart = selection.location - length
        mismatches = 0
        write(engine.text, over: shown, at: selection, placed: true, client)
        return false
    }

    /// The word as it is left in the document when `key` ends it.
    private mutating func finished(by key: Key) -> String {
        let word = engine.finish(isForeignWord: isForeignWord)
        if key.isSeparator, let text = macros.text(for: word) { return text }
        return word
    }

    /// What an answer of the application says about the word being typed.
    private enum Standing {
        /// The word is right before the caret, as the composer left it.
        case current
        /// The application has not caught up with its own text: the caret is at this place by now.
        case behind(Int)
        /// No form of the word is in the answer, and no time has passed in which the caret could
        /// have been moved. The word goes on, but nothing already written can be replaced.
        case unknown
        /// The word was forgotten.
        case gone
    }

    /// Looks for what the composer wrote before the caret that the application reports.
    private mutating func standing(at selection: TextSpan, _ client: TextClient) -> Standing {
        // Too soon for the caret to have been moved, by a hand on the mouse or by a key the
        // composer was not given.
        let quick = followsQuickly && seesEveryKey
        // Before a new word there was time to move it: what was typed before says nothing.
        if shown.isEmpty, !quick { forgetWord() }
        let line = lead + shown
        guard !line.isEmpty else { return .current }
        let caret = selection.location
        func ends(with form: String) -> Bool {
            let length = form.utf16.count
            return caret >= length && client.text(in: TextSpan(location: caret - length, length: length)) == form
        }
        if ends(with: line) {
            mismatches = 0
            // A replacement arrived: the application does make them.
            if !notYetShown.isEmpty { unexplained = 0 }
            notYetShown.removeAll()
            lineStart = caret - line.utf16.count
            return .current
        }
        // The caret is where the last write left it and the word reads as it did before a
        // replacement: the application has not caught up with its own text.
        let start = caret - shown.utf16.count
        if start >= 0, !trustsSurroundingText, caret == caretAfterWrite,
           notYetShown.contains(where: { client.text(in: TextSpan(location: start, length: $0.utf16.count)) == $0 }) {
            return .current
        }
        // The caret is farther on by what was to be taken away, and what was put in is right before
        // it: the application added the new letters and left the old ones.
        if let made = replacement, caret == made.caret + made.removed, ends(with: made.added) {
            engine.reset()
            forgetWord()
            unexplained += 1
            if allowsFallback, unexplained >= Composer.unexplainedLimit { giveUpDirectMode() }
            return .gone
        }
        if let behind = lineStartOfLateAnswer(caret: caret, client) {
            lineStart = behind
            if quick {
                mismatches = 0
                return .behind(behind + line.utf16.count)
            }
            // With time to click, the same answer is a caret put back into the word.
            engine.reset()
            forgetWord()
            return .gone
        }
        if !earlier.isEmpty, !shown.isEmpty, ends(with: shown), Composer.canBeginWord(at: caret - shown.utf16.count, client) {
            // The word is there and the earlier words are not, in no form they have had: something
            // else changed the text before the word.
            earlier.removeAll()
            forms = [shown]
            mismatches = 0
            notYetShown.removeAll()
            lineStart = caret - shown.utf16.count
            return .current
        }
        if quick {
            if !counted {
                counted = true
                if mismatches == 0 { unfollowedSince = lastKeyTime }
                mismatches += 1
            }
            // An application that answers late shows something of what was typed before long.
            if allowsFallback, mismatches >= Composer.mismatchLimit, let now = lastKeyTime,
               unfollowedSince.map({ now - $0 >= Composer.lateTime }) ?? true {
                giveUpDirectMode()
                return .gone
            }
            return .unknown
        }
        engine.reset()
        forgetWord()
        mismatches += 1
        if allowsFallback, mismatches >= Composer.mismatchLimit { giveUpDirectMode() }
        return .gone
    }

    /// Where the lead begins when the application's answer is an older view of what was typed, nil
    /// when the answer cannot be read that way. A browser reports the caret and the text apart, and
    /// one can be older than the other. The caret then stands where one of the forms ended, and the
    /// text from the start of the lead is one of the forms, not always the same.
    private func lineStartOfLateAnswer(caret: Int, _ client: TextClient) -> Int? {
        // Each stretch of the text is asked for once.
        var answers: [[Int]: String?] = [:]
        func text(_ start: Int, _ length: Int) -> String? {
            if let known = answers[[start, length]] { return known }
            let answer = start >= 0 ? client.text(in: TextSpan(location: start, length: length)) : nil
            answers[[start, length]] = answer
            return answer
        }
        // After a letter, what reads like a form is the end of other text.
        func canBegin(at start: Int) -> Bool {
            guard start > 0 else { return start == 0 }
            guard let before = text(start - 1, 1)?.first else { return false }
            return !Composer.isWordLetter(before)
        }
        // The start that earlier answers showed comes first, then the others, newest form first.
        var starts = forms.reversed().map { caret - $0.utf16.count }
        if let lineStart, let known = starts.firstIndex(of: lineStart) { starts.swapAt(0, known) }
        return starts.first { start in
            canBegin(at: start) && forms.contains { text(start, $0.utf16.count) == $0 }
        }
    }

    /// Whether a word can begin at `start`: at the start of the text or after something that is
    /// not a letter.
    private static func canBeginWord(at start: Int, _ client: TextClient) -> Bool {
        guard start > 0 else { return start == 0 }
        guard let before = client.text(in: TextSpan(location: start - 1, length: 1))?.first else { return false }
        return !isWordLetter(before)
    }

    /// Whether `new` is `old` with letters added at its end, which needs no replacement.
    private static func extends(_ old: String, to new: String) -> Bool {
        new.count >= old.count && zip(old, new).allSatisfy { $0 == $1 }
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
    /// What is selected after the caret, a completion, goes with the part that is replaced. When
    /// it is known where the word stands (`placed`), an earlier word that could not be put right
    /// as it ended is put right in the same change.
    private mutating func write(_ new: String, over old: String, at selection: TextSpan, placed: Bool, _ client: TextClient) {
        let from = lead + old
        if placed {
            for index in earlier.indices { earlier[index].shown = earlier[index].wanted }
        }
        let to = lead + new
        let kept = zip(from, to).prefix { $0 == $1 }.count
        let removed = String(from.dropFirst(kept)).utf16.count
        let added = String(to.dropFirst(kept))
        replacement = nil
        if removed == 0 {
            if !added.isEmpty { client.insert(added, replacing: nil) }
        } else {
            client.insert(added, replacing: TextSpan(location: selection.location - removed, length: removed + selection.length))
            if !old.isEmpty { notYetShown.append(old) }
            if !added.isEmpty {
                replacement = (selection.location - removed + added.utf16.count, removed, added)
            }
        }
        if old.isEmpty, earlier.isEmpty { lineStart = selection.location }
        shown = new
        if to.isEmpty { forms.removeAll() } else { forms.append(to) }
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

    // MARK: A terminal typed in place

    /// The word goes into the terminal as it is typed, and each change is typed over it. That
    /// takes no answer from the terminal, only every key, and a terminal passes Backspace, Return
    /// and the arrows on only while a composition is open: one that shows nothing is kept open
    /// from the first letter of a word to its end.
    private mutating func handleTerminalInPlace(_ key: Key, _ client: TextClient) -> Bool {
        // Left open by a word that was forgotten without a word to the terminal.
        if engine.isEmpty { release(client) }
        switch key {
        case .character(let character) where engine.accepts(character):
            engine.type(character)
            retype(engine.text, client)
            hold(client)
            return true
        case .backspace:
            guard !engine.isEmpty else { return false }
            engine.deleteBackward()
            retype(engine.text, client)
            if engine.isEmpty {
                release(client)
                forgetWord()
            } else {
                hold(client)
            }
            return true
        case .character(let character), .control(let character):
            guard !engine.isEmpty else { return false }
            // The key comes after the last change to the word, and the terminal would drop one
            // that is not a character: it is typed with the word.
            retype(finished(by: key), client, then: String(character))
            forgetWord()
            return true
        case .other:
            guard !engine.isEmpty else { return false }
            retype(finished(by: key), client)
            release(client)
            forgetWord()
            // The terminal drops the key, as it does in `terminal` mode. The input method types
            // an arrow in its place.
            return false
        }
    }

    /// Types `new` over the word before the caret of a terminal, and `ending` after it: a delete
    /// character for each character that has to go, then the rest.
    private mutating func retype(_ new: String, _ client: TextClient, then ending: String = "") {
        let kept = zip(shown, new).prefix { $0 == $1 }.count
        let text = String(repeating: "\u{7F}", count: shown.count - kept) + String(new.dropFirst(kept)) + ending
        if !text.isEmpty {
            // What is typed takes the place of the composition.
            client.insert(text, replacing: nil)
            holdsComposition = false
        }
        shown = new
    }

    private mutating func hold(_ client: TextClient) {
        client.holdComposition(true)
        holdsComposition = true
    }

    private mutating func release(_ client: TextClient) {
        guard holdsComposition else { return }
        client.holdComposition(false)
        holdsComposition = false
    }
}
