/// How keys turn into marks and tones.
public enum TypingMethod: String, Codable, Sendable, CaseIterable {
    /// `aa` â, `aw` ă, `ow` ơ, `uw` ư, `dd` đ, `s f r x j` tones, and a lone `w` types ư.
    case telex
    /// Telex where a lone `w` stays a `w`.
    case simpleTelex
    /// Digits: `1`–`5` tones, `6` â ê ô, `7` ơ ư, `8` ă, `9` đ, `0` removes the tone.
    case vni
}

public struct EngineConfig: Equatable, Sendable {
    public var method: TypingMethod
    /// `hoà`, `thuý` when true; `hòa`, `thúy` when false.
    public var modernTonePlacement: Bool
    /// Apply a mark or a tone only where Vietnamese spelling could accept it.
    public var checksSpelling: Bool
    /// When a finished word is not Vietnamese, give back the keys exactly as typed.
    public var restoresNonVietnamese: Bool
    /// Accept f, j, w and z as initial consonants.
    public var allowsExtraOnsets: Bool

    public init(
        method: TypingMethod = .telex,
        modernTonePlacement: Bool = true,
        checksSpelling: Bool = true,
        restoresNonVietnamese: Bool = true,
        allowsExtraOnsets: Bool = false
    ) {
        self.method = method
        self.modernTonePlacement = modernTonePlacement
        self.checksSpelling = checksSpelling
        self.restoresNonVietnamese = restoresNonVietnamese
        self.allowsExtraOnsets = allowsExtraOnsets
    }
}

/// Composes one Vietnamese word from keystrokes.
///
/// The engine holds the word being typed as letters with marks plus one tone, and the keys that
/// produced them. Feed it the keys of a word with `type`, show `text`, and call `finish` when the
/// word ends. It knows nothing about the application the text goes to.
public struct Engine: Sendable {
    public var config: EngineConfig

    private var letters: [Letter] = []
    private var tone: Tone = .none
    /// The keys typed for this word. `owner` is the index of the letter a key made or marked, or
    /// `toneOwner` for a tone key.
    private var keys: [(key: Character, owner: Int)] = []
    /// No more marks or tones for this word: it is not Vietnamese.
    private var locked = false
    /// Keys that were typed twice to take a mark back; they stay plain letters for this word.
    private var blocked: Set<Character> = []
    /// False for a word read back from the document, whose keys are unknown.
    private var keysAreKnown = true
    /// A doubled key took a mark back somewhere in this word.
    private var tookBack = false
    /// A key removed the tone (`z`, or `0` in VNI), so the word shows fewer letters than were typed.
    private var removedTone = false
    /// The last letter typed again after the word, as people draw a word out: "chàooo", "ơiii".
    /// These are kept apart from `letters`, so that the word under them stays a syllable and
    /// still takes its marks and its tone.
    private var drawnOut = ""
    /// The first of those letters did not come right after the key of the letter it repeats:
    /// "wifi" reads as "ừi" and one more i.
    private var drawnOutLate = false

    private static let toneOwner = -1

    public init(config: EngineConfig = EngineConfig()) {
        self.config = config
    }

    // MARK: Reading the state

    /// The word as it should be displayed now.
    public var text: String {
        let toneIndex = tone == .none ? nil : shape.toneIndex(in: letters, modernStyle: config.modernTonePlacement)
        var result = ""
        for (index, letter) in letters.enumerated() {
            result += letter.rendered(tone: index == toneIndex ? tone : .none)
        }
        return result + drawnOut
    }

    public var isEmpty: Bool { letters.isEmpty }

    /// False once the word is known not to be Vietnamese: further keys only add letters.
    public var canStillChange: Bool { !locked }

    /// True when the word is not Vietnamese and shows exactly the keys that were typed, so that
    /// nothing the engine knows could still change it.
    public var isPlainText: Bool { locked && !tookBack && !removedTone && !hasMarks }

    /// The keys of the word exactly as they were typed, or nil for a word read back from the
    /// document, whose keys are unknown.
    public var typedKeys: String? { keysAreKnown ? String(keys.map(\.key)) : nil }

    /// The letters of the word, for tests that check them against the syllable table.
    var lettersForTesting: [Letter] { letters }

