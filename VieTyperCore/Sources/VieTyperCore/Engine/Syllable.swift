/// How the letters of a word divide into onset, vowels and coda.
struct SyllableShape {
    /// Indexes of the vowels that form the nucleus, in order.
    var vowels: [Int] = []
    /// Whether a consonant follows the nucleus.
    var hasCoda = false
    /// Whether that consonant is p, t, c, ch or k.
    var hasStopCoda = false

    init(_ letters: [Letter]) {
        guard var start = letters.firstIndex(where: \.isVowel) else { return }
        // In "qu" and "gi" the vowel is part of the onset when another vowel follows.
        if start == 1, start + 1 < letters.count, letters[start + 1].isVowel,
           (letters[0].base == "q" && letters[1].base == "u") || (letters[0].base == "g" && letters[1].base == "i") {
            start += 1
        }
        var end = start
        while end < letters.count, letters[end].isVowel { end += 1 }
        vowels = Array(start..<end)
        hasCoda = end < letters.count
        if hasCoda {
            let coda = String(letters[end...].map(\.base))
            hasStopCoda = ["p", "t", "c", "ch", "k"].contains(coda)
        }
    }

    /// The vowel that carries the tone, or nil when there is no vowel.
    func toneIndex(in letters: [Letter], modernStyle: Bool) -> Int? {
        guard let first = vowels.first, let last = vowels.last else { return nil }
        // A vowel with its own mark takes the tone; in "ươ" that is the second one.
        if let marked = vowels.last(where: { letters[$0].mark != .none }) { return marked }
        switch vowels.count {
        case 1:
            return first
        case 2:
            if hasCoda { return last }
            let pair = String(vowels.map { letters[$0].base })
            if ["oa", "oe", "uy"].contains(pair) { return modernStyle ? last : first }
            return first
        default:
            return hasCoda ? last : vowels[1]
        }
    }
}
