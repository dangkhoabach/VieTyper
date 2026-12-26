/// How the letters of a text are turned into capitals and small letters.
public enum LetterCase: String, Codable, Sendable, CaseIterable {
    case asWritten
    case capitals
    case small
    /// A capital at the start of every word, small letters after it.
    case words
    /// A capital at the start of every sentence and every line, small letters elsewhere.
    case sentences
}

/// Where the tone goes in a syllable that ends in oa, oe or uy.
public enum TonePlacement: String, Codable, Sendable, CaseIterable {
    case asWritten
    /// On the first vowel: hòa, khỏe, thủy.
    case classic
    /// On the second vowel: hoà, khoẻ, thuỷ.
    case modern
}

/// Changes to Vietnamese text that are not about its encoding. They take Unicode text with one
/// code point for each letter.
public enum TextTransforms {
    /// Takes the marks and tones off the Vietnamese letters: "Đường" becomes "Duong". Letters of
    /// other languages keep their accents.
    public static func removingMarks(from text: String) -> String {
        var output = ScalarWriter(capacity: text.utf8.count)
        for scalar in text.unicodeScalars {
            let value = scalar.value
            if value >= 0xC0, let parts = VietAlphabet.parts[value], let base = parts.base.asciiValue {
                output.append(UInt32(VietAlphabet.lowered[value] == nil ? base : base - 32))
            } else {
                output.append(value)
            }
        }
        return output.text
    }

    public static func applying(_ letterCase: LetterCase, to text: String) -> String {
        switch letterCase {
        case .asWritten: return text
        case .capitals: return text.uppercased()
        case .small: return text.lowercased()
        case .words, .sentences: break
        }
        var result = ""
        result.reserveCapacity(text.utf8.count)
        // Whether the next letter starts a word or a sentence, and whether it follows a hyphen,
        // an apostrophe or a digit inside a word: such a letter is left the way it was written.
        var startsUnit = true
        var followsJoiner = false
        var insideWord = false
        for character in text {
            if character.isLetter {
                if startsUnit {
                    result += character.uppercased()
                } else if followsJoiner, letterCase == .words {
                    result.append(character)
                } else {
                    result += character.lowercased()
                }
                startsUnit = false
                followsJoiner = false
                insideWord = true
                continue
            }
            result.append(character)
            if character.isNumber {
                startsUnit = false
                followsJoiner = true
                insideWord = true
            } else if insideWord, character == "-" || character == "'" || character == "’" {
                followsJoiner = true
            } else if letterCase == .words {
                startsUnit = true
                followsJoiner = false
                insideWord = false
            } else {
                followsJoiner = false
                insideWord = false
                if character.isNewline || character == "." || character == "!" || character == "?" || character == "…" {
                    startsUnit = true
                }
            }
        }
        return result
    }

    /// Moves the tone of every Vietnamese syllable to where `placement` puts it. Words that are
    /// not Vietnamese syllables stay as they are.
    public static func placingTones(_ placement: TonePlacement, in text: String) -> String {
        guard placement != .asWritten else { return text }
        var output = ScalarWriter(capacity: text.utf8.count)
        var word: [UInt32] = []
        var hasTone = false
        func close() {
            if hasTone, let moved = moved(word, modernStyle: placement == .modern) {
                for scalar in moved.unicodeScalars { output.append(scalar.value) }
            } else {
                for value in word { output.append(value) }
            }
            word.removeAll(keepingCapacity: true)
            hasTone = false
        }
        for scalar in text.unicodeScalars {
            let value = scalar.value
            if value < 0x80 ? (value | 0x20 >= 0x61 && value | 0x20 <= 0x7A) : scalar.properties.isAlphabetic {
                word.append(value)
                if value >= 0xC0, let parts = VietAlphabet.parts[value], parts.tone != .none { hasTone = true }
            } else {
                close()
                output.append(value)
            }
        }
        close()
        return output.text
    }

    /// The word with its tone on the vowel the style asks for, or nil when the word is not a
    /// Vietnamese syllable or its tone is already there.
    private static func moved(_ word: [UInt32], modernStyle: Bool) -> String? {
        var letters: [Letter] = []
        var tone = Tone.none
        var toneAt = 0
        for value in word {
            if let parts = VietAlphabet.parts[value] {
                if parts.tone != .none {
                    guard tone == .none else { return nil }
                    tone = parts.tone
                    toneAt = letters.count
                }
                letters.append(Letter(base: parts.base, upper: VietAlphabet.lowered[value] != nil, mark: parts.mark))
            } else if value < 0x80, let scalar = Unicode.Scalar(value | 0x20) {
                letters.append(Letter(base: Character(scalar), upper: value < 0x61))
            } else {
                return nil
            }
        }
        guard VietWord.isSyllable(word[...]) else { return nil }
        guard let target = SyllableShape(letters).toneIndex(in: letters, modernStyle: modernStyle), target != toneAt
        else { return nil }
        return letters.indices.map { letters[$0].rendered(tone: $0 == target ? tone : .none) }.joined()
    }
}
