/// The tone of a Vietnamese syllable. A syllable carries at most one.
public enum Tone: UInt8, Sendable, CaseIterable {
    case none, acute, grave, hook, tilde, dot

    /// Syllables ending in p, t, c, ch or k take only these.
    var fitsStopCoda: Bool { self == .acute || self == .dot }
}

/// A diacritic that changes the letter itself (â, ă, ơ, ư, đ), as opposed to a tone.
public enum Mark: UInt8, Sendable {
    case none, circumflex, breve, horn, stroke
}

/// One displayed letter of the word being typed.
struct Letter: Equatable, Sendable {
    /// Lowercase. A to z for anything the engine can work with; other characters lock the word.
    var base: Character
    var upper: Bool
    var mark: Mark = .none
    /// Set when a lone `w` produced this `ư`, so a second `w` can take it back.
    var fromLoneW = false
    /// Set when this letter is the second press of a key that took a mark or a tone back: the
    /// user typed that key twice to get it.
    var doubled = false

    var isVowel: Bool { Letter.vowels.contains(base) }

    static let vowels: Set<Character> = ["a", "e", "i", "o", "u", "y"]

    /// The letter without its tone, as one lowercase character: `ê`, `ư`, `đ`, `t`.
    var marked: Character {
        switch (base, mark) {
        case ("a", .circumflex): "â"
        case ("a", .breve): "ă"
        case ("e", .circumflex): "ê"
        case ("o", .circumflex): "ô"
        case ("o", .horn): "ơ"
        case ("u", .horn): "ư"
        case ("d", .stroke): "đ"
        default: base
        }
    }

    func rendered(tone: Tone) -> String {
        let lower: Character = Letter.toned[marked]?[Int(tone.rawValue)] ?? marked
        return upper ? String(lower).uppercased() : String(lower)
    }

    /// Every vowel with each tone, in the order of `Tone`.
    static let toned: [Character: [Character]] = [
        "a": ["a", "á", "à", "ả", "ã", "ạ"],
        "ă": ["ă", "ắ", "ằ", "ẳ", "ẵ", "ặ"],
        "â": ["â", "ấ", "ầ", "ẩ", "ẫ", "ậ"],
        "e": ["e", "é", "è", "ẻ", "ẽ", "ẹ"],
        "ê": ["ê", "ế", "ề", "ể", "ễ", "ệ"],
        "i": ["i", "í", "ì", "ỉ", "ĩ", "ị"],
        "o": ["o", "ó", "ò", "ỏ", "õ", "ọ"],
        "ô": ["ô", "ố", "ồ", "ổ", "ỗ", "ộ"],
        "ơ": ["ơ", "ớ", "ờ", "ở", "ỡ", "ợ"],
        "u": ["u", "ú", "ù", "ủ", "ũ", "ụ"],
        "ư": ["ư", "ứ", "ừ", "ử", "ữ", "ự"],
        "y": ["y", "ý", "ỳ", "ỷ", "ỹ", "ỵ"],
    ]

    /// The reverse of `rendered`: what a displayed character is made of.
    static let decomposed: [Character: (base: Character, mark: Mark, tone: Tone)] = {
        var table: [Character: (Character, Mark, Tone)] = [:]
        let parts: [Character: (Character, Mark)] = [
            "a": ("a", .none), "ă": ("a", .breve), "â": ("a", .circumflex),
            "e": ("e", .none), "ê": ("e", .circumflex), "i": ("i", .none),
            "o": ("o", .none), "ô": ("o", .circumflex), "ơ": ("o", .horn),
            "u": ("u", .none), "ư": ("u", .horn), "y": ("y", .none),
        ]
        for (vowel, forms) in toned {
            guard let (base, mark) = parts[vowel] else { continue }
            for (index, form) in forms.enumerated() {
                table[form] = (base, mark, Tone(rawValue: UInt8(index)) ?? .none)
            }
        }
        table["đ"] = ("d", .stroke, .none)
        return table
    }()
}
