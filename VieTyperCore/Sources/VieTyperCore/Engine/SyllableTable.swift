/// Every syllable Vietnamese spelling allows, built from onsets and rimes, without tones.
///
/// The table is deliberately generous (it accepts `k` before any vowel, the coda `k` of
/// Central Highlands place names, loan rimes such as `oong`): its job is to tell Vietnamese from
/// other languages, not to judge spelling.
struct SyllableTable: Sendable {
    /// Lowercase, with marks, no tones: `tiêng`, `đươc`, `quyên`.
    let syllables: Set<String>
    /// Every prefix of every syllable, the empty prefix included.
    let prefixes: Set<String>

    static let standard = SyllableTable(extraOnsets: [])
    /// Also takes f, j, w and z as onsets, as in informal writing.
    static let relaxed = SyllableTable(extraOnsets: ["f", "j", "w", "z"])

    init(extraOnsets: [String]) {
        var syllables = Set<String>()
        for onset in SyllableTable.onsets + extraOnsets {
            for rime in SyllableTable.rimes(after: onset) {
                syllables.insert(onset + rime)
            }
        }
        // The two letters that never end a syllable still stand alone when naming them.
        syllables.formUnion(["ă", "â"])
        var prefixes: Set<String> = [""]
        for syllable in syllables {
            var prefix = ""
            for character in syllable {
                prefix.append(character)
                prefixes.insert(prefix)
            }
        }
        self.syllables = syllables
        self.prefixes = prefixes
    }

    /// Whether the letters, exactly as marked, are a whole syllable.
    func isSyllable(_ letters: [Letter]) -> Bool {
        syllables.contains(String(letters.map(\.marked)))
    }

    /// Whether more letters or marks could still turn the letters into a syllable. An unmarked
    /// vowel stands for any of its marked forms, because the mark may be typed later.
    func canBecomeSyllable(_ letters: [Letter]) -> Bool {
        search(letters, from: 0, prefix: "")
    }

    private func search(_ letters: [Letter], from index: Int, prefix: String) -> Bool {
        guard index < letters.count else { return true }
        let letter = letters[index]
        let forms: [Character] =
            letter.mark == .none ? (SyllableTable.markedForms[letter.base] ?? [letter.base]) : [letter.marked]
        for form in forms {
            let next = prefix + String(form)
            if prefixes.contains(next), search(letters, from: index + 1, prefix: next) { return true }
        }
        return false
    }

    static let markedForms: [Character: [Character]] = [
        "a": ["a", "ă", "â"], "e": ["e", "ê"], "o": ["o", "ô", "ơ"], "u": ["u", "ư"], "d": ["d", "đ"],
    ]

    static let onsets = [
        "", "b", "c", "ch", "d", "đ", "g", "gh", "gi", "h", "k", "kh", "l", "m", "n", "ng", "ngh", "nh",
        "p", "ph", "qu", "r", "s", "t", "th", "tr", "v", "x",
    ]

    static let rimes: [String] = """
        a e ê i y o ô ơ u ư
        ai ao au ay âu ây eo êu ia iu oa oe oi ôi ơi ua uê ui uy ưa ưi ưu uơ
        iêu yêu oai oay oao oeo uây uôi ươi ươu uya uyu uêu
        am an ang anh ap at ac ach ak
        ăm ăn ăng ăp ăt ăc ăk
        âm ân âng âp ât âc
        em en eng ep et ec
        êm ên ênh êp êt êch
        im in inh ip it ich
        om on ong op ot oc oong ooc
        ôm ôn ông ôp ôt ôc
        ơm ơn ơp ơt
        um un ung up ut uc
        ưm ưn ưng ưt ưc
        iêm iên iêng iêp iêt iêc
        yêm yên yêng yêt
        uôm uôn uông uôt uôc
        ươm ươn ương ươp ươt ươc
        oam oan oang oanh oap oat oac oach
        oăm oăn oăng oăt oăc
        oen oet
        uân uâng uât
        uên uêt uênh uêch
        uyn uynh uyt uych uyp
        uyên uyêt
        """.split(whereSeparator: \.isWhitespace).map(String.init)

    /// The rimes an onset can take, spelled as they are written after it.
    static func rimes(after onset: String) -> [String] {
        switch onset {
        case "c", "g", "ng":
            return rimes.filter { !"eêiy".contains($0.first!) }
        case "gh", "ngh":
            return rimes.filter { "eêi".contains($0.first!) }
        case "gi":
            // "gi" swallows a following i: gi + in is written "gin", gi + iêng "giêng".
            return rimes.filter { $0.first != "y" }.map { $0.first == "i" ? String($0.dropFirst()) : $0 }
        case "qu":
            // The u belongs to the onset, so "uy…" rimes lose it: quy, quýt, quyên.
            let plain = rimes.filter { "aăâeêiyơ".contains($0.first!) }
            let rounded = rimes.filter { $0.hasPrefix("uy") }.map { String($0.dropFirst()) }
            return plain + rounded + ["ôc"]
        default:
            return rimes
        }
    }
}
