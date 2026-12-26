import Foundation

/// Converts the text of an RTF document to Unicode and keeps its formatting.
///
/// A document set in old fonts says which encoding each stretch of text is in: its font. So the
/// text is read font by font, each old font is renamed to a Unicode font in the font table, and
/// everything else (bold, tables, pictures) is copied byte for byte. A document that names no
/// old font, as happens once an application without those fonts has opened it, is read by its
/// text instead, paragraph by paragraph.
public enum RTFConverter {
    public struct Result: Equatable, Sendable {
        public var rtf: Data
        /// The text of the converted document, without its formatting.
        public var text: String
        /// The text of the document as it came, before anything was converted.
        public var original: String
        /// How many letters were converted.
        public var changed: Int
        /// The old fonts the text was set in, by name.
        public var oldFonts: [String]
        /// What the detector made of the text, when no old font told the encoding.
        public var detection: Detection?
    }

    /// - Parameters:
    ///   - source: The encoding of the text that is not in an old font, when the user named it.
    ///   - capitalFont: With TCVN3 as `source`: that text was in a font that draws capitals only.
    /// - Returns: nil when the data is not RTF that can be followed to its end.
    public static func toUnicode(_ rtf: Data, source: VietCharset? = nil, capitalFont: Bool = false) -> Result? {
        let bytes = [UInt8](rtf)
        var first = Walker(bytes: bytes, fallback: source.map { .everywhere($0, capitalFont: capitalFont) } ?? .none)
        guard first.walk() else { return nil }
        if source != nil || !first.usedOldFonts.isEmpty { return first.result(detection: nil) }

        let written = String(first.written)
        let readings = Conversion.lineReadings(of: written)
        guard readings.lines.contains(where: { $0?.isFontEncoding == true }) else {
            return first.result(detection: readings.detection)
        }
        var second = Walker(bytes: bytes, fallback: .byParagraph(readings.lines))
        guard second.walk() else { return nil }
        return second.result(detection: readings.detection)
    }

    /// How text that is not in an old font is read.
    enum Fallback {
        case none
        case everywhere(VietCharset, capitalFont: Bool)
        /// One reading for each paragraph; nil or Unicode leaves the paragraph as it is.
        case byParagraph([VietCharset?])
    }

    /// Groups whose content is not text of the document. They are copied as they are.
    static let otherDestinations: Set<String> = [
        "colortbl", "stylesheet", "info", "pict", "object", "objdata", "themedata", "colorschememapping",
        "datastore", "latentstyles", "generator", "listtable", "listoverridetable", "rsidtbl", "filetbl",
        "revtbl", "fldinst", "bkmkstart", "bkmkend", "panose", "falt", "fname", "template", "xmlnstbl",
    ]

    /// Groups that hold text of the document wherever they stand, inside a drawing too: the text
    /// of a text box, a comment, a note, a header or a footer.
    static let textDestinations: Set<String> = [
        "shptxt", "annotation", "footnote", "header", "headerl", "headerr", "headerf", "footer", "footerl", "footerr", "footerf",
    ]

    /// Fonts whose codes are pictures, not letters. Their text is never read as an old encoding.
    static let symbolFonts: Set<String> = ["symbol", "wingdings", "wingdings 2", "wingdings 3", "webdings", "zapfdingbats", "mt extra"]

    /// More stand-ins after a Unicode character than any writer asks for are not believed.
    static let mostStandIns = 16

    /// Control words that end a paragraph or a line, and the ones that stand for a character.
    static let breaks: Set<String> = ["par", "line", "sect", "page", "row", "cell"]
    static let characters: [String: Unicode.Scalar] = [
        "tab": "\t", "emdash": "\u{2014}", "endash": "\u{2013}", "lquote": "\u{2018}", "rquote": "\u{2019}",
        "ldblquote": "\u{201C}", "rdblquote": "\u{201D}", "bullet": "\u{2022}",
    ]

