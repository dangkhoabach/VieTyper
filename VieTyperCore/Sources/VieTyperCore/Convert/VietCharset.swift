/// A way of writing Vietnamese text.
public enum VietCharset: String, Codable, Sendable, CaseIterable {
    /// Unicode with one code point for each letter.
    case unicode
    /// Unicode with the tone as a combining mark after its letter, the way Windows-1258 writes it.
    case unicodeCombining
    /// TCVN 5712:1993 VN3, the encoding of the ABC fonts such as .VnTime.
    case tcvn3
    /// The encoding of the VNI fonts for Windows, such as VNI-Times.
    case vniWindows

    /// Whether the text only reads as Vietnamese in a font made for this encoding.
    public var isFontEncoding: Bool { self == .tcvn3 || self == .vniWindows }
}

/// The 134 letters of Vietnamese that ASCII does not have.
enum VietAlphabet {
    /// The 67 small letters: every vowel with a mark or a tone, and đ.
    static let small: [Unicode.Scalar] = {
        var letters: [Unicode.Scalar] = []
        for vowel in "aăâeêioôơuưy" {
            for form in Letter.toned[vowel] ?? [] where !form.isASCII {
                letters += form.unicodeScalars
            }
        }
        letters.append("đ")
        precondition(letters.count == 67)
        return letters
    }()

    /// The capital of each small letter, and the small letter of each capital.
    static let capital: [UInt32: UInt32] = pairs(smallToCapital: true)
    static let lowered: [UInt32: UInt32] = pairs(smallToCapital: false)

    private static func pairs(smallToCapital: Bool) -> [UInt32: UInt32] {
        var table: [UInt32: UInt32] = [:]
        for letter in small {
            let scalars = Array(String(letter).uppercased().unicodeScalars)
            precondition(scalars.count == 1)
            if smallToCapital {
                table[letter.value] = scalars[0].value
            } else {
                table[scalars[0].value] = letter.value
            }
        }
        return table
    }

    /// What each of the 134 letters is made of. The base is a small ASCII letter.
    static let parts: [UInt32: (base: Character, mark: Mark, tone: Tone)] = {
        var table: [UInt32: (Character, Mark, Tone)] = [:]
        for letter in small {
            guard let parts = Letter.decomposed[Character(letter)] else { preconditionFailure() }
            table[letter.value] = parts
            table[capital[letter.value]!] = parts
        }
        precondition(table.count == 134)
        return table
    }()

    /// The combining mark that writes each tone.
    static let toneMarks: [(tone: Tone, mark: UInt32)] = [
        (.acute, 0x0301), (.grave, 0x0300), (.hook, 0x0309), (.tilde, 0x0303), (.dot, 0x0323),
    ]

    /// A letter with a tone, as the same letter without it and the tone.
    static let toneOff: [UInt32: (letter: UInt32, mark: UInt32)] = {
        var table: [UInt32: (UInt32, UInt32)] = [:]
        for forms in Letter.toned.values {
            for (tone, mark) in toneMarks {
                let plain = forms[0].unicodeScalars.first!.value
                let toned = forms[Int(tone.rawValue)].unicodeScalars.first!.value
                table[toned] = (plain, mark)
                table[capital[toned] ?? toned - 32] = (capital[plain] ?? plain - 32, mark)
            }
        }
        precondition(table.count == 120)
        return table
    }()

    /// A letter and a combining mark, as the one letter they make. The marks are the five tones
    /// and the circumflex, breve and horn; they may come in any order.
    static let composed: [UInt64: UInt32] = {
        var table: [UInt64: UInt32] = [:]
        func add(_ letter: Character, _ mark: UInt32, _ result: Character) {
            let from = letter.unicodeScalars.first!.value
            let to = result.unicodeScalars.first!.value
            table[UInt64(from) << 32 | UInt64(mark)] = to
            let capitalFrom = capital[from] ?? from - 32
            table[UInt64(capitalFrom) << 32 | UInt64(mark)] = capital[to] ?? to - 32
        }
        let shapes: [(plain: Character, mark: UInt32, shaped: Character)] = [
            ("a", 0x0302, "â"), ("a", 0x0306, "ă"), ("e", 0x0302, "ê"),
            ("o", 0x0302, "ô"), ("o", 0x031B, "ơ"), ("u", 0x031B, "ư"),
        ]
        for forms in Letter.toned.values {
            for (tone, mark) in toneMarks { add(forms[0], mark, forms[Int(tone.rawValue)]) }
        }
        for (plain, mark, shaped) in shapes {
            guard let plainForms = Letter.toned[plain], let shapedForms = Letter.toned[shaped] else { continue }
            for index in plainForms.indices { add(plainForms[index], mark, shapedForms[index]) }
        }
        return table
    }()
}