    /// Whether `key` belongs to a word for this engine. Anything else ends the word.
    public func accepts(_ key: Character) -> Bool {
        guard key.isASCII else { return false }
        if key.isLetter { return true }
        return config.method == .vni && key.isNumber && !letters.isEmpty
    }

    // MARK: Typing

    /// Adds one key to the word. Returns false when the key is not part of the word (a VNI digit
    /// with nothing to act on): the caller then ends the word and inserts the key itself.
    @discardableResult
    public mutating func type(_ key: Character) -> Bool {
        guard accepts(key) else { return false }
        let lower = Character(key.lowercased())
        if key.isLetter, locked || blocked.contains(lower) || (!drawnOut.isEmpty && lower == letters.last?.base) {
            append(key)
            return true
        }
        switch config.method {
        case .telex, .simpleTelex:
            typeTelex(key, lower)
            return true
        case .vni:
            return typeVNI(key, lower)
        }
    }

    private mutating func typeTelex(_ key: Character, _ lower: Character) {
        let done: Bool
        switch lower {
        case "s": done = setTone(.acute, key)
        case "f": done = setTone(.grave, key)
        case "r": done = setTone(.hook, key)
        case "x": done = setTone(.tilde, key)
        case "j": done = setTone(.dot, key)
        case "z": done = removeTone(key)
        case "a", "e", "o": done = setCircumflex(on: [lower], key)
        case "w": done = setHornOrBreve([.breve, .horn], key) || typeLoneW(key)
        case "d": done = setStroke(key)
        default: done = false
        }
        if !done { append(key) }
    }

    private mutating func typeVNI(_ key: Character, _ lower: Character) -> Bool {
        guard key.isNumber else {
            append(key)
            return true
        }
        guard !locked, !blocked.contains(lower) else { return false }
        switch lower {
        case "1": return setTone(.acute, key)
        case "2": return setTone(.grave, key)
        case "3": return setTone(.hook, key)
        case "4": return setTone(.tilde, key)
        case "5": return setTone(.dot, key)
        case "0": return removeTone(key)
        case "6": return setCircumflex(on: ["a", "e", "o"], key)
        case "7": return setHornOrBreve([.horn], key)
        case "8": return setHornOrBreve([.breve], key)
        case "9": return setStroke(key)
        default: return false
        }
    }

    /// Removes the last displayed letter, with its mark, and the tone if that letter carried it.
    /// Returns false when the word is already empty.
    ///
    /// From here on the word behaves as if the user had typed exactly what is left on screen.
    @discardableResult
    public mutating func deleteBackward() -> Bool {
        guard !letters.isEmpty else { return false }
        if !drawnOut.isEmpty {
            drawnOut.removeLast()
            if keysAreKnown { rebuildKeys() }
            return true
        }
        let index = letters.count - 1
        let toneIndex = shape.toneIndex(in: letters, modernStyle: config.modernTonePlacement)
        letters.removeLast()
        if tone != .none, toneIndex == index || !letters.contains(where: \.isVowel) { tone = .none }
        if keysAreKnown {
            rebuildKeys()
        } else {
            keys.removeAll { $0.owner == index }
            blocked.removeAll()
        }
        locked = !isPlausible
        return true
    }

    /// Replaces the recorded keys by the shortest ones that type what is shown: each mark right
    /// after its letter, the tone last. The keys typed before a backspace no longer describe the
    /// word, and giving them back later would bring up letters the user has deleted.
    private mutating func rebuildKeys() {
        keys.removeAll(keepingCapacity: true)
        blocked.removeAll()
        let telex = config.method != .vni
        for (index, letter) in letters.enumerated() {
            func add(_ key: Character) {
                keys.append((letter.upper ? Character(key.uppercased()) : key, index))
            }
            if letter.fromLoneW {
                add("w")
                continue
            }
            add(letter.base)
            switch letter.mark {
            case .none: break
            case .circumflex: add(telex ? letter.base : "6")
            case .breve: add(telex ? "w" : "8")
            case .horn: add(telex ? "w" : "7")
            case .stroke: add(telex ? "d" : "9")
            }
            if letter.doubled {
                add(letter.base)
                blocked.insert(letter.base)
            }
        }
        if tone != .none {
            let key = Array(telex ? "sfrxj" : "12345")[Int(tone.rawValue) - 1]
            let upper = letters.last?.upper ?? false
            keys.append((upper ? Character(key.uppercased()) : key, Engine.toneOwner))
        }
        for key in drawnOut { keys.append((key, Engine.toneOwner)) }
        drawnOutLate = false
        tookBack = letters.contains(where: \.doubled)
        removedTone = false
    }

