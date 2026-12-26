import Testing
@testable import VieTyperCore

/// Whole requests: finding the encoding, line by line where the text is mixed, and the changes.
@Suite struct ConversionTests {
    /// What comes back from TCVN3: a capital with a tone has no code there and returns small.
    static func throughTCVN3(_ text: String) -> String {
        Converter.convert(Converter.convert(text, from: .unicode, to: .tcvn3).text, from: .tcvn3, to: .unicode).text
    }

    @Test(arguments: [VietCharset.tcvn3, .vniWindows, .unicodeCombining])
    func theEncodingIsFoundAndRead(charset: VietCharset) {
        for text in DetectorSamples.vietnamese {
            let written = Converter.convert(text, from: .unicode, to: charset).text
            let outcome = Conversion.run(written, ConvertRequest())
            let expected = charset == .tcvn3 ? Self.throughTCVN3(text) : text
            #expect(outcome.text.utf8.elementsEqual(expected.utf8))
            #expect(outcome.source == (charset == .unicodeCombining ? .unicode : charset))
            #expect(outcome.keptLines.isEmpty)
            if charset.isFontEncoding {
                #expect(outcome.detection?.verdict == .fontEncoding(charset))
                #expect(outcome.changed > 100)
            }
        }
    }

    @Test func foreignLinesAreNeverChanged() {
        for line in DetectorSamples.foreignLines {
            let outcome = Conversion.run(line, ConvertRequest())
            #expect(outcome.text.utf8.elementsEqual(line.utf8), "\(line)")
            #expect(outcome.changed == 0)
        }
        let all = DetectorSamples.foreignLines.joined(separator: "\n")
        #expect(Conversion.run(all, ConvertRequest()).text.utf8.elementsEqual(all.utf8))
    }

    @Test func littleTextIsNotGuessed() {
        // "Mét" is a word as it stands, and "Một" in TCVN3.
        for text in ["Mét", "Mét cã", "30 × 40", "c¸c b¹n"] {
            let outcome = Conversion.run(text, ConvertRequest())
            #expect(outcome.detection?.verdict == .unsure, "\(text)")
            #expect(outcome.detection?.candidates.contains(.tcvn3) == true, "\(text)")
            #expect(outcome.source == nil)
            #expect(outcome.text == text)
        }
        // Named, the same text is read without asking.
        #expect(Conversion.run("Mét cã", ConvertRequest(source: .tcvn3)).text == "Một có")
        #expect(Conversion.run("30 × 40", ConvertRequest(source: .tcvn3)).text == "30 ì 40")
    }

    /// A paragraph in a font encoding with an English line beside it: the English line, signs
    /// and all, comes out exactly as it went in.
    @Test(arguments: [VietCharset.tcvn3, .vniWindows])
    func mixedTextIsJudgedLineByLine(charset: VietCharset) {
        let sentences = DetectorTests.windows(of: 12)
        let english = DetectorSamples.englishWithSigns.split(separator: "\n").map(String.init)
        var cases = 0
        for index in 0..<100 {
            let sentence = sentences[index * 7 % sentences.count]
            let line = english[index % english.count]
            let written = Converter.convert(sentence, from: .unicode, to: charset).text
            let englishFirst = index.isMultiple(of: 2)
            let text = englishFirst ? line + "\n" + written : written + "\r\n" + line
            let outcome = Conversion.run(text, ConvertRequest())
            let read = charset == .tcvn3 ? Self.throughTCVN3(sentence) : sentence
            let expected = englishFirst ? line + "\n" + read : read + "\r\n" + line
            #expect(outcome.text.utf8.elementsEqual(expected.utf8), "\(text)")
            #expect(outcome.source == charset)
            #expect(outcome.keptLines.isEmpty || outcome.keptLines == [englishFirst ? 0 : 1])
            cases += 1
        }
        #expect(cases == 100)
    }

    @Test func aLineThatIsNotVietnameseIsKeptAndReported() {
        let paragraph = Converter.convert(DetectorSamples.letter, from: .unicode, to: .tcvn3).text
        let text = paragraph + "\n© 2026 Example Trading Ltd. All rights reserved.\nSize: 30 × 40 cm, weight 1.2 kg\n"
        let outcome = Conversion.run(text, ConvertRequest())
        let lines = outcome.text.split(separator: "\n", omittingEmptySubsequences: false)
        let count = DetectorSamples.letter.split(separator: "\n", omittingEmptySubsequences: false).count
        #expect(outcome.keptLines == [count, count + 1])
        #expect(lines[count] == "© 2026 Example Trading Ltd. All rights reserved.")
        #expect(lines[count + 1] == "Size: 30 × 40 cm, weight 1.2 kg")
        #expect(outcome.convertedLines >= count - 1)
        // Named, every line is read in the encoding.
        let forced = Conversion.run(text, ConvertRequest(source: .tcvn3))
        #expect(forced.text.contains("â 2026"))
        #expect(forced.keptLines.isEmpty)
    }

