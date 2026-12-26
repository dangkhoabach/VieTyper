import Testing
@testable import VieTyperCore

@Suite struct TransformTests {
    @Test func marksComeOffEveryLetter() {
        for letter in ConvertTableTests.letters {
            let plain = TextTransforms.removingMarks(from: String(letter))
            #expect(plain.unicodeScalars.count == 1)
            #expect(plain.unicodeScalars.allSatisfy { $0.isASCII && $0.properties.isAlphabetic }, "\(letter)")
            #expect(plain.first?.isUppercase == Character(letter).isUppercase, "\(letter)")
        }
        #expect(TextTransforms.removingMarks(from: "Đường về quê, Ở ĐÂY") == "Duong ve que, O DAY")
        // Only the Vietnamese letters: ü, ñ and ç are not among them.
        #expect(TextTransforms.removingMarks(from: "für señor ça") == "für señor ça")
    }

    @Test func everyLetterHasItsCapital() {
        for letter in VietAlphabet.small {
            let capital = TextTransforms.applying(.capitals, to: String(letter))
            #expect(capital.unicodeScalars.map(\.value) == [VietAlphabet.capital[letter.value]!])
            #expect(TextTransforms.applying(.small, to: capital).unicodeScalars.map(\.value) == [letter.value])
        }
        #expect(VietAlphabet.small.count == 67)
        #expect(TextTransforms.applying(.capitals, to: "Tiếng Việt") == "TIẾNG VIỆT")
        #expect(TextTransforms.applying(.small, to: "TIẾNG VIỆT") == "tiếng việt")
        #expect(TextTransforms.applying(.asWritten, to: "TiẾng") == "TiẾng")
    }

    @Test func wordsStartWithACapital() {
        #expect(TextTransforms.applying(.words, to: "nguyễn thị quỳnh như") == "Nguyễn Thị Quỳnh Như")
        #expect(TextTransforms.applying(.words, to: "ĐƯỜNG 3 THÁNG 2, (xin chào)") == "Đường 3 Tháng 2, (Xin Chào)")
        // A letter after a hyphen, an apostrophe or a digit is left the way it was written.
        #expect(TextTransforms.applying(.words, to: "BÀ RỊA-VŨNG TÀU") == "Bà Rịa-Vũng Tàu")
        #expect(TextTransforms.applying(.words, to: "bà rịa-vũng tàu") == "Bà Rịa-vũng Tàu")
        #expect(TextTransforms.applying(.words, to: "phòng 3A, o'neil") == "Phòng 3A, O'neil")
    }

    @Test func sentencesStartWithACapital() {
        let shouted = "XIN CHÀO. BẠN KHOẺ KHÔNG? TÔI KHOẺ!\nhẹn gặp lại… ở đâu"
        #expect(TextTransforms.applying(.sentences, to: shouted) == "Xin chào. Bạn khoẻ không? Tôi khoẻ!\nHẹn gặp lại… Ở đâu")
        #expect(TextTransforms.applying(.sentences, to: "3 giờ chiều. đi thôi") == "3 giờ chiều. Đi thôi")
        #expect(TextTransforms.applying(.sentences, to: "“ờ,” anh nói. “đi.”") == "“Ờ,” anh nói. “Đi.”")
    }

    @Test func tonesMoveBetweenTheTwoStyles() {
        #expect(TextTransforms.placingTones(.classic, in: "Hoà bình, thuỷ thủ, khoẻ; HOÀ, Thuý.") == "Hòa bình, thủy thủ, khỏe; HÒA, Thúy.")
        #expect(TextTransforms.placingTones(.modern, in: "Hòa bình, thủy thủ, khỏe; HÒA, Thúy.") == "Hoà bình, thuỷ thủ, khoẻ; HOÀ, Thuý.")
        // With a letter after the two vowels there is only one place for the tone.
        let fixed = "hoàn thuyền quý già của người khuỷu ngoằn toán quả"
        #expect(TextTransforms.placingTones(.modern, in: fixed) == fixed)
        #expect(TextTransforms.placingTones(.classic, in: fixed) == fixed)
        // Words that are not Vietnamese stay as they are.
        let other = "naïve résumé hóax xoá1 où"
        #expect(TextTransforms.placingTones(.classic, in: other) == other.replacingOccurrences(of: "xoá", with: "xóa"))
        #expect(TextTransforms.placingTones(.modern, in: other) == other)
        #expect(TextTransforms.placingTones(.asWritten, in: "hoà hòa") == "hoà hòa")
    }

    /// Every syllable that ends in oa, oe or uy, with every tone, in both styles.
    @Test func everyOpenSyllableMovesItsTone() {
        var moved = 0
        for syllable in SyllableTable.standard.syllables.sorted() {
            // In "quy" the u belongs to the onset, so the y is the only vowel.
            guard let ending = ["oa", "oe", "uy"].first(where: { syllable.hasSuffix($0) }),
                  !syllable.hasPrefix("qu") || ending != "uy"
            else { continue }
            let onset = String(syllable.dropLast(2))
            let first = ending.first!, second = ending.last!
            for tone in 1...5 {
                // The classic style puts the tone on the first vowel (hòa), the modern one on the second (hoà).
                let classic = onset + String(Letter.toned[first]![tone]) + String(second)
                let modern = onset + String(first) + String(Letter.toned[second]![tone])
                #expect(TextTransforms.placingTones(.modern, in: classic) == modern, "\(classic)")
                #expect(TextTransforms.placingTones(.classic, in: modern) == classic, "\(modern)")
                moved += 1
            }
        }
        print("transforms: \(moved) syllables move their tone between the two styles")
        #expect(moved > 300)
        // The rest of the language does not move: the prose is the same after both.
        let prose = ProseTests.prose
        let classic = TextTransforms.placingTones(.classic, in: prose)
        #expect(TextTransforms.placingTones(.classic, in: TextTransforms.placingTones(.modern, in: prose)) == classic)
        let changed = zip(prose.split(separator: " "), classic.split(separator: " ")).filter { $0 != $1 }
        #expect(!changed.isEmpty)
        #expect(changed.allSatisfy { pair in ["oà", "oá", "oạ", "oả", "oã", "oè", "oé", "oẹ", "oẻ", "oẽ", "uỳ", "uý", "uỵ", "uỷ", "uỹ"].contains { pair.0.lowercased().contains($0) } })
    }
}