    /// Ends the word and returns its final text: the composed word, or the keys as typed when the
    /// result is not Vietnamese and `restoresNonVietnamese` is on.
    ///
    /// `isForeignWord` says whether a string is a word of another language the user writes. It
    /// settles one case the engine cannot: a doubled key that took a mark back. "issue" typed in
    /// full reads "isue" by then, and only a dictionary knows that the typed keys were the word.
    public mutating func finish(isForeignWord: ((String) -> Bool)? = nil) -> String {
        defer { reset() }
        let typed = String(keys.map(\.key))
        guard hasMarks else {
            guard keysAreKnown, config.restoresNonVietnamese else { return text }
            if tookBack, let isForeignWord, isForeignWord(typed), !isForeignWord(text) { return typed }
            if removedTone, !isWord { return typed }
            return text
        }
        // "ươ" cannot end a syllable; the open form is "uơ" (thuở, huơ).
        let vowels = shape.vowels
        if !shape.hasCoda, vowels.count == 2,
           letters[vowels[0]].marked == "ư", letters[vowels[1]].marked == "ơ" {
            letters[vowels[0]].mark = .none
        }
        guard config.restoresNonVietnamese, keysAreKnown else { return text }
        // Abbreviations such as "đc" and "ĐH" have no vowel to judge by.
        guard letters.contains(where: \.isVowel) else { return text }
        guard isWord else { return typed }
        // One letter more that did not follow its own letter is as likely another word: wifi, hifi.
        if drawnOut.count == 1, drawnOutLate { return typed }
        if !drawnOut.isEmpty, let isForeignWord, isForeignWord(typed) { return typed }
        return text
    }

    public mutating func reset() {
        letters.removeAll(keepingCapacity: true)
        keys.removeAll(keepingCapacity: true)
        tone = .none
        locked = false
        blocked.removeAll()
        keysAreKnown = true
        tookBack = false
        removedTone = false
        drawnOut = ""
        drawnOutLate = false
    }

    /// Takes over a word that is already in the document, so that a tone or mark key typed after
    /// moving back to it still works. Returns false when the text is not something the engine
    /// could have produced.
    public mutating func load(_ displayed: String) -> Bool {
        reset()
        var toneAt: Int?
        for character in displayed {
            let lower = Character(character.lowercased())
            let upper = character != lower
            if let parts = Letter.decomposed[lower] {
                if parts.tone != .none {
                    guard tone == .none else { reset(); return false }
                    tone = parts.tone
                    toneAt = letters.count
                }
                letters.append(Letter(base: parts.base, upper: upper, mark: parts.mark))
            } else if lower.isASCII, lower.isLetter {
                letters.append(Letter(base: lower, upper: upper))
            } else {
                reset()
                return false
            }
            keys.append((character, letters.count - 1))
        }
        keysAreKnown = false
        // A word that was drawn out: the letters repeated at its end are kept apart again.
        while letters.count > 1, !isPlausible, let last = letters.last, last.mark == .none,
              toneAt != letters.count - 1, last.base == letters[letters.count - 2].base,
              hasMarks || last.isVowel {
            drawnOut = (last.upper ? last.base.uppercased() : String(last.base)) + drawnOut
            letters.removeLast()
        }
        for index in keys.indices where keys[index].owner >= letters.count { keys[index].owner = Engine.toneOwner }
        locked = !isPlausible
        return true
    }

    // MARK: Rules

    private var table: SyllableTable { config.allowsExtraOnsets ? .relaxed : .standard }
    private var shape: SyllableShape { SyllableShape(letters) }
    private var hasMarks: Bool { tone != .none || letters.contains { $0.mark != .none } }

    /// Whether the word, as it stands, is a complete Vietnamese syllable.
    private var isWord: Bool {
        table.isSyllable(letters) && (!shape.hasStopCoda || tone.fitsStopCoda)
    }

