import AppKit
import Foundation
import Testing
@testable import VieTyperCore

/// RTF documents: the text is converted, the formatting stays.
@Suite struct RichTextTests {
    /// A document the way a word processor writes it: a heading in a font of capitals, a body in
    /// an ABC font with bold and italic, a line in a VNI font, a line of English in Arial with
    /// signs that are letters in TCVN3, and a picture holding raw bytes that look like RTF.
    static let document: Data = {
        var bytes = Array(#"""
            {\rtf1\ansi\ansicpg1252\deff0{\fonttbl{\f0\froman\fcharset0 Times New Roman;}{\f1\fnil\fcharset0{\*\panose 02020603050405020304}.VnTime;}{\f2\fnil .VnTimeH;}{\f3\fswiss VNI-Helve;}{\f4\fswiss\fcharset0 Arial;}}
            {\colortbl;\red255\green0\blue0;}
            {\stylesheet{\s0 Normal;}}
            {\info{\title Th\'f6 m\'eai}}
            \pard\plain\f2\fs28\b C\'e9ng ho\'b5 x\'b7 h\'e9i\par
            \pard\plain\f1\fs24 K\'ddnh g\'f6i: {\b c\'b8c} {\i b\'b9n}, tr\'ad\'eang \'ae\'b9i h\'e4c.\par
            \f3 Tie\'e1ng Vie\'e4t, \'f1\'f6\'f4\'f8ng ve\'e0 que\'e2.\par
            \f4 \'a9 2026 Example Ltd. 30 \'d7 40 cm\par
            """#.utf8)
        bytes += Array(#"{\pict\wmetafile8\picw10\pich10 0100\bin4 "#.utf8) + [0x7D, 0x7B, 0x5C, 0x00] + Array("}}".utf8)
        return Data(bytes)
    }()

    static let documentText = """
        CỘNG HOÀ XÃ HỘI
        Kính gửi: các bạn, trường đại học.
        Tiếng Việt, đường về quê.
        © 2026 Example Ltd. 30 × 40 cm

        """

    static func controlWords(_ data: Data) -> [String] {
        let text = String(decoding: data.map { $0 < 0x80 ? $0 : 0x3F }, as: UTF8.self)
        return text.matches(of: /\\[a-z]+-?[0-9]*/).map { String($0.output) }
    }

    static func attributed(_ rtf: Data) -> NSAttributedString? {
        NSAttributedString(rtf: rtf, documentAttributes: nil)
    }

    static func rtf(_ string: NSAttributedString) -> Data {
        string.rtf(from: NSRange(location: 0, length: string.length), documentAttributes: [:])!
    }

    @Test func oldFontsBecomeUnicodeAndTheRestStays() throws {
        let result = try #require(RTFConverter.toUnicode(Self.document))
        #expect(result.text == Self.documentText)
        #expect(result.original.hasPrefix("Céng hoµ x· héi\nKÝnh göi: c¸c b¹n, tr\u{AD}êng ®¹i häc.\nTieáng Vieät, ñöôøng veà queâ.\n© 2026"))
        #expect(result.oldFonts == [".VnTimeH", ".VnTime", "VNI-Helve"])
        #expect(result.detection == nil)
        #expect(result.changed >= 20)

        // The font table names no old font any more.
        let output = String(decoding: result.rtf.map { $0 < 0x80 ? $0 : 0x3F }, as: UTF8.self)
        #expect(!output.contains(".Vn") && !output.contains("VNI-"))
        #expect(output.contains(#"{\f1\fnil\fcharset0{\*\panose 02020603050405020304}Times New Roman;}"#))
        #expect(output.contains(#"{\f2\fnil Times New Roman;}"#))
        #expect(output.contains(#"{\f3\fswiss Arial;}"#))
        // What is no text of the document is as it was: the title, the English line, the picture.
        #expect(output.contains(#"{\info{\title Th\'f6 m\'eai}}"#))
        #expect(output.contains(#"\f4 \'a9 2026 Example Ltd. 30 \'d7 40 cm\par"#))
        #expect(result.rtf.suffix(6) == Self.document.suffix(6))

        // Same groups, same control words, but for the Unicode characters that were written.
        #expect(result.rtf.filter { $0 == 0x7B }.count == Self.document.filter { $0 == 0x7B }.count)
        #expect(result.rtf.filter { $0 == 0x7D }.count == Self.document.filter { $0 == 0x7D }.count)
        let before = Self.controlWords(Self.document)
        let after = Self.controlWords(result.rtf).filter { $0.wholeMatch(of: /\\u-?[0-9]+/) == nil }
        #expect(before == after)
    }

    @Test func theSystemReadsTheResultWithItsFormatting() throws {
        let result = try #require(RTFConverter.toUnicode(Self.document))
        let read = try #require(Self.attributed(result.rtf))
        #expect(read.string.hasPrefix(Self.documentText))
        func traits(of word: String) throws -> NSFontTraitMask {
            let range = (read.string as NSString).range(of: word)
            let font = try #require(read.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont)
            return NSFontManager.shared.traits(of: font)
        }
        #expect(try traits(of: "CỘNG").contains(.boldFontMask))
        #expect(try traits(of: "các").contains(.boldFontMask))
        #expect(try traits(of: "bạn").contains(.italicFontMask))
        #expect(try !traits(of: "trường").contains(.boldFontMask))
        #expect(try !traits(of: "Kính").contains(.italicFontMask))
    }

    /// Once an application without the old fonts has opened a document, no font tells the
    /// encoding any more: the text itself has to, paragraph by paragraph.
    @Test(arguments: [VietCharset.tcvn3, .vniWindows])
    func aDocumentWithoutOldFontsIsReadByItsText(charset: VietCharset) throws {
        let english = "© 2026 Example Trading Ltd. All rights reserved."
        let letter = DetectorSamples.letter
        let old = Converter.convert(letter, from: .unicode, to: charset).text
        let string = NSMutableAttributedString(string: old + "\n" + english, attributes: [.font: NSFont(name: "Helvetica", size: 12)!])
        // The first word in bold. Formatting does not start between the two codes of a VNI letter.
        let firstWord = old.prefix { $0 != " " }.utf16.count
        string.addAttribute(.font, value: NSFont(name: "Helvetica-Bold", size: 12)!, range: NSRange(location: 0, length: firstWord))
        let result = try #require(RTFConverter.toUnicode(Self.rtf(string)))
        let expected = (charset == .tcvn3 ? ConversionTests.throughTCVN3(letter) : letter) + "\n" + english
        #expect(result.detection?.verdict == .fontEncoding(charset))
        #expect(result.oldFonts.isEmpty)
        #expect(result.text == expected)
        let read = try #require(Self.attributed(result.rtf))
        #expect(read.string == expected)
        let font = try #require(read.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
        #expect(NSFontManager.shared.traits(of: font).contains(.boldFontMask))
        let later = try #require(read.attribute(.font, at: 10, effectiveRange: nil) as? NSFont)
        #expect(!NSFontManager.shared.traits(of: later).contains(.boldFontMask))
    }

    @Test func aUnicodeDocumentComesBackByteForByte() throws {
        let string = NSAttributedString(string: DetectorSamples.notice, attributes: [.font: NSFont(name: "Helvetica", size: 12)!])
        let data = Self.rtf(string)
        let result = try #require(RTFConverter.toUnicode(data))
        #expect(result.rtf == data)
        #expect(result.changed == 0)
        #expect(result.detection?.verdict == .unicode)
        #expect(result.text == DetectorSamples.notice)
    }

    @Test func littleTextWaitsForTheEncodingToBeNamed() throws {
        let data = Self.rtf(NSAttributedString(string: "Mét cã", attributes: [.font: NSFont(name: "Helvetica", size: 12)!]))
        let unsure = try #require(RTFConverter.toUnicode(data))
        #expect(unsure.detection?.verdict == .unsure)
        #expect(unsure.rtf == data)
        let named = try #require(RTFConverter.toUnicode(data, source: .tcvn3))
        #expect(named.text == "Một có")
        #expect(Self.attributed(named.rtf)?.string == "Một có")
        let capitals = try #require(RTFConverter.toUnicode(data, source: .tcvn3, capitalFont: true))
        #expect(Self.attributed(capitals.rtf)?.string == "MỘT CÓ")
    }

    @Test func everyWayOfWritingACharacterIsRead() throws {
        // A byte, a Unicode value with one, two and no stand-ins, the symbol area Word uses for
        // some fonts, and the three characters RTF escapes.
        let source = #"{\rtf1\ansi{\fonttbl\f0\fnil .VnTime;}\f0 a\'b5 b\u181?c \uc2\u181??d \uc0\u181 e \u-3915 f a\{b\}c\\d}"#
        let result = try #require(RTFConverter.toUnicode(Data(source.utf8)))
        #expect(result.text == #"aà bàc àd àe àf a{b}c\d"#)
        #expect(Self.attributed(result.rtf)?.string == #"aà bàc àd àe àf a{b}c\d"#)
        // A character outside the basic plane, in a font that is not old, is not touched.
        let emoji = #"{\rtf1\ansi{\fonttbl\f0\fnil .VnTime;\f1\fnil Arial;}\f1 \u-10179?\u-8704? \f0 \'b5}"#
        let other = try #require(RTFConverter.toUnicode(Data(emoji.utf8)))
        #expect(other.text == "😀 à")
        #expect(String(decoding: other.rtf, as: UTF8.self).contains(#"\f1 \u-10179?\u-8704? \f0 \u224?"#))
    }

    @Test func aVNIPairIsReadAcrossItsTwoCodes() throws {
        let source = #"{\rtf1\ansi{\fonttbl\f0\fnil VNI-Times;}\f0 Vie\'e4t Nam, \'d1a\'f8 Na\'fcng, \'f1\'f6\'f4\'efc}"#
        let result = try #require(RTFConverter.toUnicode(Data(source.utf8)))
        #expect(result.text == "Việt Nam, Đà Nẵng, được")
        #expect(Self.attributed(result.rtf)?.string == "Việt Nam, Đà Nẵng, được")
    }

    @Test func whatIsNotSoundRTFIsRefused() {
        for broken in ["", "plain text", #"{\rtf1 never closed"#, #"{\rtf1 a\'4"#, #"{\rtf1 \bin999 x}"#, #"{\rtf1 a\"#] {
            #expect(RTFConverter.toUnicode(Data(broken.utf8)) == nil, "\(broken)")
        }
        // What follows the end of the document is copied and not read.
        let trailing = Data(#"{\rtf1\ansi{\fonttbl\f0 .VnTime;}\f0 \'b5}}{ \0"#.utf8)
        #expect(RTFConverter.toUnicode(trailing)?.text == "à")
    }

    /// Numbers no writer would put there must not stop the app.
    @Test func numbersOutOfRangeAreSurvived() {
        #expect(RTFConverter.toUnicode(Data(#"{\rtf1\bin9223372036854775807 }"#.utf8)) == nil)
        #expect(RTFConverter.toUnicode(Data(#"{\rtf1 \u-70000?}"#.utf8)) != nil)
        #expect(RTFConverter.toUnicode(Data(#"{\rtf1 \u99999999999?}"#.utf8)) != nil)
        let greedy = Data(#"{\rtf1{\fonttbl{\f0 .VnTime;}}\uc999999999999\f0 c\'b8c}"#.utf8)
        #expect((RTFConverter.toUnicode(greedy)?.rtf.count ?? 0) < 1_000)
    }

    /// A letter of two codes stays one letter when the file breaks its line between them, and
    /// when the formatting changes between them.
    @Test func aVNIPairIsJoinedAcrossALineOfTheFileAndAcrossFormatting() throws {
        for body in ["{\\f0 Vie\r\n\\'e4t Nam}", #"{\f0 Vie{\b \'e4t} Nam}"#, #"{\f0 Vie}{\f0\insrsid123 \'e4t Nam}"#] {
            let source = #"{\rtf1\ansi{\fonttbl{\f0 VNI-Times;}}"# + body + "}"
            let result = try #require(RTFConverter.toUnicode(Data(source.utf8)), "\(body)")
            #expect(result.text == "Việt Nam", "\(body)")
            #expect(Self.attributed(result.rtf)?.string == "Việt Nam", "\(body)")
            #expect(result.changed == 1, "\(body)")
            #expect(result.original == "Vieät Nam", "\(body)")
        }
        // A first half that is a letter by itself (ô is ơ) becomes the letter of the two codes.
        let single = #"{\rtf1\ansi{\fonttbl{\f0 VNI-Times;}}\f0 l\'f4{\b \'f9}n, l\'f4n}"#
        let joined = try #require(RTFConverter.toUnicode(Data(single.utf8)))
        #expect(joined.text == "lớn, lơn")
        #expect(Self.attributed(joined.rtf)?.string == "lớn, lơn")
        #expect(joined.changed == 2)
        // In a document that names no old font, read by its text, the two halves are joined too.
        let sentence = "Kính gửi các anh chị trong phòng, xin mời mọi người dự họp lúc tám giờ."
        let codes = Converter.convert(sentence, from: .unicode, to: .vniWindows).text.unicodeScalars
            .map { $0.value < 0x80 ? String($0) : "\\'" + String($0.value, radix: 16) }.joined()
        let plain = #"{\rtf1\ansi{\fonttbl{\f0 Arial;}}\f0 "# + codes + #" Vie{\b \'e4t} Nam\par}"#
        let read = try #require(RTFConverter.toUnicode(Data(plain.utf8)))
        #expect(read.text == sentence + " Việt Nam\n")
        // The stand-in of a Unicode value on the next line of the file is still its stand-in.
        let wrapped = "{\\rtf1\\ansi{\\fonttbl{\\f0 .VnTime;}}\\f0 n\\u225\r\n\\'e1m}"
        let result = try #require(RTFConverter.toUnicode(Data(wrapped.utf8)))
        #expect(result.text == Converter.convert("n\u{E1}m", from: .tcvn3, to: .unicode).text)
        #expect(result.changed == 1)
    }

    /// Text in a text box and in a comment is text of the document, in its fonts.
    @Test func textInsideDrawingsAndCommentsIsConvertedToo() throws {
        let source = #"{\rtf1\ansi{\fonttbl{\f0 Times;}{\f1 .VnTime;}}\f1 c\'b8c\par{\shp{\*\shpinst{\shptxt \pard\plain\f1 b\'b9n\par}}}{\*\annotation \f1 b\'b9n}}"#
        let result = try #require(RTFConverter.toUnicode(Data(source.utf8)))
        #expect(result.text == "các\nbạn\nbạn")
        #expect(!String(decoding: result.rtf, as: UTF8.self).contains(#"\'b9"#))
    }

    /// A converted letter that is plain ASCII must not run into the control word before it.
    @Test func anASCIILetterAfterAControlWordStaysApart() throws {
        let source = #"{\rtf1\ansi{\fonttbl{\f1\fcharset2 .VnTimeH;}}\f1\b\u-3999?b xyz\par}"#
        let result = try #require(RTFConverter.toUnicode(Data(source.utf8)))
        #expect(result.text == "AB XYZ\n")
        #expect(String(decoding: result.rtf, as: UTF8.self).contains(#"\b\'41B XYZ"#))
        #expect(Self.attributed(result.rtf)?.string == "AB XYZ\n")
    }

    /// A bullet in a symbol font is a picture, whatever encoding the text beside it is read in.
    @Test func symbolFontsAreNeverReadAsText() throws {
        let source = #"{\rtf1\ansi{\fonttbl{\f0 Times;}{\f3\fnil\fcharset2 Symbol;}{\f4 Wingdings;}}{\listtext\f3 \'b7\tab}{\f4 \'a8} \f0 c\'b8c b\'b9n\par}"#
        let result = try #require(RTFConverter.toUnicode(Data(source.utf8), source: .tcvn3))
        let rtf = String(decoding: result.rtf, as: UTF8.self)
        #expect(rtf.contains(#"{\listtext\f3 \'b7\tab}{\f4 \'a8}"#))
        #expect(result.text.hasSuffix("các bạn\n"))
    }

    /// Some programs write the code AD, ư in TCVN3, as an optional hyphen.
    @Test func anOptionalHyphenIsTheLetterItStandsForInTCVN3() throws {
        let source = #"{\rtf1\ansi{\fonttbl{\f1 .VnTime;}{\f2 Arial;}}\f1 tr\-\'eang \f2 co\-operate}"#
        let result = try #require(RTFConverter.toUnicode(Data(source.utf8)))
        #expect(result.text == "trường co\u{AD}operate")
        #expect(String(decoding: result.rtf, as: UTF8.self).hasSuffix(#"\f2 co\-operate}"#))
    }

    /// A line end written as a character does not shift which paragraph is read how.
    @Test func aLineEndInsideAParagraphDoesNotShiftTheReadings() throws {
        let sentence = "Kính gửi các anh chị trong phòng, xin mời mọi người dự họp lúc tám giờ."
        let old = Converter.convert(sentence, from: .unicode, to: .tcvn3).text.unicodeScalars
            .map { $0.value < 0x80 ? String($0) : "\\'" + String($0.value, radix: 16) }.joined()
        let source = #"{\rtf1\ansi{\fonttbl{\f0 Arial;}}\f0 A line of English text to begin with\'0d\par "# + old
            + #"\par Copyright \'a9 Example Company Limited\par}"#
        let result = try #require(RTFConverter.toUnicode(Data(source.utf8)))
        #expect(result.text.contains(sentence))
        #expect(result.text.hasSuffix("Copyright © Example Company Limited\n"))
    }

    /// The font table of a document without old fonts comes back as it went in, whatever
    /// stands inside the entries.
    @Test func theFontTableKeepsItsOrder() throws {
        for table in [
            #"{\f0\fnil Arial{\*\falt Helvetica};}"#,
            #"{\f2\fnil \u65325\'82\'6c\u65331\'82\'72;}"#,
            "{\\f0 Times New\r\n Roman;}{\\f1\\fcharset0 Arial;}",
        ] {
            let source = Data(("{\\rtf1\\ansi{\\fonttbl" + table + "}\\f0 abc}").utf8)
            #expect(RTFConverter.toUnicode(source)?.rtf == source, "\(table)")
        }
        // An old font is renamed where its name stands; what follows the name stays.
        let old = #"{\rtf1\ansi{\fonttbl{\f1\fnil .VnTime{\*\falt Times};}}\f1 \'b5}"#
        let result = try #require(RTFConverter.toUnicode(Data(old.utf8)))
        #expect(String(decoding: result.rtf, as: UTF8.self) == #"{\rtf1\ansi{\fonttbl{\f1\fnil Times New Roman{\*\falt Times};}}\f1 \u224?}"#)
    }

    @Test func oldFontsAreToldByTheirNames() {
        #expect(LegacyFont.named(".VnTime") == LegacyFont(charset: .tcvn3, drawsCapitals: false, replacement: "Times New Roman"))
        #expect(LegacyFont.named(".VnTimeH") == LegacyFont(charset: .tcvn3, drawsCapitals: true, replacement: "Times New Roman"))
        #expect(LegacyFont.named(".VnArial") == LegacyFont(charset: .tcvn3, drawsCapitals: false, replacement: "Arial"))
        #expect(LegacyFont.named(".VnArialH")?.drawsCapitals == true)
        #expect(LegacyFont.named("VNI-Times") == LegacyFont(charset: .vniWindows, drawsCapitals: false, replacement: "Times New Roman"))
        #expect(LegacyFont.named("VNI-Helve")?.replacement == "Arial")
        #expect(LegacyFont.named("vni-times")?.charset == .vniWindows)
        for name in ["Times New Roman", "Arial", "Helvetica", "VNtimes", "Vnarial", ""] {
            #expect(LegacyFont.named(name) == nil, "\(name)")
        }
    }
}
