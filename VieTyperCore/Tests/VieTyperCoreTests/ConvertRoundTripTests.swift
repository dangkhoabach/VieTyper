import Foundation
import Testing
@testable import VieTyperCore

/// Whole text through each encoding and back.
@Suite struct ConvertRoundTripTests {
    static let prose = ProseTests.prose

    @Test(arguments: [VietCharset.unicode, .unicodeCombining, .vniWindows])
    func proseSurvivesEachCharsetAndBack(charset: VietCharset) {
        let written = Converter.convert(Self.prose, from: .unicode, to: charset)
        #expect(written.capitalsWithoutCode == 0)
        if charset != .unicode {
            #expect(written.changed > 300)
            #expect(!written.text.utf8.elementsEqual(Self.prose.utf8))
        }
        let read = Converter.convert(written.text, from: charset, to: .unicode)
        #expect(read.text.utf8.elementsEqual(Self.prose.utf8))
    }

    @Test func proseSurvivesTCVN3ButForCapitalsWithATone() {
        let written = Converter.convert(Self.prose, from: .unicode, to: .tcvn3)
        // Every character of TCVN3 text is in Latin-1, but for punctuation that never was.
        #expect(written.text.unicodeScalars.allSatisfy { $0.value < 0x100 || !$0.properties.isAlphabetic })
        let capitals = Self.prose.unicodeScalars.filter {
            VietAlphabet.lowered[$0.value] != nil && CodeTable.tcvn3.codes[$0.value] == nil
        }
        #expect(!capitals.isEmpty)
        #expect(written.capitalsWithoutCode == capitals.count)
        var expected = String.UnicodeScalarView()
        for scalar in Self.prose.unicodeScalars {
            let small = CodeTable.tcvn3.codes[scalar.value] == nil ? VietAlphabet.lowered[scalar.value] : nil
            expected.append(small.flatMap(Unicode.Scalar.init) ?? scalar)
        }
        let read = Converter.convert(written.text, from: .tcvn3, to: .unicode)
        #expect(read.text.utf8.elementsEqual(String(expected).utf8))
    }

    @Test func oneOldEncodingTurnsIntoTheOther() {
        let sentence = "Đường về quê xa lắm, nhưng lòng người vẫn nhớ."
        let tcvn3 = Converter.convert(sentence, from: .unicode, to: .tcvn3).text
        let vni = Converter.convert(tcvn3, from: .tcvn3, to: .vniWindows)
        #expect(vni.text == Converter.convert(sentence, from: .unicode, to: .vniWindows).text)
        #expect(Converter.convert(vni.text, from: .vniWindows, to: .tcvn3).text.utf8.elementsEqual(tcvn3.utf8))
    }

    @Test func knownWordsReadAsExpected() {
        #expect(Converter.convert("TiÕng ViÖt", from: .tcvn3, to: .unicode).text == "Tiếng Việt")
        #expect(Converter.convert("§­êng", from: .tcvn3, to: .unicode).text == "Đường")
        #expect(Converter.convert("Tieáng Vieät", from: .vniWindows, to: .unicode).text == "Tiếng Việt")
        #expect(Converter.convert("Ñöôøng", from: .vniWindows, to: .unicode).text == "Đường")
        #expect(Converter.convert("VIEÄT NAM", from: .vniWindows, to: .unicode).text == "VIỆT NAM")
    }

    @Test func capitalFontTextBecomesCapitals() {
        let read = Converter.convert("Céng hoµ x· héi chñ nghÜa", from: .tcvn3, to: .unicode, capitalFont: true)
        #expect(read.text == "CỘNG HOÀ XÃ HỘI CHỦ NGHĨA")
        #expect(Converter.convert("Céng hoµ", from: .tcvn3, to: .unicode).text == "Cộng hoà")
    }

    @Test func whatIsNotVietnameseIsUntouched() {
        let other = "Ω 漢字 😀 ĉ ő ł — “quoted” 1 + 1 = 2\r\n\ttab"
        for charset in VietCharset.allCases {
            #expect(Converter.encode(other, to: charset).text.utf8.elementsEqual(other.utf8))
            #expect(Converter.decode(other, from: charset).text.utf8.elementsEqual(other.utf8))
            #expect(Converter.convert(other, from: charset, to: .unicode).changed == 0)
        }
        // A combining mark on a letter that is not a Vietnamese vowel stays where it is.
        let marked = "n\u{0303} s\u{0301} a\u{0308}"
        #expect(Converter.decode(marked, from: .unicode).text.utf8.elementsEqual(marked.utf8))
        // In VNI a mark code only counts after a vowel it can sit on.
        #expect(Converter.convert("søù ûi yû", from: .vniWindows, to: .unicode).text == "søù ûi yû".replacingOccurrences(of: "yû", with: "ỷ"))
    }

    @Test func filesAreReadByTheirBytes() {
        let sentence = "Tiếng Việt “có dấu”"
        #expect(ByteReader.text(of: Data(sentence.utf8)) == sentence)
        #expect(ByteReader.text(of: Data([0xEF, 0xBB, 0xBF] + Array(sentence.utf8))) == sentence)
        #expect(ByteReader.text(of: sentence.data(using: .utf16)!) == sentence)
        // "Tiếng Việt" as TCVN3 bytes, between the curly quotes of Windows-1252.
        let bytes: [UInt8] = [0x93, 0x54, 0x69, 0xD5, 0x6E, 0x67, 0x20, 0x56, 0x69, 0xD6, 0x74, 0x94]
        let text = ByteReader.text(of: Data(bytes))
        #expect(Converter.convert(text, from: .tcvn3, to: .unicode).text == "“Tiếng Việt”")
        // Every byte gives one character, the five Windows-1252 leaves undefined included.
        #expect(ByteReader.text(of: Data((0x80...0xFF).map(UInt8.init))).unicodeScalars.count == 128)
    }
}