    @Test func oldLinesInAUnicodeTextAreConverted() {
        let old = "Kính gửi các anh chị trong phòng, xin mời mọi người dự họp lúc tám giờ sáng mai."
        for charset in [VietCharset.tcvn3, .vniWindows] {
            let written = Converter.convert(old, from: .unicode, to: charset).text
            let text = DetectorSamples.notice + "\n" + written + "\n" + "Trân trọng cảm ơn."
            let outcome = Conversion.run(text, ConvertRequest())
            #expect(outcome.detection?.verdict == .unicode)
            #expect(outcome.source == charset)
            #expect(outcome.convertedLines == 1)
            #expect(outcome.text == DetectorSamples.notice + "\n" + old + "\n" + "Trân trọng cảm ơn.")
        }
    }

    @Test func theChangesOfTheRequestApply() {
        let tcvn3 = Converter.convert("Hoà bình và thuỷ thủ đều khoẻ mạnh, đường về quê xa lắm.", from: .unicode, to: .tcvn3).text
        func run(_ request: ConvertRequest) -> String { Conversion.run(tcvn3, request).text }
        #expect(run(ConvertRequest()) == "Hoà bình và thuỷ thủ đều khoẻ mạnh, đường về quê xa lắm.")
        #expect(run(ConvertRequest(tonePlacement: .classic)) == "Hòa bình và thủy thủ đều khỏe mạnh, đường về quê xa lắm.")
        #expect(run(ConvertRequest(removesMarks: true)) == "Hoa binh va thuy thu deu khoe manh, duong ve que xa lam.")
        #expect(run(ConvertRequest(letterCase: .capitals)) == "HOÀ BÌNH VÀ THUỶ THỦ ĐỀU KHOẺ MẠNH, ĐƯỜNG VỀ QUÊ XA LẮM.")
        #expect(run(ConvertRequest(letterCase: .words)) == "Hoà Bình Và Thuỷ Thủ Đều Khoẻ Mạnh, Đường Về Quê Xa Lắm.")
        #expect(run(ConvertRequest(target: .vniWindows)) == "Hoaø bình vaø thuyû thuû ñeàu khoeû maïnh, ñöôøng veà queâ xa laém.")
        #expect(run(ConvertRequest(target: .tcvn3)).utf8.elementsEqual(tcvn3.utf8))
    }

    @Test func capitalsWithoutACodeAreCounted() {
        let outcome = Conversion.run("HOÀ BÌNH, ĐỘC LẬP", ConvertRequest(source: .unicode, target: .tcvn3))
        // À, Ì, Ộ and Ậ have no code; Đ has one.
        #expect(outcome.capitalsWithoutCode == 4)
        #expect(Conversion.run(outcome.text, ConvertRequest(source: .tcvn3, capitalFont: true)).text == "HOÀ BÌNH, ĐỘC LẬP")
        #expect(Conversion.run("HOÀ BÌNH", ConvertRequest(source: .unicode, target: .vniWindows)).capitalsWithoutCode == 0)
    }

    @Test func aSelectionIsConvertedWithoutAsking() {
        let sentence = "Kính gửi các anh chị trong phòng, xin mời mọi người dự họp."
        let old = Converter.convert(sentence, from: .unicode, to: .tcvn3).text
        #expect(Conversion.toUnicode(old)?.text == sentence)
        #expect(Conversion.toUnicode(old, shortSource: .vniWindows)?.text == sentence)
        // Nothing to change, or no telling: no answer.
        #expect(Conversion.toUnicode(sentence) == nil)
        #expect(Conversion.toUnicode("plain words") == nil)
        #expect(Conversion.toUnicode("") == nil)
        #expect(Conversion.toUnicode("c¸c b¹n") == nil)
        // Little text is read in the encoding the user set for it, when all of it reads there.
        #expect(Conversion.toUnicode("c¸c b¹n", shortSource: .tcvn3)?.text == "các bạn")
        #expect(Conversion.toUnicode("Mét b¹n", shortSource: .tcvn3)?.text == "Một bạn")
        // Words that are Vietnamese as they stand, or a lone sign, are not read again: they may
        // be Unicode, and a second reading would spoil them.
        #expect(Conversion.toUnicode("Mét", shortSource: .tcvn3) == nil)
        #expect(Conversion.toUnicode("Mét cã", shortSource: .tcvn3) == nil)
        #expect(Conversion.toUnicode("ë", shortSource: .tcvn3) == nil)
        for unicode in ["Tôi có tô mì to. Bà là cô.", "Hôm qua tôi mua tôm hùm", "5 × 3", "© 2024", "nó só dó pó"] {
            #expect(Conversion.toUnicode(unicode, shortSource: .tcvn3) == nil, "\(unicode)")
            #expect(Conversion.toUnicode(unicode, shortSource: .vniWindows) == nil, "\(unicode)")
        }
        // Pressed twice, the second press changes nothing.
        let once = Conversion.toUnicode("t«i ®· cã", shortSource: .tcvn3)?.text
        #expect(once == "tôi đã có")
        #expect(once.flatMap { Conversion.toUnicode($0, shortSource: .tcvn3) } == nil)
        #expect(Conversion.toUnicode("c¸c b¹n", shortSource: .vniWindows) == nil)
        #expect(Conversion.toUnicode("c¸c café", shortSource: .tcvn3) == nil)
        #expect(Conversion.toUnicode("caùc baïn", shortSource: .vniWindows)?.text == "các bạn")
        #expect(Conversion.toUnicode("Tiếng Việt", shortSource: .tcvn3) == nil)
    }

