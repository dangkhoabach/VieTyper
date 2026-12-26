import Foundation
import Testing
@testable import VieTyperCore

/// The code tables, letter by letter.
@Suite struct ConvertTableTests {
    /// The 134 letters, small and capital.
    static let letters: [Unicode.Scalar] = VietAlphabet.small + VietAlphabet.small.map {
        Unicode.Scalar(VietAlphabet.capital[$0.value]!)!
    }

    /// Strings are compared code by code here: Swift calls "á" and "a" with a combining acute equal.
    static func codes(_ text: String) -> [UInt32] { text.unicodeScalars.map(\.value) }

    @Test func thereAreOneHundredThirtyFourLetters() {
        #expect(Set(Self.letters).count == 134)
        #expect(Self.letters.allSatisfy { !$0.isASCII })
        #expect(VietAlphabet.lowered.count == 67)
    }

    @Test func tcvn3HasSeventyFourCodes() {
        let table = CodeTable.tcvn3
        #expect(table.codes.count == 74)
        #expect(table.pairs.isEmpty)
        #expect(table.single.filter { $0 != 0 }.count == 74)
        // The 67 small letters and Ă Â Ê Ô Ơ Ư Đ; every code is above the C1 control codes.
        #expect(VietAlphabet.small.allSatisfy { table.codes[$0.value] != nil })
        #expect(Set("ĂÂÊÔƠƯĐ".unicodeScalars.map(\.value)).isSubset(of: Set(table.codes.keys)))
        #expect(table.codes.values.allSatisfy { $0 >= 0xA1 && $0 <= 0xFE })
        // ư is the soft hyphen of Latin-1.
        #expect(table.codes[0x01B0] == 0xAD)
    }

    @Test func vniHasEighteenSingleAndOneHundredSixteenDoubleCodes() {
        let table = CodeTable.vniWindows
        #expect(table.codes.count == 134)
        #expect(table.single.filter { $0 != 0 }.count == 18)
        #expect(table.pairs.count == 116)
        let single = String(String.UnicodeScalarView(table.single.filter { $0 != 0 }.compactMap(Unicode.Scalar.init)))
        #expect(Set(single) == Set("ÌÍìíĐđĨĩƠơƯưỈỉỊịỴỵ"))
        // Seventeen codes mark small letters, seventeen others mark capitals.
        var smallMarks = Set<UInt16>()
        var capitalMarks = Set<UInt16>()
        for (pair, letter) in table.pairs {
            if VietAlphabet.capital[letter] != nil {
                smallMarks.insert(pair & 0xFF)
            } else {
                capitalMarks.insert(pair & 0xFF)
            }
        }
        #expect(smallMarks.count == 17)
        #expect(capitalMarks.count == 17)
        #expect(smallMarks.isDisjoint(with: capitalMarks))
        #expect(capitalMarks == Set(smallMarks.map { $0 - 0x20 }))
        // A pair starts with an ASCII vowel or with the code of ơ or ư.
        let starts = table.startsPair.indices.filter { table.startsPair[$0] }.map { UInt8($0) }
        #expect(Set(starts) == Set("aeouyAEOUY".utf8).union([0xF4, 0xD4, 0xF6, 0xD6]))
    }

    @Test(arguments: [VietCharset.unicodeCombining, .vniWindows])
    func everyLetterSurvivesTheCharsetAndBack(charset: VietCharset) {
        for letter in Self.letters {
            let written = Converter.encode(String(letter), to: charset)
            #expect(written.capitalsWithoutCode == 0)
            let read = Converter.decode(written.text, from: charset)
            #expect(Self.codes(read.text) == [letter.value], "\(letter) in \(charset)")
        }
    }

    @Test func everyLetterSurvivesTCVN3AsFarAsItHasACode() {
        var withoutCode = 0
        for letter in Self.letters {
            let written = Converter.encode(String(letter), to: .tcvn3)
            #expect(written.text.unicodeScalars.count == 1)
            #expect(written.text.unicodeScalars.allSatisfy { $0.value >= 0xA1 && $0.value <= 0xFE })
            let read = Converter.decode(written.text, from: .tcvn3)
            if written.capitalsWithoutCode == 0 {
                #expect(Self.codes(read.text) == [letter.value], "\(letter)")
            } else {
                // A capital with a tone comes back small, and as itself from a font of capitals.
                withoutCode += 1
                #expect(Self.codes(read.text) == [VietAlphabet.lowered[letter.value]!], "\(letter)")
                let capitals = Converter.decode(written.text, from: .tcvn3, capitalFont: true)
                #expect(Self.codes(capitals.text) == [letter.value], "\(letter)")
            }
        }
        #expect(withoutCode == 60)
    }

    @Test func combiningUnicodeIsALetterAndOneToneMark() {
        var toned = 0
        for letter in Self.letters {
            let written = Self.codes(Converter.encode(String(letter), to: .unicodeCombining).text)
            // What Unicode itself makes of the result is the letter again.
            let joined = String(String.UnicodeScalarView(written.compactMap(Unicode.Scalar.init)))
            #expect(Self.codes(joined.precomposedStringWithCanonicalMapping) == [letter.value], "\(letter)")
            if written.count == 2 {
                toned += 1
                #expect(written[0] <= 0x01B0)
                #expect([0x0300, 0x0301, 0x0303, 0x0309, 0x0323].contains(written[1]))
            } else {
                #expect(written == [letter.value])
            }
            // Fully decomposed text, marks in the order Unicode puts them, reads back as well.
            let apart = String(letter).decomposedStringWithCanonicalMapping
            #expect(Self.codes(Converter.decode(apart, from: .unicode).text) == [letter.value], "\(letter)")
        }
        #expect(toned == 120)
    }

    /// The converter of the system knows TCVN 5712 as its variant VN1, which shares the codes of
    /// 74 letters with VN3, and Windows-1258.
    @Test func tablesAgreeWithSystemIconvWhereItKnowsThem() throws {
        for letter in Self.letters {
            let ours = Converter.encode(String(letter), to: .tcvn3)
            if ours.capitalsWithoutCode == 0 {
                let theirs = try Self.iconv(Data(String(letter).utf8), from: "UTF-8", to: "TCVN5712-1")
                #expect(Array(theirs).map(UInt32.init) == Self.codes(ours.text), "\(letter)")
            }
            let windows = try Self.iconv(Data(String(letter).utf8), from: "UTF-8", to: "CP1258")
            let back = String(decoding: try Self.iconv(windows, from: "CP1258", to: "UTF-8"), as: UTF8.self)
            #expect(Self.codes(Converter.decode(back, from: .unicodeCombining).text) == [letter.value], "\(letter)")
        }
    }

    static func iconv(_ input: Data, from: String, to: String) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/iconv")
        process.arguments = ["-f", from, "-t", to]
        let stdin = Pipe()
        let stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        try process.run()
        stdin.fileHandleForWriting.write(input)
        try stdin.fileHandleForWriting.close()
        let output = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return output
    }
}
