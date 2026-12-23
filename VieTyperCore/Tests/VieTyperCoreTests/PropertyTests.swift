import Foundation
import Testing
@testable import VieTyperCore

/// SplitMix64: small, fast, and the same numbers on every machine for the same seed.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Random key sequences against rules that must hold for any input.
///
/// A failure prints the seed and the keys. Set `VIETYPER_TEST_SEED` to run another seed, and
/// `VIETYPER_TEST_WORDS` to change how many words each configuration gets.
@Suite struct PropertyTests {
    static let seed = ProcessInfo.processInfo.environment["VIETYPER_TEST_SEED"].flatMap { UInt64($0) } ?? 20_261_223
    static let wordCount = ProcessInfo.processInfo.environment["VIETYPER_TEST_WORDS"].flatMap { Int($0) } ?? 15_000

    static let backspace: Character = "\u{8}"
    static let syllables = SyllableTable.standard.syllables.sorted()

    static let configs: [EngineConfig] = [
        EngineConfig(),
        .simpleTelex,
        .vni,
        .classicTones,
        EngineConfig(allowsExtraOnsets: true),
        EngineConfig(method: .vni, modernTonePlacement: false, allowsExtraOnsets: true),
        .noSpelling,
        EngineConfig(checksSpelling: false),
        EngineConfig(restoresNonVietnamese: false),
    ]

    // MARK: Making keys

    static func alphabet(_ method: TypingMethod) -> [Character] {
        let letters = "aaaaeeeeiiioooouuuyy" + "bcdghklmnpqtvngh" + (method == .vni ? "dw" : "ssffrrxxjjzzwwwddd")
        return Array(letters + (method == .vni ? "001122334455666777888999" : ""))
    }

    /// One word's keys: either random keys, or the keys of a real syllable with a few slips in them.
    static func word(_ method: TypingMethod, using generator: inout SeededGenerator) -> [Character] {
        let alphabet = alphabet(method)
        var keys: [Character]
        if Int.random(in: 0..<10, using: &generator) < 4 {
            keys = (0..<Int.random(in: 1...9, using: &generator)).map { _ in alphabet.randomElement(using: &generator)! }
        } else {
            let syllable = syllables.randomElement(using: &generator)!
            let tone = EverySyllableTests.tones(for: syllable).randomElement(using: &generator)!
            let layout = method == .vni ? EverySyllableTests.Keys.vni : EverySyllableTests.Keys.telex
            let position = Bool.random(using: &generator) ? nil : Int.random(in: 1...syllable.count, using: &generator)
            keys = Array(
                Bool.random(using: &generator)
                    ? layout.inline(syllable, tone, toneAfter: position) : layout.marksLast(syllable, tone))
            for _ in 0..<Int.random(in: 0...3, using: &generator) {
                let index = Int.random(in: 0..<max(keys.count, 1), using: &generator)
                switch Int.random(in: 0..<5, using: &generator) {
                case 0: keys.insert(alphabet.randomElement(using: &generator)!, at: min(index, keys.count))
                case 1 where !keys.isEmpty: keys.insert(keys[index], at: index)
                case 2 where keys.count > 1: keys.remove(at: index)
                case 3 where index + 1 < keys.count: keys.swapAt(index, index + 1)
                default: keys.append(alphabet.randomElement(using: &generator)!)
                }
            }
        }
        switch Int.random(in: 0..<10, using: &generator) {
        case 0: return keys.map { Character($0.uppercased()) }
        case 1: return keys.enumerated().map { $0 == 0 ? Character($1.uppercased()) : $1 }
        case 2: return keys.map { Bool.random(using: &generator) ? Character($0.uppercased()) : $0 }
        default: return keys
        }
    }

    static func withBackspaces(_ keys: [Character], using generator: inout SeededGenerator) -> [Character] {
        var result: [Character] = []
        for key in keys {
            result.append(key)
            while Int.random(in: 0..<100, using: &generator) < 18 { result.append(backspace) }
        }
        return result
    }

    // MARK: Reading text

    struct Reading {
        /// Lowercase letters with their marks and without tones.
        var letters = ""
        var tones: [Tone] = []
        var isASCII = true
    }

    static func read(_ text: String) -> Reading {
        var reading = Reading()
        for character in text {
            let lower = Character(character.lowercased())
            if let parts = Letter.decomposed[lower] {
                reading.letters.append(Letter(base: parts.base, upper: false, mark: parts.mark).marked)
                if parts.tone != .none { reading.tones.append(parts.tone) }
                if !character.isASCII { reading.isASCII = false }
            } else {
                reading.letters.append(lower)
            }
        }
        return reading
    }

