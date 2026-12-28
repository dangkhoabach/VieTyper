import Foundation
import Testing
@testable import VieTyperCore

/// A text field that behaves like an application: it holds text, a caret and a composition area,
/// and can be told to misbehave the way some applications do.
final class FakeClient: TextClient {
    var units: [UInt16] = []
    var caret = 0
    var selected = 0
    var composition = ""
    var reportsSelection = true
    var canReadText = true
    /// Inserts at the caret and leaves the range it was asked to replace alone.
    var ignoresReplacementRange = false
    /// Like Chromium: the caret is reported as it was this many edits ago.
    var selectionLag = 0
    private var caretHistory: [Int] = []
    /// Like a browser whose page is busy: the caret and the text are both reported as they were
    /// this many changes ago.
    var answersBehind = 0
    /// The text alone is older still, by this many changes: a browser reports the two apart.
    var textFurtherBehind = 0
    private var past: [(units: [UInt16], caret: Int)] = []
    /// A terminal: a key that is not a character is dropped when it is pressed while a composition
    /// is open, and a carriage return typed by the input method starts a new line. A delete
    /// character typed by the input method takes away the character before the caret.
    var isTerminal = false
    /// The composition that shows nothing is open, and how often it was opened.
    var holding = false
    var holds = 0
    /// Like the editor of Visual Studio Code: after a replacement the text is reported as it was
    /// before it, until letters are added again. The caret is reported where it is.
    var showsReplacementsLate = false
    private var unitsBeforeReplacement: [UInt16]?
    /// The address field of a browser: when what is typed begins one of these, the field adds the
    /// rest after the caret and selects it.
    var completions: [String] = []
    var edits = 0
    /// How often the application was rewritten with keys, and how many Backspaces that took.
    var rewrites = 0
    var backspacesSent = 0
    /// A rewrite asked for the key that caused it to be pressed again.
    var repeatsKey = false

    init(_ text: String = "") {
        units = Array(text.utf16)
        caret = units.count
        past = [(units, caret)]
    }

    /// The text and the caret that questions are answered from.
    private var answered: (units: [UInt16], caret: Int)? {
        guard answersBehind + textFurtherBehind > 0 else { return nil }
        let caret = past[max(0, past.count - 1 - answersBehind)].caret
        return (past[max(0, past.count - 1 - answersBehind - textFurtherBehind)].units, caret)
    }

    var text: String { String(decoding: units, as: UTF16.self) }
    /// The text up to the caret: what was typed, without a completion selected after it.
    var typed: String { String(decoding: units[..<caret], as: UTF16.self) }
    /// What a person would see: the text with the composition at the caret.
    var display: String {
        String(decoding: units[..<caret] + Array(composition.utf16) + units[caret...], as: UTF16.self)
    }

    func selection() -> TextSpan? {
        guard reportsSelection else { return nil }
        if let answered { return TextSpan(location: answered.caret, length: 0) }
        // As in a real text view, the composition is part of the text and the caret is at its end.
        let now = caret + composition.utf16.count
        guard selectionLag > 0 else { return TextSpan(location: now, length: selected) }
        let index = caretHistory.count - selectionLag
        return TextSpan(location: index >= 0 ? caretHistory[index] : 0, length: 0)
    }

    /// Called after each edit, so that a lagging client can answer with an older caret.
    private func remember() {
        caretHistory.append(caret + composition.utf16.count)
        past.append((units, caret))
    }

    func text(in range: TextSpan) -> String? {
        guard canReadText else { return nil }
        let units = answered?.units ?? unitsBeforeReplacement ?? self.units
        let end = min(units.count, range.location + range.length)
        guard range.location >= 0, range.location <= end else { return nil }
        return String(decoding: units[range.location..<end], as: UTF16.self)
    }

    func insert(_ text: String, replacing range: TextSpan?) {
        edits += 1
        composition = ""
        holding = false
        if isTerminal, range == nil, text.contains("\u{7F}") {
            // The program on the other side takes the characters one by one.
            for character in text {
                if character == "\u{7F}" {
                    if caret > 0 {
                        units.remove(at: caret - 1)
                        caret -= 1
                    }
                } else {
                    let added = Array(String(character == "\r" ? "\n" : character).utf16)
                    units.insert(contentsOf: added, at: caret)
                    caret += added.count
                }
            }
            remember()
            return
        }
        var target = TextSpan(location: caret, length: selected)
        if let range, !ignoresReplacementRange { target = range }
        unitsBeforeReplacement = showsReplacementsLate && range != nil ? unitsBeforeReplacement ?? units : nil
        let text = isTerminal ? text.replacingOccurrences(of: "\r", with: "\n") : text
        units.replaceSubrange(target.location..<target.location + target.length, with: Array(text.utf16))
        caret = target.location + text.utf16.count
        selected = 0
        if !text.isEmpty, caret == units.count,
           let whole = completions.first(where: { $0.utf16.count > caret && $0.utf16.starts(with: units) }) {
            units = Array(whole.utf16)
            selected = units.count - caret
        }
        remember()
    }

    func setComposition(_ text: String) {
        composition = text
        remember()
    }

    func holdComposition(_ open: Bool) {
        holding = open
        if open { holds += 1 }
    }

    func rewrite(last count: Int, with text: String, repeatsKey: Bool) {
        rewrites += 1
        backspacesSent += count
        for _ in 0..<count { typeNatively(.backspace, nil) }
        if !text.isEmpty {
            insert(text, replacing: nil)
            edits -= 1
        }
        self.repeatsKey = repeatsKey
    }

