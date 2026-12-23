import Testing
@testable import VieTyperCore

/// Faults found by the random tests, each kept as the shortest keys that showed it.
@Suite struct RegressionTests {
    static let backspace = "\u{8}"

    /// "ươ" followed by o becomes "uô", but the u of a lone w is not a u the user typed.
    @Test(arguments: ["wono", "wonoo", "wonoocp", "Wonoo", "ewodongbo"])
    func aLoneWNeverTurnsIntoAPlainU(keys: String) {
        #expect(typed(keys) == keys)
    }

    @Test func aLoneWNeverTurnsIntoAPlainUWithoutSpellingChecks() {
        #expect(typed("wowwoho", EngineConfig(checksSpelling: false)) == "wowwoho")
        #expect(typed("woinomqho", EngineConfig(checksSpelling: false)) == "woinomqho")
    }

    /// The tone keys of a deleted vowel used to come back when the word turned out not to be Vietnamese.
    @Test(arguments: [
        ("ejz\u{8}t", "t"),
        ("basz\u{8}aq", "baq"),
        ("ddasz\u{8}aq", "ddaq"),
        ("usrn\u{8}ad", "urad"),
    ])
    func keysOfDeletedLettersDoNotComeBack(keys: String, expected: String) {
        #expect(typed(keys) == expected)
    }

    @Test func keysOfDeletedLettersDoNotComeBackInVNI() {
        #expect(typed("muu10\u{8}g", .vni) == "mug")
        #expect(typed("nhum23\u{8}d", .vni) == "nhu3d")
    }

    /// A mark that was taken back and then deleted left its key behind.
    @Test func aTakenBackMarkIsForgottenWithItsLetter() {
        #expect(composing("aaa\u{8}") == "a")
        #expect(composing("aaa\u{8}a") == "â")
        #expect(typed("aaa\u{8}ab") == "aab")
    }

    /// A doubled key is still known after a backspace elsewhere in the word, so that a dictionary
    /// can give the word back as it was typed.
    @Test func aDoubledKeySurvivesABackspace() {
        let english: (String) -> Bool = { $0 == "issue" }
        #expect(typed("issue", isForeignWord: english) == "issue")
        #expect(typed("issuw\u{8}e", isForeignWord: english) == "issue")
        #expect(composing("iss\u{8}s") == "í")
    }

    /// After a backspace the word goes on as if what is shown had just been typed.
    @Test(arguments: [
        ("tieengs\u{8}", "tiến"),
        ("tieengs\u{8}\u{8}n", "tiến"),
        ("thuongw\u{8}\u{8}", "thươ"),
        ("hoanf\u{8}", "hoà"),
        ("toans\u{8}\u{8}\u{8}", "t"),
    ])
    func backspaceKeepsMarksAndTones(keys: String, expected: String) {
        #expect(composing(keys) == expected)
    }
}
