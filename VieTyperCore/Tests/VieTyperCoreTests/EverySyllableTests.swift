import Testing
@testable import VieTyperCore

/// Types every syllable of the table, with every tone it can take, in several key orders, and
/// checks that the engine produces exactly that syllable.
@Suite struct EverySyllableTests {
    static let syllables = SyllableTable.standard.syllables.sorted()

    /// The tones a syllable can take: all six, or only the two that fit a stop coda.
    static func tones(for syllable: String) -> [Tone] {
        let stop = ["p", "t", "c", "ch", "k"].contains { syllable.hasSuffix($0) }
        return stop ? [.acute, .dot] : Tone.allCases
    }

    /// What the engine should display: the syllable's letters, and its tone on exactly one vowel.
    static func check(_ output: String, is syllable: String, _ tone: Tone, keys: String) -> Bool {
        var letters = ""
        var tones: [Tone] = []
        for character in output {
            guard let parts = Letter.decomposed[character] else {
                letters.append(character)
                continue
            }
            letters.append(Letter(base: parts.base, upper: false, mark: parts.mark).marked)
            if parts.tone != .none { tones.append(parts.tone) }
        }
        return letters == syllable && tones == (tone == .none ? [] : [tone])
    }

    struct Keys {
        let marks: [Character: String]
        let tones: [Tone: String]
        let strokeAnywhere: Bool
        /// One key marks both vowels of "ươ".
        let pairKey: String

        static let telex = Keys(
            marks: ["â": "a", "ă": "w", "ê": "e", "ô": "o", "ơ": "w", "ư": "w", "đ": "d"],
            tones: [.none: "", .acute: "s", .grave: "f", .hook: "r", .tilde: "x", .dot: "j"],
            strokeAnywhere: false, pairKey: "w")
        static let vni = Keys(
            marks: ["â": "6", "ă": "8", "ê": "6", "ô": "6", "ơ": "7", "ư": "7", "đ": "9"],
            tones: [.none: "", .acute: "1", .grave: "2", .hook: "3", .tilde: "4", .dot: "5"],
            strokeAnywhere: true, pairKey: "7")

        func base(_ character: Character) -> Character {
            Letter.decomposed[character]?.base ?? character
        }

        /// Each mark right after its letter. `tonePosition` is how many letters come before the tone.
        func inline(_ syllable: String, _ tone: Tone, toneAfter tonePosition: Int? = nil) -> String {
            var keys = ""
            var plainOs = 0
            for (index, character) in syllable.enumerated() {
                keys.append(base(character))
                if let mark = marks[character] { keys += mark }
                // A plain "oo" needs a third o in Telex: the second one would make "ô".
                plainOs = character == "o" ? plainOs + 1 : 0
                if plainOs == 2, marks["ô"] == "o" { keys.append("o") }
                if index + 1 == tonePosition { keys += tones[tone]! }
            }
            return tonePosition == nil ? keys + tones[tone]! : keys
        }

        /// The letters first, then the marks, then the tone.
        func marksLast(_ syllable: String, _ tone: Tone) -> String {
            var keys = ""
            var later = ""
            let characters = Array(syllable)
            for (index, character) in characters.enumerated() {
                keys.append(base(character))
                if character == "o", index > 0, characters[index - 1] == "o", marks["ô"] == "o" { keys.append("o") }
                guard let mark = marks[character] else { continue }
                if character == "đ", !strokeAnywhere {
                    keys += mark
                } else if character == "ơ", index > 0, characters[index - 1] == "ư" {
                    continue  // the key typed for the ư marks both
                } else {
                    later += mark
                }
            }
            return keys + later + tones[tone]!
        }
    }

    static func nucleusEnd(_ syllable: String) -> Int {
        let characters = Array(syllable)
        let vowels = characters.indices.filter { Letter.decomposed[characters[$0]].map { "aeiouy".contains($0.base) } ?? false }
        return (vowels.last ?? characters.count - 1) + 1
    }

    @Test(arguments: [EngineConfig(), EngineConfig(modernTonePlacement: false), .simpleTelex])
    func telex(config: EngineConfig) {
        var failures: [String] = []
        var count = 0
        for syllable in Self.syllables {
            for tone in Self.tones(for: syllable) {
                let orders = [
                    Keys.telex.inline(syllable, tone),
                    Keys.telex.inline(syllable, tone, toneAfter: Self.nucleusEnd(syllable)),
                    Keys.telex.marksLast(syllable, tone),
                ]
                for keys in Set(orders) {
                    count += 1
                    let output = typed(keys, config)
                    if !Self.check(output, is: syllable, tone, keys: keys) { failures.append("\(keys) → \(output), not \(syllable)") }
                }
            }
        }
        print("telex: \(Self.syllables.count) syllables, \(count) key sequences, \(failures.count) failures")
        #expect(failures.isEmpty, "\(failures.prefix(60))")
    }

    @Test func vni() {
        var failures: [String] = []
        var count = 0
        for syllable in Self.syllables {
            for tone in Self.tones(for: syllable) {
                let orders = [
                    Keys.vni.inline(syllable, tone),
                    Keys.vni.inline(syllable, tone, toneAfter: Self.nucleusEnd(syllable)),
                    Keys.vni.marksLast(syllable, tone),
                ]
                for keys in Set(orders) {
                    count += 1
                    let output = typed(keys, .vni)
                    if !Self.check(output, is: syllable, tone, keys: keys) { failures.append("\(keys) → \(output), not \(syllable)") }
                }
            }
        }
        print("vni: \(Self.syllables.count) syllables, \(count) key sequences, \(failures.count) failures")
        #expect(failures.isEmpty, "\(failures.prefix(60))")
    }

    /// Typing a syllable and deleting it letter by letter passes through each of its prefixes.
    @Test func backspaceWalksBackThroughTheWord() {
        var failures: [String] = []
        // An open "uơ" shows as "ươ" until the word ends, so it is left out here.
        for syllable in Self.syllables where !syllable.hasSuffix("uơ") || syllable.hasSuffix("quơ") {
            var engine = Engine()
            for key in Keys.telex.inline(syllable, .none) { engine.type(key) }
            var expected = Array(syllable)
            while !expected.isEmpty {
                if engine.text != String(expected) { failures.append("\(syllable): \(engine.text), not \(String(expected))"); break }
                engine.deleteBackward()
                expected.removeLast()
            }
            if !engine.isEmpty { failures.append("\(syllable): not empty") }
        }
        #expect(failures.isEmpty, "\(failures.prefix(40))")
    }

    /// A word read back from a document shows the same text it was loaded from.
    @Test func loadingKeepsTheText() {
        for syllable in Self.syllables {
            for tone in Self.tones(for: syllable) {
                let text = typed(Keys.telex.inline(syllable, tone))
                var engine = Engine()
                let loaded = engine.load(text)
                #expect(loaded && engine.text == text, "\(text)")
            }
        }
    }
}