    /// The application's own handling of a key the composer did not use.
    func typeNatively(_ key: Key, _ character: Character?) {
        switch key {
        case .character(let character):
            insert(String(character), replacing: nil)
            edits -= 1
        case .backspace:
            if selected > 0 {
                insert("", replacing: nil)
                edits -= 1
            } else if caret > 0 {
                units.remove(at: caret - 1)
                caret -= 1
                past.append((units, caret))
            }
        case .control, .other:
            if let character {
                insert(String(character), replacing: nil)
                edits -= 1
            }
        }
    }
}

/// Sends `keys` through the composer the way an input method would. "\u{8}" is Backspace, "\n" Return
/// "\u{1B}" a key that only moves away, such as an arrow, and "\u{1}" the key that leaves the word plain.
func send(_ keys: String, to composer: inout Composer, _ client: FakeClient) {
    for character in keys {
        if character == "\u{1}" {
            composer.leaveWordPlain(client: client)
            continue
        }
        let key: Key = character == "\u{8}" ? .backspace : character == "\n" ? .control("\r") : character == "\u{1B}" ? .other : .character(character)
        let wasComposing = !client.composition.isEmpty || client.holding
        if composer.mode == .terminalInPlace, !wasComposing, character == "\u{8}" || character == "\n" || character == "\u{1B}" {
            // Outside a composition a terminal keeps these keys to itself.
            client.typeNatively(key, character == "\n" ? "\n" : nil)
            continue
        }
        var passes = !composer.handle(key, client: client)
        if !passes, client.repeatsKey {
            // The key was sent again behind a rewrite, and arrives like a key that was typed.
            client.repeatsKey = false
            passes = !composer.handle(key, client: client)
        }
        if passes {
            if client.isTerminal, wasComposing, character == "\n" || character == "\u{1B}" { continue }
            client.typeNatively(key, character == "\n" ? "\n" : nil)
        }
    }
}

/// Sends `keys` the way a fast typist does, `gap` seconds apart on `clock`.
func type(_ keys: String, to composer: inout Composer, _ client: FakeClient, clock: inout Double, gap: Double = 0.06) {
    for character in keys {
        clock += gap
        let key: Key = character == "\u{8}" ? .backspace : character == "\n" ? .control("\r") : .character(character)
        if !composer.handle(key, client: client, at: clock) { client.typeNatively(key, character == "\n" ? "\n" : nil) }
    }
}

@Suite struct ComposerTests {
    static let sentences: [(String, String)] = [
        ("tieengs vieetj ", "tiếng việt "),
        ("Xin chaof cacs banj!", "Xin chào các bạn!"),
        ("tooi ddang gox text trong window, user ok.", "tôi đang gõ text trong window, user ok."),
        ("saw two data\n", "saw two data\n"),
        ("nguwowif\u{8}\u{8}i ", "ngưi "),
        ("vieetj\u{8}\u{8}\u{8}\u{8}nam ", "nam "),
        ("ddc ko dc, hoir laij ", "đc ko dc, hỏi lại "),
        ("thuowr xuwa ", "thuở xưa "),
        ("a", "a"), ("as", "á"), ("", ""),
    ]

    @Test(arguments: OutputMode.allCases)
    func sentencesComeOutTheSameInEveryMode(mode: OutputMode) {
        for (keys, expected) in Self.sentences {
            let client = FakeClient()
            client.isTerminal = mode == .terminal || mode == .terminalInPlace
            var composer = Composer(mode: mode)
            send(keys, to: &composer, client)
            #expect(client.display == expected, "\(keys)")
        }
    }

    @Test func directModeTouchesOnlyWhatChanges() {
        let client = FakeClient()
        var composer = Composer(mode: .direct)
        send("tie", to: &composer, client)
        #expect(client.text == "tie" && client.composition.isEmpty)
        send("e", to: &composer, client)
        #expect(client.text == "tiê")
        send("ngs", to: &composer, client)
        #expect(client.text == "tiếng")
        #expect(client.edits == 7)
    }

    @Test func compositionModeHoldsTheWordUntilItEnds() {
        let client = FakeClient("xin ")
        var composer = Composer(mode: .composition)
        send("chaof", to: &composer, client)
        #expect(client.text == "xin " && client.composition == "chào")
        send(" ", to: &composer, client)
        #expect(client.text == "xin chào " && client.composition.isEmpty)
    }

    @Test func compositionModeLetsGoOfWordsThatAreNotVietnamese() {
        let client = FakeClient()
        var composer = Composer(mode: .composition)
        send("cl", to: &composer, client)
        #expect(client.text == "cl" && client.composition.isEmpty)
        send("ass tex", to: &composer, client)
        #expect(client.text == "class " && client.composition == "tẽ")
        send("t", to: &composer, client)
        #expect(client.text == "class text" && client.composition.isEmpty)
    }

    @Test func compositionCommitsWhenTheApplicationAsks() {
        let client = FakeClient()
        var composer = Composer(mode: .composition)
        send("vieetj", to: &composer, client)
        composer.commit(client: client)
        #expect(client.text == "việt" && client.composition.isEmpty)
    }

    @Test func aMovedCaretStartsANewWord() {
        let client = FakeClient("xyz ")
        var composer = Composer(mode: .direct)
        send("to", to: &composer, client)
        client.caret = 0  // the mouse
        send("as ", to: &composer, client)
        #expect(client.text == "á xyz to")
    }

    @Test func textChangedBehindTheComposerIsLeftAlone() {
        let client = FakeClient()
        var composer = Composer(mode: .direct)
        send("to", to: &composer, client)
        client.insert("ols", replacing: nil)  // an autocompletion
        send("f ", to: &composer, client)
        #expect(client.text == "toolsf ")
    }

