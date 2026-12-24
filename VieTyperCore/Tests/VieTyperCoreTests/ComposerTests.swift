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
    /// A terminal: a key that is not a character is dropped when it is pressed while a composition
    /// is open, and a carriage return typed by the input method starts a new line.
    var isTerminal = false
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
        // As in a real text view, the composition is part of the text and the caret is at its end.
        let now = caret + composition.utf16.count
        guard selectionLag > 0 else { return TextSpan(location: now, length: selected) }
        let index = caretHistory.count - selectionLag
        return TextSpan(location: index >= 0 ? caretHistory[index] : 0, length: 0)
    }

    /// Called after each edit, so that a lagging client can answer with an older caret.
    private func remember() {
        caretHistory.append(caret + composition.utf16.count)
    }

    func text(in range: TextSpan) -> String? {
        guard canReadText else { return nil }
        let units = unitsBeforeReplacement ?? self.units
        let end = min(units.count, range.location + range.length)
        guard range.location >= 0, range.location <= end else { return nil }
        return String(decoding: units[range.location..<end], as: UTF16.self)
    }

    func insert(_ text: String, replacing range: TextSpan?) {
        edits += 1
        composition = ""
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
        let wasComposing = !client.composition.isEmpty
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
            client.isTerminal = mode == .terminal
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

    @Test func anApplicationThatAnswersWronglyAtTypingSpeedIsGivenUp() {
        // The caret answers lag, so the word read back is not the word written, with no time for
        // a hand to have moved the caret.
        let client = FakeClient()
        client.selectionLag = 3
        var composer = Composer(mode: .direct)
        var time = 0.0
        for character in "tieengs vieetj tieengs vieetj " {
            time += 0.05
            if !composer.handle(.character(character), client: client, at: time) {
                client.typeNatively(.character(character), nil)
            }
        }
        #expect(composer.gaveUpDirectMode)
        #expect(composer.mode == .composition)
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
            client.isTerminal = mode == .terminal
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
