import Foundation
import Testing
@testable import VieTyperCore

@Suite struct ForeignWordTests {
    /// Words that pass through Telex untouched because they cannot be Vietnamese.
    @Test(arguments: [
        "text", "next", "user", "window", "class", "string", "with", "want", "work", "saw", "law", "two",
        "data", "food", "book", "good", "after", "left", "other", "express", "first", "from", "bird",
        "hard", "world", "download", "software", "week", "need", "keep", "boot", "cool", "school",
        "form", "for", "zoo", "view", "new", "show", "know", "we", "who", "when", "why", "way", "will",
        "certain", "circle", "export", "import", "result", "return", "server", "master", "sort", "port",
        "search", "browser", "wifi", "false", "true", "Engineer", "engineer", "haproxy", "release",
        "version", "Arizona", "marzipan", "Windows", "iPhone", "macOS", "GitHub", "OK",
    ])
    func stayAsTyped(word: String) {
        #expect(typed(word) == word)
    }

    @Test func wordsEndOnSpacesAndPunctuation() {
        #expect(typed("text file") == "text file")
        #expect(typed("tooi dungf text, user.") == "tôi dùng text, user.")
        #expect(typed("xin chaof!") == "xin chào!")
        #expect(typed("a1b") == "a1b")
    }

    @Test func restoringCanBeTurnedOff() {
        let config = EngineConfig(restoresNonVietnamese: false)
        #expect(typed("data", config) == "dât")
        #expect(typed("text", config) == "text")
    }

    /// A doubled key that took a mark back hides a letter of the word; a dictionary brings it back.
    @Test func aDictionarySettlesDoubledLetters() {
        let english: Set<String> = ["issue", "message", "pass", "different", "error", "sorry", "off", "of", "as", "ass", "test"]
        let isEnglish: (String) -> Bool = { english.contains($0.lowercased()) }
        #expect(typed("issue") == "isue")
        #expect(typed("issue", isForeignWord: isEnglish) == "issue")
        #expect(typed("message", isForeignWord: isEnglish) == "message")
        #expect(typed("pass", isForeignWord: isEnglish) == "pass")
        #expect(typed("different", isForeignWord: isEnglish) == "different")
        #expect(typed("error", isForeignWord: isEnglish) == "error")
        #expect(typed("Sorry", isForeignWord: isEnglish) == "Sorry")
        // Both readings are words: the doubled key keeps its usual meaning.
        #expect(typed("off", isForeignWord: isEnglish) == "of")
        #expect(typed("ass", isForeignWord: isEnglish) == "as")
        #expect(typed("tesst", isForeignWord: isEnglish) == "test")
    }

    /// Every word of the system dictionary, typed in Telex, comes out unchanged, or as a Vietnamese
    /// syllable (drawn out or not), or shortened by a doubled key. Nothing else may happen to it.
    /// With the dictionary itself as the judge of doubled keys, only words whose shortened form is a
    /// word too stay short.
    @Test func theSystemDictionaryIsNeverMangled() throws {
        guard let contents = try? String(contentsOfFile: "/usr/share/dict/words", encoding: .utf8) else { return }
        let words = contents.split(separator: "\n").map(String.init).filter { $0.allSatisfy { $0.isASCII && $0.isLetter } }
        let dictionary = Set(words.map { $0.lowercased() })
        let table = SyllableTable.standard
        var unchanged = 0, vietnamese = 0, shortened = 0, stillShortened = 0
        var broken: [String] = []
        for word in words {
            let output = typed(word)
            if output == word {
                unchanged += 1
            } else if isSyllable(output, in: table) {
                vietnamese += 1
            } else if output.count < word.count, output.allSatisfy({ $0.isASCII }) {
                shortened += 1
                let judged = typed(word, isForeignWord: { dictionary.contains($0.lowercased()) })
                if judged != word {
                    stillShortened += 1
                    if !dictionary.contains(judged.lowercased()) { broken.append("\(word) → \(judged)") }
                }
            } else {
                broken.append("\(word) → \(output)")
            }
        }
        print("system dictionary: \(words.count) words, \(unchanged) unchanged, \(vietnamese) Vietnamese syllables,",
              "\(shortened) shortened by a doubled key, \(stillShortened) of them still short with a dictionary")
        #expect(broken.isEmpty, "\(broken.prefix(40))")
        #expect(unchanged > words.count * 95 / 100)
    }

    private func isSyllable(_ text: String, in table: SyllableTable) -> Bool {
        var engine = Engine()
        return engine.load(text) && table.isSyllable(engine.lettersForTesting)
    }
}