    @Test func typingReplacesTheSelection() {
        let client = FakeClient("hello")
        client.caret = 0
        client.selected = 5
        var composer = Composer(mode: .direct)
        send("vieetj", to: &composer, client)
        #expect(client.text == "việt")
    }

    static let addresses = ["ddi.example", "vie.example", "chao.example", "ho.example", "tie.example", "wifi.example"]

    @Test(arguments: [true, false])
    func aCompletionAddedByTheApplicationDoesNotEndTheWord(trusted: Bool) {
        let cases = [
            ("dd", "đ"), ("ddi", "đi"), ("ddi ", "đi "), ("vieejt", "việt"), ("vieetj", "việt"), ("chaof", "chào"),
            ("hoaf", "hoà"), ("tieengs", "tiếng"), ("xin chaof", "xin chào"), ("wifi ", "wifi "), ("tie", "tie"),
        ]
        for (keys, expected) in cases {
            let client = FakeClient()
            client.completions = Self.addresses
            var composer = Composer(mode: .direct)
            composer.trustsSurroundingText = trusted
            send(keys, to: &composer, client)
            #expect(client.typed == expected, "\(keys)")
        }
        // The completion stays while the word is one it completes.
        let client = FakeClient()
        client.completions = Self.addresses
        var composer = Composer(mode: .direct)
        composer.trustsSurroundingText = trusted
        send("vi", to: &composer, client)
        #expect(client.text == "vie.example" && client.selected == 9)
        send("ee", to: &composer, client)
        #expect(client.text == "viê" && client.selected == 0)
    }

    @Test func backspaceTakesTheCompletionAndLeavesTheWord() {
        let client = FakeClient()
        client.completions = Self.addresses
        var composer = Composer(mode: .direct)
        send("vie\u{8}", to: &composer, client)
        #expect(client.text == "vie" && client.selected == 0)
        send("e", to: &composer, client)
        #expect(client.text == "viê")
        send("\u{8}\u{8}", to: &composer, client)
        #expect(client.text == "v")
    }

    @Test func aCompletionIsLeftForTheKeyThatTakesIt() {
        // Return opens the completed address, even when the word would be written differently.
        let client = FakeClient()
        client.completions = ["să.example"]
        var composer = Composer(mode: .direct)
        send("saw", to: &composer, client)
        let used = composer.handle(.control("\r"), client: client)
        #expect(!used)
        #expect(client.text == "să.example" && client.selected == 8)
        // A character replaces the completion, and the word is rewritten before it as anywhere else.
        let other = FakeClient()
        other.completions = ["să.example"]
        var second = Composer(mode: .direct)
        send("saw", to: &second, other)
        #expect(other.text == "să.example" && other.selected == 8)
        send(" ", to: &second, other)
        #expect(other.text == "saw ")
    }

    @Test func aSelectionMadeElsewhereStillStartsANewWord() {
        let client = FakeClient("xyz ")
        var composer = Composer(mode: .direct)
        send("to", to: &composer, client)
        client.caret = 0  // the mouse
        client.selected = 3
        send("as", to: &composer, client)
        #expect(client.text == "á to")
    }

    @Test func aWordAlreadyThereCanTakeATone() {
        let client = FakeClient("toi ban")
        var composer = Composer(mode: .direct)
        send("j ", to: &composer, client)
        #expect(client.text == "toi bạn ")

        let middle = FakeClient("toi ban")
        middle.caret = 2
        send("s", to: &composer, middle)
        #expect(middle.text == "tosi ban")

        let english = FakeClient("is")
        send("s", to: &composer, english)
        #expect(english.text == "iss")

        let off = FakeClient("ban")
        composer.editsExistingWords = false
        send("j", to: &composer, off)
        #expect(off.text == "banj")
    }

    @Test func aRestoredWordIsRewrittenBeforeTheSpace() {
        let client = FakeClient()
        var composer = Composer(mode: .direct)
        send("saw", to: &composer, client)
        #expect(client.text == "să")
        send(" ", to: &composer, client)
        #expect(client.text == "saw ")
    }

    @Test func aDictionaryCanBePluggedIn() {
        let client = FakeClient()
        var composer = Composer(mode: .direct)
        composer.isForeignWord = { ["issue"].contains($0) }
        send("issue ", to: &composer, client)
        #expect(client.text == "issue ")
    }

    @Test func anApplicationThatDoesNotReportItsSelectionGetsComposition() {
        let client = FakeClient()
        client.reportsSelection = false
        var composer = Composer(mode: .direct)
        send("vieetj ", to: &composer, client)
        #expect(composer.mode == .composition && composer.gaveUpDirectMode)
        #expect(client.display == "việt ")
    }

    /// A Windows program run by Wine, with the input method allowed to send keys.
    private static func keyed(_ text: String = "", mode: OutputMode = .direct) -> (FakeClient, Composer) {
        let client = FakeClient(text)
        client.reportsSelection = false
        client.canReadText = false
        var composer = Composer(mode: mode)
        composer.rewritesWithKeys = true
        return (client, composer)
    }

    @Test(arguments: [OutputMode.direct, .composition])
    func anApplicationThatReportsNoSelectionIsTypedInWithKeys(mode: OutputMode) {
        for (keys, expected) in Self.sentences {
            var (client, composer) = Self.keyed(mode: mode)
            send(keys, to: &composer, client)
            #expect(client.text == expected, "\(keys)")
            #expect(client.composition.isEmpty && client.edits == 0, "\(keys)")
        }
        var (client, composer) = Self.keyed(mode: mode)
        send("vieetj ", to: &composer, client)
        #expect(!composer.gaveUpDirectMode && composer.mode == mode)
    }