    /// What the bytes 80 to 9F are in Windows-1252, the code page RTF text is written in.
    static let windows1252: [UInt32] = [
        0x20AC, 0x0081, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039, 0x0152,
        0x008D, 0x017D, 0x008F, 0x0090, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122,
        0x0161, 0x203A, 0x0153, 0x009D, 0x017E, 0x0178,
    ]

    /// One pass over the document: copies it to `output`, converting text on the way.
    struct Walker {
        let bytes: [UInt8]
        let fallback: Fallback

        var output: [UInt8] = []
        /// The text of the result, and the text as it was written, for the detector. Text in an
        /// old font is Unicode in both: its encoding is known.
        var text = String.UnicodeScalarView()
        var written = String.UnicodeScalarView()
        /// The text exactly as it came.
        var original = String.UnicodeScalarView()
        var changed = 0
        var usedOldFonts: [String] = []
        private var usedOldFontNumbers: Set<Int> = []

        private var oldFonts: [Int: (name: String, font: LegacyFont)] = [:]
        private var symbolFonts: Set<Int> = []
        private var defaultFont: Int?
        private var paragraph = 0

        private enum Kind { case document, fontTable, other }
        private struct Group {
            var font: Int?
            /// How many characters after a `\u` are its stand-in for readers without Unicode.
            var standIns = 1
            var kind = Kind.document
        }
        private var groups: [Group] = []
        /// Whether nothing but `\*` has come since the group opened: its first control word
        /// says what the group holds.
        private var atGroupStart = false
        private var starred = false

        /// A character of the text and the bytes that wrote it.
        private struct Unit {
            var code: UInt32
            var raw: Range<Int>
            /// Written as a byte of the code page, not as a Unicode value.
            var isByte: Bool
        }
        private var units: [Unit] = []
        private var standInsToSkip = 0

        /// The last character of the run before, when it can be the first half of a letter that
        /// is written with two codes. Formatting that changes between the two halves splits the
        /// letter over two runs; the second run then finishes it here.
        private struct OpenPair {
            var code: UInt32
            var charset: VietCharset
            var capitals: Bool
            var knownByFont: Bool
            /// Where the first half stands in `output`.
            var written: Range<Int>
            /// Whether it was converted on its own, and counted.
            var counted: Bool
        }
        private var openPair: OpenPair?

        // The entry of the font table being read: its name is copied as it comes, and replaced
        // where it stands when the entry ends and names an old font.
        private var entry: Int?
        private var entryIsSymbol = false
        private var symbolDigit: Int?
        private var name: [UInt8] = []
        private var nameWritten: Range<Int>?
        private var nameIsSplit = false

        init(bytes: [UInt8], fallback: Fallback) {
            self.bytes = bytes
            self.fallback = fallback
            output.reserveCapacity(bytes.count + bytes.count / 8)
        }

        func result(detection: Detection?) -> Result {
            Result(
                rtf: Data(output), text: String(text), original: String(original), changed: changed,
                oldFonts: usedOldFonts, detection: detection)
        }