    @Test func textWithNothingToConvertComesBackAsItIs() {
        for text in ["", "plain ASCII, nothing else", "Tiếng Việt đã là Unicode.\n", "\n\n", "漢字 😀"] {
            let outcome = Conversion.run(text, ConvertRequest())
            #expect(outcome.text.utf8.elementsEqual(text.utf8))
            #expect(outcome.source == .unicode)
            #expect(outcome.changed == 0)
        }
    }

    /// English with a sign fixed to plain letters: µm reads as a syllable in TCVN3, and so does n×n.
    @Test func signsFixedToLettersDoNotMakeAFontEncoding() {
        for text in [
            "Thickness 10 µm, 20 µm, 30 µm and 40 µm.",
            "The filter pore size was 0.2 µm. Sections of 5 µm were cut. Beads of 10 µm and 20 µm were used.",
            "Sizes:\n5 µm\n10 µm\n20 µm\n50 µm\n",
            "An n×n matrix, an m×n matrix, an n×m matrix and an m×m matrix.",
            "5 µm, 10 µm, 20 µm, 50 µm © 2024 Example Ltd.\nAll rights reserved.",
        ] {
            #expect(Conversion.toUnicode(text) == nil, "\(text)")
            #expect(Conversion.run(text, ConvertRequest()).text == text, "\(text)")
        }
        // Vietnamese whose marked letters all have codes that are signs is still told.
        let old = "c¸c b¹n ®ang ¨n c¬m, c¶ nhµ ®· ¨n"
        #expect(Conversion.toUnicode(old)?.text == "các bạn đang ăn cơm, cả nhà đã ăn")
        // Among lines in TCVN3, a line of English with such a word is left as it is.
        let sentence = "Kính gửi các anh chị trong phòng, xin mời mọi người dự họp."
        let mixed = Converter.convert(sentence, from: .unicode, to: .tcvn3).text + "\nThickness 10 µm and width 20 µm\n"
        let outcome = Conversion.run(mixed, ConvertRequest())
        #expect(outcome.text == sentence + "\nThickness 10 µm and width 20 µm\n")
        #expect(outcome.keptLines == [1])
    }

    /// Text taken out of other programs ends its lines in other ways than a line feed.
    @Test(arguments: ["\n", "\r\n", "\r", "\u{2028}", "\u{2029}", "\u{0B}", "\u{0C}"])
    func everyKindOfLineEndPartsTheLines(ending: String) {
        let sentence = "Kính gửi các anh chị trong phòng, xin mời mọi người dự họp."
        let english = "Copyright © 2024 Example Company Limited, size 30 × 40 cm"
        let text = Converter.convert(sentence, from: .unicode, to: .tcvn3).text + ending + english + ending + "c¶m ¬n c¸c b¹n"
        let outcome = Conversion.run(text, ConvertRequest())
        #expect(outcome.text.utf8.elementsEqual((sentence + ending + english + ending + "cảm ơn các bạn").utf8))
        #expect(outcome.keptLines == [1])
        #expect(outcome.convertedLines == 2)
    }

    @Test func signsThatAFontEncodingReadsAsLettersAreCounted() {
        #expect(Converter.convert("Giá 30 × 40", from: .unicode, to: .tcvn3).signsReadAsLetters == 1)
        #expect(Converter.convert("một cách naïve", from: .unicode, to: .vniWindows).signsReadAsLetters == 1)
        #expect(Converter.convert("Tiếng Việt, đường về quê.", from: .unicode, to: .tcvn3).signsReadAsLetters == 0)
        #expect(Converter.convert("Tiếng Việt, đường về quê.", from: .unicode, to: .vniWindows).signsReadAsLetters == 0)
        #expect(Conversion.run("Giá 30 × 40 © µ", ConvertRequest(source: .unicode, target: .tcvn3)).signsReadAsLetters == 3)
        #expect(Conversion.run("Giá 30 × 40", ConvertRequest(source: .unicode)).signsReadAsLetters == 0)
    }
}
