/// What a conversion made.
public struct ConvertResult: Equatable, Sendable {
    public var text: String
    /// How many Vietnamese letters are written differently from the way they came in.
    public var changed = 0
    /// How many capitals with a tone were written with the code of their small letter: TCVN3 has
    /// no code for them, and shows them as capitals only in a font that draws capitals.
    public var capitalsWithoutCode = 0
    /// How many characters that are no Vietnamese letters went into a font encoding unchanged
    /// and are codes of Vietnamese letters there: × is ì in TCVN3, ï with a vowel before it is ị
    /// in VNI. Whoever reads the result in that encoding sees the Vietnamese letter.
    public var signsReadAsLetters = 0

    public init(text: String, changed: Int = 0, capitalsWithoutCode: Int = 0, signsReadAsLetters: Int = 0) {
        self.text = text
        self.changed = changed
        self.capitalsWithoutCode = capitalsWithoutCode
        self.signsReadAsLetters = signsReadAsLetters
    }
}

/// Rewrites Vietnamese text from one encoding into another. Only the 134 Vietnamese letters
/// change; every other character goes through as it is.
public enum Converter {
    /// - Parameter capitalFont: The text was shown in a font that draws capitals only, so every
    ///   letter of it is read as a capital. Only TCVN3 text has such fonts.
    public static func convert(
        _ text: String, from source: VietCharset, to target: VietCharset, capitalFont: Bool = false
    ) -> ConvertResult {
        let read = decode(text, from: source, capitalFont: capitalFont)
        var result = encode(read.text, to: target)
        // Compared code by code: two strings that differ only in how a letter is composed are equal.
        result.changed = result.text.utf8.elementsEqual(text.utf8) ? 0 : max(read.changed, result.changed)
        return result
    }

    /// Reads `text` into Unicode with one code point for each letter.
    static func decode(_ text: String, from source: VietCharset, capitalFont: Bool = false) -> ConvertResult {
        guard let table = CodeTable.table(for: source) else { return compose(text) }
        var output = ScalarWriter(capacity: text.utf8.count)
        var changed = 0
        var scalars = text.unicodeScalars.makeIterator()
        var held: UInt32?
        while true {
            let value: UInt32
            if let waiting = held {
                value = waiting
                held = nil
            } else if let next = scalars.next() {
                value = next.value
            } else {
                break
            }
            guard value < 0x100 else {
                output.append(value)
                continue
            }
            var letter = value
            if table.startsPair[Int(value)], let next = scalars.next() {
                if next.value < 0x100, let pair = table.pairs[UInt16(value) << 8 | UInt16(next.value)] {
                    letter = pair
                } else {
                    held = next.value
                }
            }
            if letter == value, table.single[Int(value)] != 0 { letter = table.single[Int(value)] }
            if capitalFont {
                if letter >= 0x61, letter <= 0x7A {
                    letter -= 32
                } else if let capital = VietAlphabet.capital[letter] {
                    letter = capital
                }
            }
            if letter != value { changed += 1 }
            output.append(letter)
        }
        return ConvertResult(text: output.text, changed: changed)
    }

    /// Writes Unicode text, one code point for each letter, in `target`.
    static func encode(_ text: String, to target: VietCharset) -> ConvertResult {
        if target == .unicode { return ConvertResult(text: text) }
        let table = CodeTable.table(for: target)
        var output = ScalarWriter(capacity: text.utf8.count)
        var changed = 0
        var capitalsWithoutCode = 0
        var signsReadAsLetters = 0
        for scalar in text.unicodeScalars {
            let value = scalar.value
            guard value >= 0xC0 else {
                if value >= 0x80, let table, table.single[Int(value)] != 0 || table.endsPair[Int(value)] { signsReadAsLetters += 1 }
                output.append(value)
                continue
            }
            guard let table else {
                if let parts = VietAlphabet.toneOff[value] {
                    output.append(parts.letter)
                    output.append(parts.mark)
                    changed += 1
                } else {
                    output.append(value)
                }
                continue
            }
            var codes = table.codes[value]
            if codes == nil, let small = VietAlphabet.lowered[value], let code = table.codes[small] {
                codes = code
                capitalsWithoutCode += 1
            }
            guard let codes else {
                if value < 0x100, table.single[Int(value)] != 0 || table.endsPair[Int(value)] { signsReadAsLetters += 1 }
                output.append(value)
                continue
            }
            output.append(UInt32(codes & 0xFF))
            if codes > 0xFF { output.append(UInt32(codes >> 8)) }
            if UInt32(codes) != value { changed += 1 }
        }
        return ConvertResult(
            text: output.text, changed: changed, capitalsWithoutCode: capitalsWithoutCode, signsReadAsLetters: signsReadAsLetters)
    }

    /// Joins each Vietnamese letter that is written with combining marks into one code point.
    /// Marks on anything else stay as they are.
    private static func compose(_ text: String) -> ConvertResult {
        var output = ScalarWriter(capacity: text.utf8.count)
        var changed = 0
        var last: UInt32 = 0
        var lastStart = 0
        var lastCounted = false
        for scalar in text.unicodeScalars {
            let value = scalar.value
            if value >= 0x0300, value <= 0x0323,
               let joined = VietAlphabet.composed[UInt64(last) << 32 | UInt64(value)] {
                output.truncate(to: lastStart)
                output.append(joined)
                last = joined
                if !lastCounted { changed += 1 }
                lastCounted = true
                continue
            }
            last = value
            lastStart = output.count
            lastCounted = false
            output.append(value)
        }
        return ConvertResult(text: output.text, changed: changed)
    }
}

/// Builds a string from code points, as UTF-8.
struct ScalarWriter {
    private var bytes: [UInt8] = []

    init(capacity: Int) {
        bytes.reserveCapacity(capacity)
    }

    var count: Int { bytes.count }
    var text: String { String(decoding: bytes, as: UTF8.self) }

    mutating func truncate(to count: Int) {
        bytes.removeSubrange(count...)
    }

    mutating func append(_ value: UInt32) {
        switch value {
        case ..<0x80:
            bytes.append(UInt8(value))
        case ..<0x800:
            bytes.append(UInt8(0xC0 | value >> 6))
            bytes.append(UInt8(0x80 | value & 0x3F))
        case ..<0x10000:
            bytes.append(UInt8(0xE0 | value >> 12))
            bytes.append(UInt8(0x80 | value >> 6 & 0x3F))
            bytes.append(UInt8(0x80 | value & 0x3F))
        default:
            bytes.append(UInt8(0xF0 | value >> 18))
            bytes.append(UInt8(0x80 | value >> 12 & 0x3F))
            bytes.append(UInt8(0x80 | value >> 6 & 0x3F))
            bytes.append(UInt8(0x80 | value & 0x3F))
        }
    }
}