    @Test func typingWithKeysSendsOnlyWhatChanges() {
        var (client, composer) = Self.keyed("xin ")
        send("cha", to: &composer, client)
        // Letters that only add to the word are typed by their own keys.
        #expect(client.text == "xin cha" && client.rewrites == 0)
        send("o", to: &composer, client)
        send("f", to: &composer, client)
        #expect(client.text == "xin chào" && client.rewrites == 1 && client.backspacesSent == 2)
        send(" dd", to: &composer, client)
        #expect(client.text == "xin chào đ" && client.rewrites == 2 && client.backspacesSent == 3)
    }

    @Test func aWordTypedWithKeysIsPutRightWhenItEnds() {
        var (client, composer) = Self.keyed()
        composer.macros = MacroTable([Macro(shortcut: "vn", text: "Việt Nam")], matchesCase: false)
        // Not Vietnamese: back to the keys as typed, and the space comes after them.
        send("tex", to: &composer, client)
        #expect(client.text == "tẽ")
        send("t vn.", to: &composer, client)
        #expect(client.text == "text Việt Nam.")
        // A key that types nothing is not pressed again: the word stays as it is.
        send("tex\u{1B}", to: &composer, client)
        #expect(client.text == "text Việt Nam.tẽ")
    }

    @Test func aWordTypedWithKeysCanBeLeftPlain() {
        var (client, composer) = Self.keyed()
        send("as\u{1}k of\u{1} as ", to: &composer, client)
        #expect(client.text == "ask of á ")
    }

    @Test func aWordTypedWithKeysIsNotWrittenAgainWhenTheFieldIsLeft() {
        var (client, composer) = Self.keyed(mode: .composition)
        send("vieetj", to: &composer, client)
        composer.commit(client: client)
        #expect(client.text == "việt" && client.edits == 0)
        send("s", to: &composer, client)
        #expect(client.text == "việts")
    }

    @Test func aPressOfThePointerEndsAWordTypedWithKeys() {
        var (client, composer) = Self.keyed()
        send("to", to: &composer, client)
        composer.pointerPressed()
        send("as ", to: &composer, client)
        #expect(client.text == "toá ")
        // A word typed another way is the application's to end.
        let field = FakeClient()
        var other = Composer(mode: .composition)
        send("to", to: &other, field)
        other.pointerPressed()
        send("s ", to: &other, field)
        #expect(field.text == "tó ")
    }

    @Test func aTerminalIsNotTypedInWithKeys() {
        let client = FakeClient()
        client.isTerminal = true
        client.reportsSelection = false
        client.canReadText = false
        var composer = Composer(mode: .terminal)
        composer.rewritesWithKeys = true
        send("vieetj\n", to: &composer, client)
        #expect(client.text == "việt\n" && client.rewrites == 0)
    }

    @Test func anApplicationThatCannotBeReadBackGetsCompositionAfterAFewWords() {
        let client = FakeClient()
        client.canReadText = false
        var composer = Composer(mode: .direct)
        send("mot hai ba ", to: &composer, client)
        #expect(composer.mode == .composition)
        send("boons ", to: &composer, client)
        #expect(client.text.hasSuffix("bốn "))
    }

    @Test func switchingModeForgetsTheWord() {
        let client = FakeClient()
        var composer = Composer(mode: .direct)
        send("to", to: &composer, client)
        composer.setMode(.composition)
        send("s", to: &composer, client)
        #expect(client.display == "tos")
    }

    @Test func terminalModeNeverReadsTheScreenAndKeepsReturn() {
        let client = FakeClient()
        client.isTerminal = true
        client.reportsSelection = false
        client.canReadText = false
        var composer = Composer(mode: .terminal)
        send("git commit -m \"suwar looix gox tieengs Vieetj\"\nls\n\n", to: &composer, client)
        #expect(client.text == "git commit -m \"sửa lỗi gõ tiếng Việt\"\nls\n\n")
        #expect(client.composition.isEmpty)
        #expect(composer.mode == .terminal)
    }

    @Test func aTerminalDropsReturnAfterAWordInPlainCompositionMode() {
        // Why terminals have a mode of their own.
        let client = FakeClient()
        client.isTerminal = true
        var composer = Composer(mode: .composition)
        send("vieetj\n", to: &composer, client)
        #expect(client.text == "việt")
    }

    @Test func aWordAfterTheCaretMovedIsANewWordInCompositionMode() {
        let client = FakeClient("xin chao ")
        var composer = Composer(mode: .composition)
        send("windows", to: &composer, client)
        #expect(client.text == "xin chao windows")
        // The mouse puts the caret after "xin"; nothing tells the composer.
        client.caret = 3
        send("f", to: &composer, client)
        #expect(client.display == "xinf chao windows")
        let other = FakeClient("ab windows")
        var second = Composer(mode: .composition)
        send("server", to: &second, other)
        other.caret = 2
        send("vieetj ", to: &second, other)
        #expect(other.text == "abviệt  windowsserver")
    }

