import Testing
@testable import VieTyperCore

@Suite struct MacroTests {
    static let table = MacroTable([
        Macro(shortcut: "vn", text: "Việt Nam"),
        Macro(shortcut: "ko", text: "không"),
        Macro(shortcut: "dc", text: "địa chỉ: 12 Lê Lợi"),
        Macro(shortcut: "btw", text: "by the way"),
    ])

    @Test(arguments: OutputMode.allCases)
    func aShortcutIsReplacedWhenItsWordEnds(mode: OutputMode) {
        for (keys, expected) in [
            ("toi o vn ", "toi o Việt Nam "),
            ("ko, ko!", "không, không!"),
            ("dc\n", "địa chỉ: 12 Lê Lợi\n"),
            ("btw ok", "by the way ok"),
            ("vnn ", "vnn "),
            ("v ", "v "),
        ] {
            let client = FakeClient()
            client.isTerminal = mode == .terminal || mode == .terminalInPlace
            var composer = Composer(mode: mode)
            composer.macros = Self.table
            send(keys, to: &composer, client)
            #expect(client.display == expected, "\(keys) in \(mode)")
        }
    }

    @Test(arguments: OutputMode.allCases)
    func movingAwayDoesNotExpand(mode: OutputMode) {
        let client = FakeClient()
        client.isTerminal = mode == .terminal || mode == .terminalInPlace
        var composer = Composer(mode: mode)
        composer.macros = Self.table
        send("vn\u{1B}", to: &composer, client)
        #expect(client.display == "vn")
    }

    @Test func capitalsOfTheShortcutCarryOver() {
        #expect(Self.table.text(for: "ko") == "không")
        #expect(Self.table.text(for: "Ko") == "Không")
        #expect(Self.table.text(for: "KO") == "KHÔNG")
        #expect(Self.table.text(for: "kox") == nil)
        let strict = MacroTable([Macro(shortcut: "ko", text: "không")], matchesCase: true)
        #expect(strict.text(for: "Ko") == nil)
        #expect(strict.text(for: "ko") == "không")
    }

    @Test func aVietnameseWordCanBeAShortcut() {
        let client = FakeClient()
        var composer = Composer(mode: .direct)
        composer.macros = MacroTable([Macro(shortcut: "đc", text: "được")])
        send("ddc ", to: &composer, client)
        #expect(client.text == "được ")
    }

    @Test func onlyWordsOfLettersAreShortcuts() {
        #expect(MacroTable.isUsable("vn"))
        #expect(MacroTable.isUsable("đc"))
        #expect(!MacroTable.isUsable(""))
        #expect(!MacroTable.isUsable("a b"))
        #expect(!MacroTable.isUsable("k0"))
        #expect(MacroTable([Macro(shortcut: "a b", text: "x")]).isEmpty)
    }
}