        /// Returns false when the document does not start as RTF or its groups do not close.
        mutating func walk() -> Bool {
            guard bytes.starts(with: Array("{\\rtf".utf8)) else { return false }
            var index = 0
            while index < bytes.count {
                let byte = bytes[index]
                switch byte {
                case UInt8(ascii: "{"):
                    flushRun()
                    var group = groups.last ?? Group(font: defaultFont)
                    if groups.isEmpty { group.font = defaultFont }
                    groups.append(group)
                    atGroupStart = true
                    starred = false
                    output.append(byte)
                    index += 1
                case UInt8(ascii: "}"):
                    flushRun()
                    guard let closing = groups.popLast() else { return false }
                    if closing.kind == .fontTable { flushFontName(terminated: false) }
                    atGroupStart = false
                    output.append(byte)
                    index += 1
                    if groups.isEmpty {
                        // The document is closed. Whatever follows is not part of it.
                        output += bytes[index...]
                        return true
                    }
                case UInt8(ascii: "\\"):
                    guard index + 1 < bytes.count, !groups.isEmpty else { return false }
                    let next = bytes[index + 1]
                    if Self.isLetter(next) {
                        guard let end = control(at: index) else { return false }
                        index = end
                    } else if next == UInt8(ascii: "'") {
                        guard index + 3 < bytes.count, let high = Self.hexValue(bytes[index + 2]),
                              let low = Self.hexValue(bytes[index + 3])
                        else { return false }
                        character(UInt32(high << 4 | low), raw: index..<index + 4, isByte: true)
                        index += 4
                    } else {
                        symbol(next, raw: index..<index + 2)
                        index += 2
                    }
                case 0x0A, 0x0D:
                    // A line end in the file is no character of the text, and does not part what
                    // stands on its two sides: it goes with the character before it.
                    if groups.last?.kind == .document, !units.isEmpty {
                        units[units.count - 1].raw = units[units.count - 1].raw.lowerBound..<index + 1
                    } else {
                        output.append(byte)
                    }
                    index += 1
                default:
                    guard !groups.isEmpty else { return false }
                    character(UInt32(byte), raw: index..<index + 1, isByte: byte >= 0x80)
                    index += 1
                }
            }
            return false
        }

        // MARK: Control words

        /// Handles the control word at `start` and returns the index after it, or nil when it
        /// runs past the end of the document.
        private mutating func control(at start: Int) -> Int? {
            var index = start + 1
            while index < bytes.count, Self.isLetter(bytes[index]) { index += 1 }
            let word = String(decoding: bytes[(start + 1)..<index], as: UTF8.self)
            var parameter: Int?
            let digits = index
            if index < bytes.count, bytes[index] == UInt8(ascii: "-") { index += 1 }
            while index < bytes.count, bytes[index] >= 0x30, bytes[index] <= 0x39 { index += 1 }
            if index > digits {
                parameter = Int(String(decoding: bytes[digits..<index], as: UTF8.self))
                if parameter == nil { index = digits }
            }
            // One space after a control word belongs to it.
            if index < bytes.count, bytes[index] == 0x20 { index += 1 }

            let opensGroup = atGroupStart
            atGroupStart = false
            guard var group = groups.last else { return nil }
            if opensGroup, group.kind != .fontTable, RTFConverter.textDestinations.contains(word) {
                group.kind = .document
            } else if opensGroup, group.kind != .other {
                if starred || RTFConverter.otherDestinations.contains(word) {
                    group.kind = .other
                } else if word == "fonttbl" {
                    group.kind = .fontTable
                }
            }
            // Raw data: its bytes are no RTF at all.
            if word == "bin", let count = parameter, count >= 0 {
                flushRun()
                guard count <= bytes.count - index else { return nil }
                output += bytes[start..<index + count]
                groups[groups.count - 1] = group
                return index + count
            }
            switch group.kind {
            case .other:
                break
            case .fontTable:
                if word == "f" { entry = parameter }
                if word == "fcharset", parameter == 2 {
                    entryIsSymbol = true
                    // Where the digit will stand in `output`.
                    symbolDigit = output.count + (digits - start)
                }
            case .document:
                if word == "u", let value = parameter {
                    groups[groups.count - 1] = group
                    // A value below zero is the same sixteen bits read as a signed number.
                    character(UInt32(truncatingIfNeeded: value) & 0xFFFF, raw: start..<index, isByte: false, isUnicode: true)
                    standInsToSkip = group.standIns
                    return index
                }
                flushRun()
                switch word {
                case "uc": group.standIns = min(max(0, parameter ?? 1), RTFConverter.mostStandIns)
                case "f": group.font = parameter
                case "plain": group.font = defaultFont
                case "deff":
                    defaultFont = parameter
                    if group.font == nil { group.font = parameter }
                default:
                    if RTFConverter.breaks.contains(word) {
                        endParagraph()
                    } else if let scalar = RTFConverter.characters[word] {
                        addToEveryText(scalar)
                    }
                }
            }
            groups[groups.count - 1] = group
            output += bytes[start..<index]
            return index
        }