    @Test func aTerminalTypedInPlaceShowsNoComposition() {
        let client = FakeClient()
        client.isTerminal = true
        client.reportsSelection = false
        client.canReadText = false
        var composer = Composer(mode: .terminalInPlace)
        composer.rewritesWithKeys = true
        send("git commit -m \"suwar looix gox tieengs Vieetj\"\nls\n\n", to: &composer, client)
        #expect(client.text == "git commit -m \"sửa lỗi gõ tiếng Việt\"\nls\n\n")
        #expect(client.composition.isEmpty && !client.holding && client.rewrites == 0)
        // The word is in the terminal while it is typed, under a composition that shows nothing.
        send("vieej", to: &composer, client)
        #expect(client.text.hasSuffix("việ") && client.composition.isEmpty && client.holding && composer.holdsComposition)
        send("t ", to: &composer, client)
        #expect(client.text.hasSuffix("việt ") && !client.holding && !composer.holdsComposition)
    }

    @Test func aTerminalTypedInPlaceIsToldAboutBackspaceAndReturnWhileAWordLasts() {
        let client = FakeClient()
        client.isTerminal = true
        var composer = Composer(mode: .terminalInPlace)
        // Backspace inside the word, down to nothing and beyond: the last one is the terminal's own.
        send("ls vieejt\u{8}\u{8}t\n", to: &composer, client)
        #expect(client.text == "ls vit\n")
        send("ab vieejt\u{8}\u{8}\u{8}\u{8}\u{8}c\n", to: &composer, client)
        #expect(client.text == "ls vit\nabc\n" && !client.holding)
        // A word ended by Return is finished like any other: an English word gets its letters back.
        send("text\nass\n", to: &composer, client)
        #expect(client.text == "ls vit\nabc\ntext\nas\n")
    }

    @Test func aTerminalTypedInPlaceDropsAKeyThatOnlyMovesAwayAndFinishesTheWord() {
        let client = FakeClient()
        client.isTerminal = true
        var composer = Composer(mode: .terminalInPlace)
        send("vieejt\u{1B}", to: &composer, client)
        #expect(client.text == "việt" && !client.holding)
        // The next word is a word of its own.
        send("s \n", to: &composer, client)
        #expect(client.text == "việts \n")
    }

    @Test func aWordCutShortInATerminalTypedInPlaceLeavesNothingBehind() {
        // The window loses the keyboard in the middle of a word.
        let client = FakeClient()
        client.isTerminal = true
        var composer = Composer(mode: .terminalInPlace)
        send("vie", to: &composer, client)
        composer.commit(client: client)
        #expect(client.text == "vie" && !client.holding && !composer.holdsComposition)
        send("tj\n", to: &composer, client)
        #expect(client.text == "vietj\n")
        // A word forgotten without a word to the terminal: the composition is closed at the next key.
        send("vie", to: &composer, client)
        composer.reset()
        #expect(client.holding)
        send("s", to: &composer, client)
        #expect(client.text == "vietj\nvies" && client.holding)
        // In another mode it is closed too.
        composer.setMode(.terminal)
        send("a", to: &composer, client)
        #expect(!client.holding && client.composition == "a")
    }

    @Test func aTerminalHoldsEveryWordUntilItEnds() {
        // After Return, which a terminal handles without the input method, the next word must
        // still be Vietnamese.
        let client = FakeClient()
        client.isTerminal = true
        var composer = Composer(mode: .terminal)
        send("ls", to: &composer, client)
        #expect(client.text.isEmpty && client.composition == "ls")
        send("\n", to: &composer, client)
        #expect(client.text == "ls\n")
        send("vieetj\n", to: &composer, client)
        #expect(client.text == "ls\nviệt\n")
    }

    @Test(arguments: [1, 2])
    func aCaretReportedLateDoesNotBreakAPlainWord(lag: Int) {
        for (keys, expected) in [("class ", "class "), ("windows server ", "windows server "), ("const x = class ", "const x = class ")] {
            let client = FakeClient()
            client.selectionLag = lag
            var composer = Composer(mode: .composition)
            send(keys, to: &composer, client)
            #expect(client.display == expected, "\(keys) with a caret \(lag) behind")
        }
    }

    @Test(arguments: [1, 2, 3])
    func anApplicationThatAnswersLateIsStillTypedInPlace(behind: Int) {
        // Every answer is old, caret and text alike, at the speed of a fast typist.
        // A word is put right once an answer shows its beginning, so the words here are longer
        // than the application is behind.
        var sentences = [
            ("tieengs vieetj ", "tiếng việt "),
            ("nguwowif\u{8}\u{8}i ", "ngưi "),
            ("thuowr xuwa ", "thuở xưa "),
        ]
        if behind == 1 {
            sentences += [
                ("Xin chaof cacs banj!", "Xin chào các bạn!"),
                ("tooi ddang gox text trong window, user ok.", "tôi đang gõ text trong window, user ok."),
            ]
        }
        for (keys, expected) in sentences {
            let client = FakeClient()
            client.answersBehind = behind
            var composer = Composer(mode: .direct)
            // As in a browser, where a word never begins from what the application says is there.
            composer.trustsSurroundingText = false
            var clock = 0.0
            type(keys, to: &composer, client, clock: &clock)
            #expect(client.text == expected, "\(keys), \(behind) behind")
            #expect(client.composition.isEmpty && composer.mode == .direct && !composer.gaveUpDirectMode)
        }
    }

    @Test(arguments: [(0, 1), (0, 2), (1, 1), (1, 2)])
    func aCaretAndATextThatAreNotEquallyOldAreStillFollowed(caretBehind: Int, textFurtherBehind: Int) {
        // Measured in Microsoft Edge with a busy page: the caret is reported where it is, or one
        // key back, and the text as it was some changes before that.
        for (keys, expected) in [("tieengs vieetj ", "tiếng việt "), ("dduowcj nguwowif ", "được người "), ("thuowr xuwa ", "thuở xưa ")] {
            let client = FakeClient()
            client.answersBehind = caretBehind
            client.textFurtherBehind = textFurtherBehind
            var composer = Composer(mode: .direct)
            composer.trustsSurroundingText = false
            var clock = 0.0
            type(keys, to: &composer, client, clock: &clock)
            #expect(client.text == expected, "\(keys), caret \(caretBehind) and text \(textFurtherBehind) more behind")
            #expect(client.composition.isEmpty && composer.mode == .direct && !composer.gaveUpDirectMode)
        }
    }