    /// Whether the word could still become a Vietnamese syllable.
    private var isPlausible: Bool {
        guard letters.allSatisfy({ $0.base.isASCII && $0.base.isLetter }) else { return false }
        guard config.checksSpelling else { return true }
        guard table.canBecomeSyllable(letters) else { return false }
        return tone == .none || tone.fitsStopCoda || !shape.hasStopCoda
    }

    /// A word that was drawn out still takes the tone it lacks, and the mark it lacks when the
    /// letter drawn out is a vowel: chaooof is chàooo, oiiiw is ơiii. Nothing typed after it takes
    /// a mark back or changes one: the n and the a that end "banana" are letters.
    private var takesMarks: Bool { drawnOut.isEmpty || letters.last?.isVowel == true }

    private func couldBeSyllable(_ candidate: [Letter]) -> Bool {
        !config.checksSpelling || table.canBecomeSyllable(candidate)
    }

    /// Adds the key as a letter of its own. When that makes the word stop being Vietnamese, the
    /// marks typed so far come off and the keys show as they were typed.
    private mutating func append(_ key: Character, doubled: Bool = false) {
        let lower = Character(key.lowercased())
        if !drawnOut.isEmpty {
            if lower == letters.last?.base {
                drawnOut.append(key)
                keys.append((key, Engine.toneOwner))
                return
            }
            // Another letter after them: the word is not one drawn out, and they are letters
            // like any other.
            letters += drawnOut.map { Letter(base: Character($0.lowercased()), upper: $0.isUppercase) }
            drawnOut = ""
        }
        letters.append(Letter(base: lower, upper: key != lower, doubled: doubled))
        keys.append((key, letters.count - 1))
        guard !locked else { return }
        // A key that has just taken a horn back must not bring it in again.
        if !doubled { completeHorn() }
        guard !isPlausible else { return }
        // The last letter typed again draws the word out and leaves it as it is: chafooo is chàooo.
        // A word with no mark yet is drawn out by a vowel only: "app" and "inn" end in two
        // consonants, and the s after them is a letter.
        if letters.count > 1, letters[letters.count - 2].base == lower, hasMarks || Letter.vowels.contains(lower) {
            let before = keys[keys.count - 2]
            drawnOutLate = before.owner != letters.count - 2 || Character(before.key.lowercased()) != lower
            letters.removeLast()
            keys[keys.count - 1].owner = Engine.toneOwner
            drawnOut = String(key)
            return
        }
        // A word without a vowel is an abbreviation ("đc", "ĐH"): its stroke stays.
        if hasMarks || removedTone, keysAreKnown, config.checksSpelling, letters.contains(where: \.isVowel) {
            letters = keys.map { Letter(base: Character($0.key.lowercased()), upper: $0.key.isUppercase) }
            keys = keys.enumerated().map { (key: $1.key, owner: $0) }
            tone = .none
        }
        locked = true
    }

    /// "ưo" followed by another letter is always "ươ": thuwong gives thương.
    private mutating func completeHorn() {
        let last = letters.count - 1
        guard last >= 2, letters[last - 2].marked == "ư", letters[last - 1].marked == "o" else { return }
        var candidate = letters
        candidate[last - 1].mark = .horn
        if couldBeSyllable(candidate) { letters = candidate }
    }

    private mutating func setTone(_ newTone: Tone, _ key: Character) -> Bool {
        guard letters.contains(where: \.isVowel), drawnOut.isEmpty || tone == .none else { return false }
        if tone == newTone { return takeBack(key) { $0.tone = .none } }
        if config.checksSpelling, shape.hasStopCoda, !newTone.fitsStopCoda { return false }
        tone = newTone
        keys.append((key, Engine.toneOwner))
        return true
    }

    private mutating func removeTone(_ key: Character) -> Bool {
        guard tone != .none, drawnOut.isEmpty else { return false }
        tone = .none
        removedTone = true
        keys.append((key, Engine.toneOwner))
        return true
    }

