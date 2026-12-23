import Testing
import VieTyperCore
@testable import VieTyper

@MainActor
struct BenchSessionTests {
    private func session(_ change: (inout Settings) -> Void = { _ in }) -> BenchSession {
        var settings = Settings()
        // The dictionary is the system's spelling checker, which a test has no business asking.
        settings.consultsDictionary = false
        change(&settings)
        let session = BenchSession()
        session.apply(settings)
        return session
    }

    @Test func itShowsTheWordAndTheKeysThatMadeIt() {
        let session = session()
        session.type("vieejt")
        #expect(session.word == "việt")
        #expect(session.keys == ["v", "i", "e", "e", "j", "t"])
        #expect(session.sentence == "")
    }

    @Test func aSpaceEndsTheWordAndStartsTheNext() {
        let session = session()
        session.type("xin chaof")
        #expect(session.sentence == "xin ")
        #expect(session.word == "chào")
        #expect(session.keys == ["c", "h", "a", "o", "f"])
        session.type(" ")
        #expect(session.sentence == "xin chào ")
        #expect(session.word == "")
        #expect(session.keys.isEmpty)
    }

    @Test func backspaceIsShownAsAKeyOfTheWord() {
        let session = session()
        session.type("vieejt")
        session.press(.backspace)
        #expect(session.word == "việ")
        #expect(session.keys.last == BenchSession.backspaceCap)
        for _ in 0..<3 { session.press(.backspace) }
        #expect(session.word == "")
        #expect(session.keys.isEmpty)
        #expect(session.isEmpty)
    }

    @Test func itTypesByTheMethodInTheSettings() {
        let session = session { $0.method = .vni }
        session.type("vie65t")
        #expect(session.word == "việt")
    }

    @Test func changingTheMethodStartsANewWord() {
        var settings = Settings()
        settings.consultsDictionary = false
        let session = BenchSession()
        session.apply(settings)
        session.type("vie")
        settings.method = .vni
        session.apply(settings)
        #expect(session.keys.isEmpty)
        session.type("e")
        #expect(session.sentence + session.word == "viee")
    }

    @Test func textShortcutsExpandHereToo() {
        let session = session { $0.macros = [Macro(shortcut: "vn", text: "Việt Nam")] }
        session.type("vn ")
        #expect(session.sentence == "Việt Nam ")
        let off = self.session {
            $0.macros = [Macro(shortcut: "vn", text: "Việt Nam")]
            $0.macrosEnabled = false
        }
        off.type("vn ")
        #expect(off.sentence == "vn ")
    }

    @Test func returnAndEscapeStartOver() {
        let session = session()
        session.type("xin chaof")
        session.press(.control("\r"))
        #expect(session.isEmpty)
        #expect(session.word == "")
        session.type("a")
        session.press(.control("\u{1B}"))
        #expect(session.isEmpty)
    }

    @Test func keysThatBelongToTheApplicationChangeNothing() {
        let session = session()
        session.type("vieejt")
        session.press(.other)
        #expect(session.sentence + session.word == "việt")
    }

    @Test func theClientReplacesByUTF16Range() {
        let client = BenchClient()
        client.insert("xin chào", replacing: nil)
        #expect(client.selection() == TextSpan(location: 8, length: 0))
        #expect(client.text(in: TextSpan(location: 4, length: 4)) == "chào")
        #expect(client.text(in: TextSpan(location: 6, length: 4)) == nil)
        client.insert("việt", replacing: TextSpan(location: 4, length: 4))
        #expect(client.text == "xin việt")
        client.deleteBackward()
        #expect(client.text == "xin việ")
        client.trim(to: 3)
        #expect(client.text == "việ")
    }
}