    @Test func aShortWordIsPutRightOnceTheApplicationShowsIt() {
        // One answer behind, the second key of a word cannot be placed: the letter goes in as
        // typed, and the key that ends the word puts it right.
        let client = FakeClient()
        client.answersBehind = 1
        var composer = Composer(mode: .direct)
        composer.trustsSurroundingText = false
        var clock = 0.0
        type("dd", to: &composer, client, clock: &clock)
        #expect(client.text == "dd")
        type("i as ", to: &composer, client, clock: &clock)
        #expect(client.text == "đi á ")
    }

    @Test func aWordShorterThanTheApplicationIsBehindIsFollowedThroughTheWordBeforeIt() {
        // The answers at "gox" show the text as it was before the word began. The "g" that one of
        // them ends with is the end of "đang", and is not taken for the word.
        let client = FakeClient()
        client.answersBehind = 3
        var composer = Composer(mode: .direct)
        composer.trustsSurroundingText = false
        var clock = 0.0
        type("tooi ddang gox ta aa ", to: &composer, client, clock: &clock)
        #expect(client.text == "tôi đang gõ ta â ")
        #expect(composer.mode == .direct)
    }

    @Test(arguments: [4, 6, 9, 14, 20])
    func anApplicationThatIsWordsBehindIsStillTypedInPlace(behind: Int) {
        // A page that takes longer over a key than the keys are apart falls further behind with
        // every key, until the typing pauses. Here it is that far behind from the first key, so
        // nothing can be put right before as many keys have been typed: each sentence follows words
        // that take longer than that.
        let first = ("xin chaof cacs banj, minhf ", "xin chào các bạn, mình ")
        let sentences = Self.sentences.filter { $0.0.last?.isLetter == false }
            + [("Tooi ddang gox tieesng Vieejt, khoong cos looix. ", "Tôi đang gõ tiếng Việt, không có lỗi. ")]
        for (keys, expected) in sentences {
            let client = FakeClient()
            client.answersBehind = behind
            var composer = Composer(mode: .direct)
            composer.trustsSurroundingText = false
            var clock = 0.0
            type(first.0 + keys, to: &composer, client, clock: &clock)
            #expect(client.text == first.1 + expected, "\(keys), \(behind) behind")
            #expect(client.composition.isEmpty && composer.mode == .direct && !composer.gaveUpDirectMode)
        }
    }

    @Test func answersOfEveryAgeLeaveTheTextAsItWasTyped() {
        // The caret and the text are each as old as chance has it, key after key, the way a page
        // that is busy now and then answers. The last word is typed to a page that keeps up.
        let keys = "Tooi ddang gox tieesng Vieejt owr ddaay, khoong cos looix naof. Banj as, minhf ddi nhes! "
        let expected = "Tôi đang gõ tiếng Việt ở đây, không có lỗi nào. Bạn á, mình đi nhé! "
        for seed in 1...300 {
            var state = UInt64(seed) &* 0x9E37_79B9_7F4A_7C15
            func next(_ bound: Int) -> Int {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Int((state >> 33) % UInt64(bound))
            }
            let client = FakeClient()
            var composer = Composer(mode: .direct)
            composer.trustsSurroundingText = false
            var clock = 0.0
            let deepest = 1 + seed % 12
            for character in keys {
                client.answersBehind = next(deepest + 1)
                client.textFurtherBehind = next(3)
                type(String(character), to: &composer, client, clock: &clock)
            }
            client.answersBehind = 0
            client.textFurtherBehind = 0
            type("xong. ", to: &composer, client, clock: &clock)
            #expect(client.text == expected + "xong. ", "seed \(seed)")
            #expect(composer.mode == .direct && !composer.gaveUpDirectMode, "seed \(seed)")
        }
    }

    @Test func aFirstWordShorterThanTheApplicationIsBehindIsPutRightWithTheNextOne() {
        // Nothing shows where "as" stands before it ends: it stays as typed, and is put right
        // together with the first letter that can be placed.
        let client = FakeClient()
        client.answersBehind = 3
        var composer = Composer(mode: .direct)
        composer.trustsSurroundingText = false
        var clock = 0.0
        type("as ", to: &composer, client, clock: &clock)
        #expect(client.text == "as ")
        type("dduowcj ", to: &composer, client, clock: &clock)
        #expect(client.text == "á được ")
    }

    @Test func wordsLeftAsTypedArePutRightOnceTheApplicationHasCaughtUp() {
        // The typing stops before the application has shown any of it.
        let client = FakeClient("xin ")
        client.answersBehind = 12
        var composer = Composer(mode: .direct)
        composer.trustsSurroundingText = false
        var clock = 0.0
        type("banj as", to: &composer, client, clock: &clock)
        #expect(client.text == "xin banj as")
        #expect(composer.hasUnsettledWords)
        // Still behind: nothing is touched.
        let stillBehind = composer.settle(client: client)
        #expect(stillBehind && client.text == "xin banj as")
        client.answersBehind = 0
        let left = composer.settle(client: client)
        #expect(!left)
        #expect(client.text == "xin bạn á")
        #expect(!composer.hasUnsettledWords)
        // The word goes on from there.
        type("\u{8}aof ", to: &composer, client, clock: &clock)
        #expect(client.text == "xin bạn ào ")
    }