        private mutating func symbol(_ byte: UInt8, raw: Range<Int>) {
            if byte == UInt8(ascii: "*"), atGroupStart {
                starred = true
                output += bytes[raw]
                return
            }
            switch byte {
            case UInt8(ascii: "\\"), UInt8(ascii: "{"), UInt8(ascii: "}"):
                character(UInt32(byte), raw: raw, isByte: false)
                return
            default:
                break
            }
            atGroupStart = false
            if groups.last?.kind == .document {
                // An optional hyphen is the code AD, which is a letter in TCVN3: some programs
                // write that code this way.
                if byte == UInt8(ascii: "-") { return character(0xAD, raw: raw, isByte: true) }
                flushRun()
                switch byte {
                case 0x0A, 0x0D: endParagraph()
                case UInt8(ascii: "~"): addToEveryText("\u{A0}")
                case UInt8(ascii: "_"): addToEveryText("\u{2011}")
                default: break
                }
            }
            output += bytes[raw]
        }

        // MARK: Text

        private mutating func character(_ code: UInt32, raw: Range<Int>, isByte: Bool, isUnicode: Bool = false) {
            atGroupStart = false
            switch groups.last?.kind {
            case .document?:
                if standInsToSkip > 0, !isUnicode, !units.isEmpty {
                    // The stand-in of the Unicode character before it: part of that character.
                    standInsToSkip -= 1
                    units[units.count - 1].raw = units[units.count - 1].raw.lowerBound..<raw.upperBound
                } else if isUnicode, code >= 0xDC00, code <= 0xDFFF, let last = units.last, !last.isByte,
                          last.code >= 0xD800, last.code <= 0xDBFF {
                    // The second half of a character outside the basic plane.
                    let joined = 0x10000 + (last.code - 0xD800) << 10 + (code - 0xDC00)
                    units[units.count - 1] = Unit(code: joined, raw: last.raw.lowerBound..<raw.upperBound, isByte: false)
                } else {
                    units.append(Unit(code: code, raw: raw, isByte: isByte))
                }
            case .fontTable?:
                if code == UInt32(UInt8(ascii: ";")), !isByte, raw.count == 1 {
                    flushFontName(terminated: true)
                } else {
                    name.append(UInt8(truncatingIfNeeded: code))
                    if let written = nameWritten {
                        if written.upperBound != output.count { nameIsSplit = true }
                        nameWritten = written.lowerBound..<output.count + raw.count
                    } else {
                        nameWritten = output.count..<output.count + raw.count
                    }
                    output += bytes[raw]
                }
            default:
                output += bytes[raw]
            }
        }

        private mutating func endParagraph() {
            paragraph += 1
            addToEveryText("\n")
        }

        private mutating func addToEveryText(_ scalar: Unicode.Scalar) {
            openPair = nil
            text.append(scalar)
            written.append(scalar)
            original.append(scalar)
        }