    /// A syllable of the table whose tone, if any, is one its final consonant allows.
    static func isVietnameseWord(_ text: String, _ config: EngineConfig) -> Bool {
        let reading = read(text)
        let table = config.allowsExtraOnsets ? SyllableTable.relaxed : SyllableTable.standard
        guard table.syllables.contains(reading.letters), reading.tones.count <= 1 else { return false }
        let stop = ["p", "t", "c", "ch", "k"].contains { reading.letters.hasSuffix($0) }
        return !stop || reading.tones.first == .acute || reading.tones.first == .dot
    }

    /// A Vietnamese word, or one with its last letter typed again to draw it out: chàooo, đẹppp.
    static func isVietnameseWordOrDrawnOut(_ text: String, _ config: EngineConfig) -> Bool {
        var rest = Substring(text)
        while true {
            if isVietnameseWord(String(rest), config) { return true }
            guard let last = rest.last, last.isASCII, rest.count > 1 else { return false }
            let before = Character(rest[rest.index(rest.endIndex, offsetBy: -2)].lowercased())
            guard (Letter.decomposed[before]?.base ?? before) == Character(last.lowercased()) else { return false }
            rest = rest.dropLast()
        }
    }

    static func hasVowel(_ text: String) -> Bool {
        read(text).letters.contains { Letter.decomposed[$0].map { Letter.vowels.contains($0.base) } ?? false }
    }

    /// Every displayed character is a key that was typed, or a Vietnamese letter built on one.
    /// A lone `w` stands for the `u` it typed. After a backspace the engine no longer knows which
    /// case a mark key had, so `anyCase` compares without it.
    static func comesFromKeys(_ text: String, _ keys: String, anyCase: Bool = false) -> Bool {
        let keys = anyCase ? keys.lowercased() : keys
        return text.allSatisfy { character in
            let lower = Character(character.lowercased())
            if character.isASCII, keys.contains(anyCase ? lower : character) { return true }
            guard let parts = Letter.decomposed[lower] else { return false }
            let upper = character != lower && !anyCase
            func typedInThatCase(_ base: Character) -> Bool {
                keys.contains(upper ? Character(base.uppercased()) : base)
            }
            return typedInThatCase(parts.base) || (parts.base == "u" && typedInThatCase("w"))
        }
    }

    static func isSubsequence(_ short: String, of long: String) -> Bool {
        var rest = Substring(long)
        for character in short {
            guard let index = rest.firstIndex(of: character) else { return false }
            rest = rest[rest.index(after: index)...]
        }
        return true
    }

    /// True when no key of the word could mark a letter or set a tone.
    static func hasNoTriggers(_ keys: String, _ method: TypingMethod) -> Bool {
        let lower = keys.lowercased()
        if method == .vni { return !lower.contains(where: \.isNumber) }
        guard !lower.contains(where: { "sfrxjzw".contains($0) }) else { return false }
        return "aeod".allSatisfy { key in lower.filter { $0 == key }.count <= 1 }
    }

    /// The shortest keys that type what the engine shows: each mark right after its letter, the tone last.
    static func canonicalKeys(for engine: Engine) -> String {
        let telex = engine.config.method != .vni
        var keys = ""
        for letter in engine.lettersForTesting {
            var part = ""
            if letter.fromLoneW {
                part = "w"
            } else {
                part = String(letter.base)
                switch letter.mark {
                case .none: break
                case .circumflex: part += telex ? String(letter.base) : "6"
                case .breve: part += telex ? "w" : "8"
                case .horn: part += telex ? "w" : "7"
                case .stroke: part += telex ? "d" : "9"
                }
            }
            // A key pressed twice to take its mark back is two keys for one letter.
            if letter.doubled { part += String(letter.base) }
            keys += letter.upper ? part.uppercased() : part
        }
        if let tone = read(engine.text).tones.first {
            let key = telex ? ["", "s", "f", "r", "x", "j"][Int(tone.rawValue)] : String(tone.rawValue)
            keys += engine.lettersForTesting.last?.upper == true ? key.uppercased() : key
        }
        return keys
    }

    // MARK: Rules