    @Test func wordsLeftAsTypedStayWhenTheCaretIsSomewhereElse() {
        let client = FakeClient()
        client.answersBehind = 5
        var composer = Composer(mode: .direct)
        composer.trustsSurroundingText = false
        var clock = 0.0
        type("as ", to: &composer, client, clock: &clock)
        client.answersBehind = 0
        client.caret = 1
        let left = composer.settle(client: client)
        #expect(left && client.text == "as ")
        // A page that keeps up leaves nothing to put right.
        let quick = FakeClient()
        var other = Composer(mode: .direct)
        type("tieengs vieetj", to: &other, quick, clock: &clock)
        let nothing = other.settle(client: quick)
        #expect(!other.hasUnsettledWords && !nothing)
    }

    @Test func aBackspaceThatATerminalKeepsToItselfIsNotTakenForALateAnswer() {
        // The answer after it shows the word one letter shorter, as a late answer would.
        let client = FakeClient()
        var composer = Composer(mode: .direct)
        composer.seesEveryKey = false
        var clock = 0.0
        type("vie", to: &composer, client, clock: &clock)
        client.typeNatively(.backspace, nil)
        type("tj ", to: &composer, client, clock: &clock)
        #expect(client.text == "vịt ")
        #expect(composer.mode == .direct)
    }

    @Test func textThatTheApplicationChangedBeforeTheWordIsLeftAlone() {
        // The application corrects the word before the caret as the space goes in. What was typed
        // before the next word is then not what stands there.
        let client = FakeClient()
        var composer = Composer(mode: .direct)
        composer.trustsSurroundingText = false
        var clock = 0.0
        type("xin teh ", to: &composer, client, clock: &clock)
        client.units = Array("xin the, ".utf16)
        client.caret = client.units.count
        type("dduowcj nguwowif ", to: &composer, client, clock: &clock)
        #expect(client.text == "xin the, được người ")
        #expect(composer.mode == .direct && !composer.gaveUpDirectMode)
    }

    @Test func aPauseBetweenTwoWordsForgetsWhatWasTypedBefore() {
        // After the pause the caret is put in another place, and the application answers late.
        let client = FakeClient("mot hai ")
        client.answersBehind = 1
        var composer = Composer(mode: .direct)
        composer.trustsSurroundingText = false
        var clock = 0.0
        type("ba ", to: &composer, client, clock: &clock)
        client.caret = 4
        clock += 1
        type("dduowcj ", to: &composer, client, clock: &clock)
        #expect(client.text == "mot được hai ba ")
    }

    @Test func answersThatAreLateNowAndThenAreNotHeldAgainstTheApplication() {
        // Late at the second letter of every twentieth word, and after a Backspace.
        let client = FakeClient()
        var composer = Composer(mode: .direct)
        composer.trustsSurroundingText = false
        var clock = 0.0
        var expected = ""
        for round in 0..<200 {
            let late = round % 20 == 0
            for (index, character) in "ddaay toois\u{8}i ".enumerated() {
                client.answersBehind = late && (index == 3 || index == 12) ? 1 : 0
                type(String(character), to: &composer, client, clock: &clock)
            }
            expected += "đây tối "
        }
        #expect(client.text == expected)
        #expect(composer.mode == .direct && !composer.gaveUpDirectMode)
    }

    @Test func aFieldEmptiedByThePageWhileItsAnswersAreLate() {
        // The box of a chat after Return: the page empties it, and the application still answers
        // with the message that was sent.
        let client = FakeClient()
        client.answersBehind = 1
        var composer = Composer(mode: .direct)
        composer.trustsSurroundingText = false
        var clock = 0.0
        type("xin chaof", to: &composer, client, clock: &clock)
        composer.reset()
        client.units = []
        client.caret = 0
        type("vieetj ddaay ", to: &composer, client, clock: &clock)
        #expect(client.text == "việt đây ")
        #expect(composer.mode == .direct)
    }

    @Test func aCaretPutBackIntoTheWordAfterAPauseEndsTheWord() {
        // The same answer as a late one, but there was time to click: the word is left alone.
        let client = FakeClient()
        var composer = Composer(mode: .direct)
        var clock = 0.0
        type("vie", to: &composer, client, clock: &clock)
        client.caret = 2
        clock += 1
        type("s", to: &composer, client, clock: &clock)
        #expect(client.text == "vise")
        #expect(composer.mode == .direct)
    }

    @Test func anApplicationThatDoesNotReplaceWhatItIsAskedToIsGivenUp() {
        let client = FakeClient()
        client.ignoresReplacementRange = true
        var composer = Composer(mode: .direct)
        var clock = 0.0
        type("tieengs vieetj ", to: &composer, client, clock: &clock)
        #expect(composer.gaveUpDirectMode && composer.mode == .composition)
        // Told to stay in place, it does.
        let fixed = FakeClient()
        fixed.ignoresReplacementRange = true
        var kept = Composer(mode: .direct)
        kept.allowsFallback = false
        type("tieengs vieetj tieengs ", to: &kept, fixed, clock: &clock)
        #expect(!kept.gaveUpDirectMode && kept.mode == .direct)
    }

    @Test func anApplicationWhoseTextCannotBeReadIsGivenUp() {
        let client = FakeClient()
        client.canReadText = false
        var composer = Composer(mode: .direct)
        var clock = 0.0
        // An application that answers late shows nothing of the first words either.
        type("tieengs vieetj tieengs ", to: &composer, client, clock: &clock)
        #expect(!composer.gaveUpDirectMode)
        type("vieetj tieengs vieetj ", to: &composer, client, clock: &clock)
        #expect(composer.gaveUpDirectMode && composer.mode == .composition)
    }