        /// Writes out the text gathered since the last control word, converted when the font or
        /// the fallback says which encoding it is in.
        private mutating func flushRun() {
            standInsToSkip = 0
            guard !units.isEmpty, let group = groups.last else { return }
            defer { units.removeAll(keepingCapacity: true) }

            var charset: VietCharset?
            var capitals = false
            var knownByFont = false
            if let font = group.font, let old = oldFonts[font] {
                charset = old.font.charset
                capitals = old.font.drawsCapitals
                knownByFont = true
                if usedOldFontNumbers.insert(font).inserted, !usedOldFonts.contains(old.name) { usedOldFonts.append(old.name) }
            } else if group.font.map({ symbolFonts.contains($0) }) != true {
                switch fallback {
                case .none: break
                case .everywhere(let named, let capitalFont):
                    charset = named
                    capitals = capitalFont && named == .tcvn3
                case .byParagraph(let readings):
                    if paragraph < readings.count, let reading = readings[paragraph], reading.isFontEncoding { charset = reading }
                }
            }
            let table = charset.flatMap { CodeTable.table(for: $0) }
            // Word keeps the characters of a symbol font at U+F020 to U+F0FF.
            func code(_ unit: Unit) -> UInt32 { unit.code >= 0xF020 && unit.code <= 0xF0FF ? unit.code - 0xF000 : unit.code }
            func cased(_ letter: UInt32) -> UInt32 {
                guard capitals else { return letter }
                if letter >= 0x61, letter <= 0x7A { return letter - 32 }
                return VietAlphabet.capital[letter] ?? letter
            }

            var index = 0
            // The second half of a letter whose first half ended the run before.
            if let open = openPair, let table, open.charset == charset, open.capitals == capitals, open.knownByFont == knownByFont {
                let found = table.letter(open.code, code(units[0]))
                if found.isPair {
                    let letter = cased(found.letter)
                    output.replaceSubrange(open.written, with: Self.written(letter, standIns: group.standIns, afterControl: true))
                    let half = Self.scalarValue(of: units[0])
                    if !text.isEmpty { text.removeLast() }
                    Self.append(letter, to: &text)
                    if knownByFont {
                        if !written.isEmpty { written.removeLast() }
                        Self.append(letter, to: &written)
                    } else {
                        Self.appendWritten(half, to: &written)
                    }
                    Self.append(half, to: &original)
                    if !open.counted { changed += 1 }
                    index = 1
                }
            }
            openPair = nil

            while index < units.count {
                let unit = units[index]
                let plain = Self.scalarValue(of: unit)
                let start = output.count
                var counted = false
                var width = 1
                if let table {
                    let found = table.letter(code(unit), index + 1 < units.count ? code(units[index + 1]) : nil)
                    let letter = cased(found.letter)
                    if found.isPair || letter != unit.code {
                        output += Self.written(letter, standIns: group.standIns, afterControl: bytes[unit.raw.lowerBound] == UInt8(ascii: "\\"))
                        Self.append(plain, to: &original)
                        if found.isPair { Self.append(Self.scalarValue(of: units[index + 1]), to: &original) }
                        Self.append(letter, to: &text)
                        if knownByFont {
                            Self.append(letter, to: &written)
                        } else {
                            Self.appendWritten(plain, to: &written)
                            if found.isPair { Self.appendWritten(Self.scalarValue(of: units[index + 1]), to: &written) }
                        }
                        changed += 1
                        counted = true
                        width = found.isPair ? 2 : 1
                    }
                }
                if !counted {
                    output += bytes[unit.raw]
                    Self.append(plain, to: &text)
                    Self.appendWritten(plain, to: &written)
                    Self.append(plain, to: &original)
                }
                index += width
                // The last character, when it can start a letter of two codes, may be finished by the run after.
                if index == units.count, width == 1, let table, let charset, code(unit) < 0x100, table.startsPair[Int(code(unit))] {
                    openPair = OpenPair(
                        code: code(unit), charset: charset, capitals: capitals, knownByFont: knownByFont,
                        written: start..<output.count, counted: counted)
                }
            }
        }