    @Test(arguments: configs.indices)
    func wordsWithoutBackspace(configIndex: Int) {
        let config = Self.configs[configIndex]
        var generator = SeededGenerator(state: Self.seed &+ UInt64(configIndex))
        var failures: [String] = []
        func fail(_ rule: String, _ keys: [Character], _ detail: String) {
            failures.append("seed \(Self.seed), config \(configIndex), keys \"\(String(keys))\": \(rule) (\(detail))")
        }

        for _ in 0..<Self.wordCount where failures.count < 40 {
            let keys = Self.word(config.method, using: &generator)
            var engine = Engine(config: config)
            var accepted = ""
            for key in keys {
                let before = engine.text
                guard engine.type(key) else {
                    if engine.text != before { fail("a refused key changed the word", keys, engine.text) }
                    break
                }
                accepted.append(key)
                let text = engine.text
                if !Self.comesFromKeys(text, accepted) { fail("a character nobody typed", keys, text) }
                if text.count > accepted.count { fail("more characters than keys", keys, text) }
                if Self.read(text).tones.count > 1 { fail("two tones", keys, text) }
                if engine.isPlainText, text != accepted { fail("plain text differs from the keys", keys, text) }
                if text.allSatisfy(\.isLetter) {
                    var other = Engine(config: config)
                    if !other.load(text) || other.text != text { fail("load does not give the text back", keys, "\(text) → \(other.text)") }
                }
            }
            let shown = engine.text
            let final = engine.finish()
            if !engine.isEmpty { fail("not empty after finish", keys, final) }

            var again = Engine(config: config)
            for key in accepted { again.type(key) }
            if again.text != shown || again.finish() != final { fail("same keys, another result", keys, final) }

            if !Self.comesFromKeys(final, accepted) { fail("finish: a character nobody typed", keys, final) }
            if Self.hasNoTriggers(accepted, config.method), final != accepted { fail("no trigger keys, yet changed", keys, final) }
            guard config.restoresNonVietnamese, final != accepted else { continue }
            let reading = Self.read(final)
            if reading.isASCII {
                // Only a doubled key that took a mark back, or a key that removed the tone, shortens a word.
                if !Self.isSubsequence(final, of: accepted) { fail("plain result is not made of the keys in order", keys, final) }
            } else if Self.hasVowel(final), !Self.isVietnameseWordOrDrawnOut(final, config) {
                fail("marked result is not a syllable", keys, final)
            }
        }
        #expect(failures.isEmpty, "\(failures.joined(separator: "\n"))")
    }

    /// After a backspace the engine goes on exactly as if the user had typed what is shown.
    @Test(arguments: configs.indices)
    func wordsWithBackspace(configIndex: Int) {
        let config = Self.configs[configIndex]
        var generator = SeededGenerator(state: Self.seed &+ 1_000 &+ UInt64(configIndex))
        var failures: [String] = []
        var compared = 0
        var skipped = 0
        func fail(_ rule: String, _ keys: [Character], _ detail: String) {
            let shown = String(keys.map { $0 == Self.backspace ? "⌫" : $0 })
            failures.append("seed \(Self.seed), config \(configIndex), keys \"\(shown)\": \(rule) (\(detail))")
        }

        for _ in 0..<Self.wordCount where failures.count < 40 {
            let keys = Self.withBackspaces(Self.word(config.method, using: &generator), using: &generator)
            var engine = Engine(config: config)
            var reference: Engine?
            var typedKeys = ""
            for key in keys {
                if key == Self.backspace {
                    let before = engine.text
                    let removed = engine.deleteBackward()
                    let after = engine.text
                    if removed == before.isEmpty { fail("backspace reports the wrong thing", keys, before) }
                    if after.count != max(before.count - 1, 0) { fail("backspace did not remove one character", keys, "\(before) → \(after)") }
                    if Self.read(after).letters != String(Self.read(before).letters.dropLast()) {
                        fail("backspace changed other letters", keys, "\(before) → \(after)")
                    }
                    var fresh = Engine(config: config)
                    for canonical in Self.canonicalKeys(for: engine) { fresh.type(canonical) }
                    if fresh.text == after, fresh.canStillChange == engine.canStillChange {
                        reference = fresh
                        compared += 1
                    } else {
                        reference = nil
                        skipped += 1
                    }
                    continue
                }
                let accepted = engine.type(key)
                if accepted { typedKeys.append(key) }
                if !Self.comesFromKeys(engine.text, typedKeys, anyCase: true) { fail("a character nobody typed", keys, engine.text) }
                if Self.read(engine.text).tones.count > 1 { fail("two tones", keys, engine.text) }
                if var other = reference {
                    let otherAccepted = other.type(key)
                    if otherAccepted != accepted || other.text != engine.text {
                        fail("differs from typing what was shown", keys, "\(engine.text), not \(other.text)")
                    }
                    reference = other
                }
                if !accepted { break }
            }
            if var other = reference {
                var copy = engine
                let final = copy.finish()
                let expected = other.finish()
                if final != expected { fail("finish differs from typing what was shown", keys, "\(final), not \(expected)") }
            }
            var steps = 0
            while !engine.isEmpty, steps <= keys.count {
                engine.deleteBackward()
                steps += 1
            }
            if !engine.isEmpty { fail("backspace never empties the word", keys, engine.text) }
        }
        print("backspace, config \(configIndex): \(compared) states compared, \(skipped) not comparable")
        #expect(failures.isEmpty, "\(failures.joined(separator: "\n"))")
    }
}