    @Test func anEditorThatShowsReplacementsLateIsStillTypedInPlace() {
        for (keys, expected) in Self.sentences {
            let client = FakeClient()
            client.showsReplacementsLate = true
            var composer = Composer(mode: .direct)
            composer.trustsSurroundingText = false
            send(keys, to: &composer, client)
            #expect(client.display == expected, "\(keys)")
            #expect(client.composition.isEmpty && composer.mode == .direct)
        }
    }

    @Test func aMovedCaretIsNotHeldAgainstTheApplication() {
        let client = FakeClient("mot hai ba ")
        var composer = Composer(mode: .direct)
        var time = 0.0
        for round in 0..<6 {
            // Type part of a word, click somewhere else after a pause, go on.
            for character in "vie" {
                time += 0.08
                _ = composer.handle(.character(character), client: client, at: time)
            }
            client.caret = round % 3
            time += 1.5
        }
        #expect(!composer.gaveUpDirectMode)
        #expect(composer.mode == .direct)
    }

    @Test func aTerminalFallsBackToItsOwnMode() {
        let client = FakeClient()
        client.reportsSelection = false
        client.isTerminal = true
        var composer = Composer(mode: .direct)
        composer.fallbackMode = .terminal
        send("vieetj\n", to: &composer, client)
        #expect(composer.mode == .terminal)
        #expect(client.text == "việt\n")
    }

    @Test(arguments: OutputMode.allCases)
    func aWordCanBeLeftAsItWasTyped(mode: OutputMode) {
        let cases: [(String, String)] = [
            // Spelled like Vietnamese words, meant as English ones.
            ("as\u{1} of\u{1} ", "as of "),
            // The rest of the word is left alone too, and the next word is Vietnamese again.
            ("mos\u{1}t vieetj ", "most việt "),
            ("vieetj\u{1}s as ", "vieetjs á "),
            // With no word being typed the key does nothing.
            ("\u{1}as \u{1}as ", "á á "),
            // Backspace stays inside the plain word.
            ("as\u{1}s\u{8}k ", "ask "),
            ("ddi\u{1}ff0 ", "ddiff0 "),
        ]
        for (keys, expected) in cases {
            let client = FakeClient()
            client.isTerminal = mode == .terminal || mode == .terminalInPlace
            var composer = Composer(mode: mode)
            send(keys, to: &composer, client)
            #expect(client.display == expected, "\(keys)")
        }
    }

    @Test func aPlainWordEndsWhereTheCaretLeavesIt() {
        for mode in [OutputMode.direct, .composition] {
            let client = FakeClient("xin chao ")
            var composer = Composer(mode: mode)
            send("as\u{1}", to: &composer, client)
            #expect(client.display == "xin chao as")
            // The mouse puts the caret at the start; the word typed there is a new one.
            client.caret = 0
            send("as ", to: &composer, client)
            #expect(client.text == "á xin chao as", "\(mode)")
        }
    }

    @Test func aWordPickedUpFromTheDocumentIsLeftAsItIs() {
        let client = FakeClient("toi")
        var composer = Composer(mode: .direct)
        send("s", to: &composer, client)
        #expect(client.text == "tói")
        // Its keys are not known, so there is nothing to turn it back into.
        send("\u{1}s ", to: &composer, client)
        #expect(client.text == "tóis ")
    }

    @Test func lettersTypedAfterAForeignWordStayPlain() {
        // The caret was put at the end of a word that is not Vietnamese; what is typed belongs to it.
        let client = FakeClient("window")
        var composer = Composer(mode: .direct)
        send("as ", to: &composer, client)
        #expect(client.text == "windowas ")
        // The next word is a new one.
        send("as ", to: &composer, client)
        #expect(client.text == "windowas á ")
    }

    @Test func aWordThatStopsBeingVietnameseIsNotRearranged() {
        // Return in a one-line field adds nothing, so the next word runs into the last one.
        let client = FakeClient("chào")
        var composer = Composer(mode: .direct)
        send("banj ", to: &composer, client)
        #expect(client.text == "chàobanj ")
    }

    @Test func lettersTypedInsideAWordStayPlain() {
        let client = FakeClient("hello")
        client.caret = 3
        var composer = Composer(mode: .direct)
        send("as", to: &composer, client)
        #expect(client.text == "helaslo")
    }

    @Test func aWordContinuedAfterComingBackToItKeepsItsTone() {
        let client = FakeClient("hoà")
        var composer = Composer(mode: .direct)
        send("n ", to: &composer, client)
        #expect(client.text == "hoàn ")
        let old = FakeClient("hòa")
        var oldStyle = Composer(mode: .direct)
        oldStyle.engine.config.modernTonePlacement = false
        send("n ", to: &oldStyle, old)
        #expect(old.text == "hoàn ")
    }

    @Test func aWordStartsFromNothingWhereTheSurroundingTextIsNotBelieved() {
        // A chat box that the page emptied still reports the message just sent.
        let client = FakeClient("xin chào")
        var composer = Composer(mode: .direct)
        composer.trustsSurroundingText = false
        send("tooi ", to: &composer, client)
        #expect(client.text == "xin chàotôi ")
        // What the composer wrote itself is still read back before it is changed.
        client.caret = 0
        send("s", to: &composer, client)
        #expect(client.text == "sxin chàotôi ")
    }
}