        /// One character as RTF: ASCII as itself, anything else as a Unicode value followed by as
        /// many stand-ins as the document asks for.
        ///
        /// - Parameter afterControl: The character takes the place of one that was written with a
        ///   backslash. A letter put there as itself could be read as part of the control word before it.
        private static func written(_ scalar: UInt32, standIns: Int, afterControl: Bool) -> [UInt8] {
            if scalar < 0x80 {
                if scalar == 0x5C || scalar == 0x7B || scalar == 0x7D { return [UInt8(ascii: "\\"), UInt8(scalar)] }
                let isPlain = (scalar | 0x20 >= 0x61 && scalar | 0x20 <= 0x7A) || (scalar >= 0x30 && scalar <= 0x39) || scalar == 0x20
                if afterControl, isPlain || scalar < 0x20 { return Array(("\\'" + (scalar < 0x10 ? "0" : "") + String(scalar, radix: 16)).utf8) }
                return [UInt8(scalar)]
            }
            let value = scalar > 0x7FFF && scalar <= 0xFFFF ? Int(scalar) - 0x10000 : Int(scalar)
            var bytes: [UInt8] = []
            if scalar > 0xFFFF {
                // Outside the basic plane: two halves, each with its stand-ins.
                let offset = scalar - 0x10000
                for half in [0xD800 + (offset >> 10), 0xDC00 + (offset & 0x3FF)] {
                    bytes += Array("\\u\(Int(half) - 0x10000)".utf8)
                    bytes += standIns == 0 ? [0x20] : [UInt8](repeating: UInt8(ascii: "?"), count: standIns)
                }
                return bytes
            }
            bytes += Array("\\u\(value)".utf8)
            bytes += standIns == 0 ? [0x20] : [UInt8](repeating: UInt8(ascii: "?"), count: standIns)
            return bytes
        }

        /// What a character of the document is in Unicode when nothing converts it.
        private static func scalarValue(of unit: Unit) -> UInt32 {
            unit.isByte && unit.code >= 0x80 && unit.code <= 0x9F ? RTFConverter.windows1252[Int(unit.code) - 0x80] : unit.code
        }

        private static func append(_ value: UInt32, to view: inout String.UnicodeScalarView) {
            if let scalar = Unicode.Scalar(value) { view.append(scalar) }
        }

        /// Onto the text the detector reads, where only the end of a paragraph ends a line: a
        /// character that would end a line by itself is a space there.
        private static func appendWritten(_ value: UInt32, to view: inout String.UnicodeScalarView) {
            append(TextLines.endsLine(value) ? 0x20 : value, to: &view)
        }

        // MARK: Font table

        /// Ends the name of a font table entry: remembers the font, and writes the name of the
        /// Unicode font over it when it is an old font.
        private mutating func flushFontName(terminated: Bool) {
            defer {
                name.removeAll(keepingCapacity: true)
                nameWritten = nil
                nameIsSplit = false
                entryIsSymbol = false
                symbolDigit = nil
            }
            let fontName = String(decoding: name, as: UTF8.self).trimmingCharacters(in: .whitespaces)
            // A name with something written between its letters is no name known here.
            if let entry, terminated, !nameIsSplit, let range = nameWritten, let old = LegacyFont.named(fontName) {
                oldFonts[entry] = (fontName, old)
                output.replaceSubrange(range, with: Array(old.replacement.utf8))
                // Declared as a font of symbols, the Unicode font would show plain letters as symbols.
                if let symbolDigit, symbolDigit < range.lowerBound, output[symbolDigit] == UInt8(ascii: "2") {
                    output[symbolDigit] = UInt8(ascii: "0")
                }
            } else if let entry, entryIsSymbol || RTFConverter.symbolFonts.contains(fontName.lowercased()) {
                symbolFonts.insert(entry)
            }
            if terminated { output.append(UInt8(ascii: ";")) }
        }

        private static func isLetter(_ byte: UInt8) -> Bool {
            (byte | 0x20) >= 0x61 && (byte | 0x20) <= 0x7A
        }

        private static func hexValue(_ byte: UInt8) -> UInt8? {
            switch byte {
            case 0x30...0x39: byte - 0x30
            case 0x41...0x46: byte - 0x41 + 10
            case 0x61...0x66: byte - 0x61 + 10
            default: nil
            }
        }
    }
}
