import Testing
import VieTyperCore
@testable import VieTyper

struct MacroListTests {
    private let macros = [Macro(shortcut: "hn", text: "Hà Nội"), Macro(shortcut: "vn", text: "Việt Nam")]

    @Test func aShortcutIsOneWordOfLetters() {
        func problem(_ shortcut: String, _ text: String = "text") -> MacroProblem? {
            MacroList.problem(shortcut: shortcut, text: text, in: macros, matchesCase: false)
        }
        #expect(problem("") == .noShortcut)
        #expect(problem("two words") == .notOneWord)
        #expect(problem("a1") == .notOneWord)
        #expect(problem("e-mail") == .notOneWord)
        #expect(problem(String(repeating: "a", count: 33)) == .tooLong)
        #expect(problem(String(repeating: "a", count: 32)) == nil)
        #expect(problem("ok", "") == .noText)
        #expect(problem("đc") == nil)
        #expect(problem("ok") == nil)
    }

    @Test func duplicatesAreRefusedByTheWayTheyAreTyped() {
        #expect(MacroList.problem(shortcut: "vn", text: "x", in: macros, matchesCase: false) == .duplicate)
        #expect(MacroList.problem(shortcut: "VN", text: "x", in: macros, matchesCase: false) == .duplicate)
        #expect(MacroList.problem(shortcut: "VN", text: "x", in: macros, matchesCase: true) == nil)
        #expect(MacroList.problem(shortcut: "vn", text: "x", in: macros, matchesCase: true) == .duplicate)
    }

    @Test func aShortcutBeingEditedMayKeepItsLetters() {
        #expect(MacroList.problem(shortcut: "vn", text: "Viet Nam", in: macros, replacing: "vn", matchesCase: false) == nil)
        #expect(MacroList.problem(shortcut: "hn", text: "x", in: macros, replacing: "vn", matchesCase: false) == .duplicate)
    }

    @Test func savingKeepsTheListInOrderAndReplacesTheOriginal() {
        let added = MacroList.saving(Macro(shortcut: "kg", text: "Kính gửi"), in: macros)
        #expect(added.map(\.shortcut) == ["hn", "kg", "vn"])
        let renamed = MacroList.saving(Macro(shortcut: "vnam", text: "Việt Nam"), replacing: "vn", in: macros)
        #expect(renamed.map(\.shortcut) == ["hn", "vnam"])
        let changed = MacroList.saving(Macro(shortcut: "vn", text: "Viet Nam"), replacing: "vn", in: macros)
        #expect(changed == [macros[0], Macro(shortcut: "vn", text: "Viet Nam")])
    }

    @Test func searchingLooksInBothColumns() {
        #expect(MacroList.filter(macros, by: "").count == 2)
        #expect(MacroList.filter(macros, by: " H ").map(\.shortcut) == ["hn"])
        #expect(MacroList.filter(macros, by: "nam").map(\.shortcut) == ["vn"])
        #expect(MacroList.filter(macros, by: "zz").isEmpty)
    }

    @Test func aFileRoundTripKeepsLineBreaksTabsAndBackslashes() {
        let tricky = [
            Macro(shortcut: "sig", text: "Line one\nLine two"),
            Macro(shortcut: "tab", text: "a\tb"),
            Macro(shortcut: "path", text: #"C:\new\table"#),
        ]
        let written = MacroList.tabSeparated(tricky)
        #expect(written.split(separator: "\n").count == 3)
        let read = MacroList.parse(written)
        #expect(read.macros == tricky)
        #expect(read.skipped == 0)
    }

    @Test func parsingSkipsWhatIsNoShortcut() {
        let contents = "\u{FEFF}vn\tViệt Nam\r\n\r\nno separator here\ntwo words\ttext\nempty\t\nhn\tHà Nội\nvn\tViet Nam\n"
        let read = MacroList.parse(contents)
        #expect(read.macros == [Macro(shortcut: "vn", text: "Viet Nam"), Macro(shortcut: "hn", text: "Hà Nội")])
        #expect(read.skipped == 3)
    }

    @Test func parsingReadsTheColonFormatOfOtherInputMethods() {
        let contents = ";DO NOT DELETE THIS LINE*** version=1 ***\nvn:Việt Nam\nkg:Kính gửi: anh chị\n"
        let read = MacroList.parse(contents)
        #expect(read.macros == [Macro(shortcut: "vn", text: "Việt Nam"), Macro(shortcut: "kg", text: "Kính gửi: anh chị")])
        #expect(read.skipped == 0)
    }

    @Test func mergingCountsWhatIsNewAndWhatChanged() {
        let imported = [Macro(shortcut: "VN", text: "Viet Nam"), Macro(shortcut: "hn", text: "Hà Nội"), Macro(shortcut: "kg", text: "Kính gửi")]
        let folded = MacroList.merging(imported, into: macros, matchesCase: false)
        #expect(folded.added == 1)
        #expect(folded.updated == 1)
        #expect(folded.macros.map(\.shortcut) == ["hn", "kg", "VN"])
        let exact = MacroList.merging(imported, into: macros, matchesCase: true)
        #expect(exact.added == 2)
        #expect(exact.updated == 0)
        #expect(exact.macros.count == 4)
    }
}