    private mutating func setCircumflex(on bases: Set<Character>, _ key: Character) -> Bool {
        guard takesMarks else { return false }
        let targets = shape.vowels.filter { bases.contains(letters[$0].base) }
        for index in targets.reversed() where letters[index].mark != .circumflex {
            var candidate = letters
            candidate[index].mark = .circumflex
            // "ươ" + o is "uô": the u loses its horn with the o. A "ư" typed with a lone w keeps
            // it, because a plain u in its place would be a letter nobody typed.
            if index > 0, letters[index].mark == .horn, candidate[index - 1].marked == "ư",
               !candidate[index - 1].fromLoneW {
                candidate[index - 1].mark = .none
            }
            if couldBeSyllable(candidate) {
                letters = candidate
                keys.append((key, index))
                return true
            }
        }
        if let index = targets.last(where: { letters[$0].mark == .circumflex }) {
            return takeBack(key) { $0.letters[index].mark = .none }
        }
        return false
    }

    private mutating func setHornOrBreve(_ marks: Set<Mark>, _ key: Character) -> Bool {
        guard takesMarks else { return false }
        let vowels = shape.vowels
        var candidates: [[Letter]] = []
        func candidate(_ changes: [(Int, Mark)]) -> [Letter] {
            var result = letters
            for (index, mark) in changes { result[index].mark = mark }
            return result
        }
        if marks.contains(.horn) {
            // "uo" takes both horns at once: thuowng and thuongw give thương.
            for (first, second) in zip(vowels, vowels.dropFirst())
            where letters[first].base == "u" && letters[first].mark != .circumflex && letters[second].marked == "o" {
                candidates.append(candidate([(first, .horn), (second, .horn)]))
            }
        }
        if marks.contains(.breve) {
            candidates += vowels.filter { letters[$0].marked == "a" }.map { candidate([($0, .breve)]) }
        }
        if marks.contains(.horn) {
            candidates += vowels.filter { letters[$0].marked == "o" }.map { candidate([($0, .horn)]) }
            candidates += vowels.filter { letters[$0].marked == "u" }.map { candidate([($0, .horn)]) }
        }
        if let chosen = candidates.first(where: couldBeSyllable) {
            let changed = chosen.indices.last { chosen[$0].mark != letters[$0].mark } ?? 0
            letters = chosen
            keys.append((key, changed))
            return true
        }
        // The "o" of "ưo" took its horn by itself when the next letter came. The key typed for
        // it afterwards is that horn's own key, not a second one taking it back: thuwongw is thương.
        if marks.contains(.horn), keysAreKnown,
           let owed = vowels.first(where: { index in
               letters[index].marked == "ơ" && keys.filter { $0.owner == index }.count == 1
           }) {
            keys.append((key, owed))
            return true
        }
        let marked = vowels.filter { marks.contains(letters[$0].mark) && !letters[$0].fromLoneW }
        guard !marked.isEmpty else { return false }
        return takeBack(key) { engine in
            for index in marked { engine.letters[index].mark = .none }
        }
    }

    /// A `w` with no vowel to mark types "ư"; a second `w` turns it back into "w".
    private mutating func typeLoneW(_ key: Character) -> Bool {
        guard config.method == .telex, drawnOut.isEmpty else { return false }
        if let last = letters.last, last.fromLoneW {
            return takeBack(key) { $0.letters.removeLast() }
        }
        var candidate = letters
        candidate.append(Letter(base: "u", upper: key.isUppercase, mark: .horn, fromLoneW: true))
        guard couldBeSyllable(candidate) else { return false }
        letters = candidate
        keys.append((key, letters.count - 1))
        return true
    }

    /// The key makes the "d" that begins the word a "đ", wherever in the word it is typed:
    /// dduowcj, duowcjd and duocdwj are all được.
    private mutating func setStroke(_ key: Character) -> Bool {
        guard takesMarks, let first = letters.first, first.base == "d" else { return false }
        if first.mark == .stroke { return takeBack(key) { $0.letters[0].mark = .none } }
        var candidate = letters
        candidate[0].mark = .stroke
        guard couldBeSyllable(candidate) else { return false }
        letters = candidate
        keys.append((key, 0))
        return true
    }

    /// The same key typed again undoes its mark and stays in the word as a plain character.
    private mutating func takeBack(_ key: Character, _ undo: (inout Engine) -> Void) -> Bool {
        guard drawnOut.isEmpty else { return false }
        undo(&self)
        blocked.insert(Character(key.lowercased()))
        tookBack = true
        append(key, doubled: true)
        return true
    }
}
