import AppKit
import Foundation
import Testing
import VieTyperCore
@testable import VieTyper

/// A clipboard that is nothing but two values.
@MainActor
final class PretendClipboard: ClipboardAccess {
    var reading: ClipboardReading
    var written: (text: String, rtf: Data?)?
    var reads = 0
    var changeCount = 0

    init(_ reading: ClipboardReading = .empty) { self.reading = reading }

    func read() -> ClipboardReading {
        reads += 1
        return reading
    }

    func write(text: String, rtf: Data?) {
        written = (text, rtf)
        changeCount += 1
    }
}

@MainActor
struct ConvertSessionTests {
    static let sentence = "Kính gửi các anh chị trong phòng, xin mời mọi người dự họp lúc tám giờ."
    static var inTCVN3: String { Converter.convert(sentence, from: .unicode, to: .tcvn3).text }
    static var inVNI: String { Converter.convert(sentence, from: .unicode, to: .vniWindows).text }

    /// Equal byte for byte: to Swift two texts are equal when only their composition differs.
    private func same(_ a: String?, _ b: String) -> Bool { a.map { $0.utf8.elementsEqual(b.utf8) } ?? false }

    @Test func textTypedInIsConvertedAtOnce() {
        let session = ConvertSession()
        #expect(session.report == nil)
        #expect(!session.canUseResult)
        session.text = Self.inTCVN3
        #expect(same(session.report?.text, Self.sentence))
        #expect(session.report?.reading == .encoded(.tcvn3))
        #expect((session.report?.changed ?? 0) > 10)
        #expect(session.canUseResult)
        session.text = Self.inVNI
        #expect(same(session.report?.text, Self.sentence))
        #expect(session.report?.reading == .encoded(.vniWindows))
        session.text = "   \n "
        #expect(session.report == nil)
    }

    @Test func unicodeTextIsLeftAloneUntilAChangeIsAsked() {
        let session = ConvertSession()
        session.text = Self.sentence
        #expect(session.report?.reading == .unicode)
        #expect(same(session.report?.text, Self.sentence))
        #expect(session.report?.changed == 0)
        session.request.removesMarks = true
        #expect(same(session.report?.text, "Kinh gui cac anh chi trong phong, xin moi moi nguoi du hop luc tam gio."))
        session.request.letterCase = .capitals
        #expect(same(session.report?.text, "KINH GUI CAC ANH CHI TRONG PHONG, XIN MOI MOI NGUOI DU HOP LUC TAM GIO."))
    }

    @Test func theResultFollowsEveryChoice() {
        let session = ConvertSession()
        session.text = "Hoà bình, thuỷ chung."
        session.request.tonePlacement = .classic
        #expect(same(session.report?.text, "Hòa bình, thủy chung."))
        session.request.tonePlacement = .asWritten
        session.request.target = .unicodeCombining
        let before = session.revision
        #expect(same(session.report?.text, "Hoa\u{300} bi\u{300}nh, thuy\u{309} chung."))
        session.request.target = .unicode
        #expect(same(session.report?.text, "Hoà bình, thuỷ chung."))
        // The two results are equal to Swift; the revision is what tells the views.
        #expect(session.revision > before)
        session.request.target = .vniWindows
        #expect(same(session.report?.text, Converter.convert("Hoà bình, thuỷ chung.", from: .unicode, to: .vniWindows).text))
    }

    @Test func littleTextIsNotGuessed() throws {
        let session = ConvertSession()
        session.text = "c¸c b¹n"
        let report = try #require(session.report)
        guard case .unsure(let choices) = report.reading else {
            Issue.record("expected unsure, got \(report.reading)")
            return
        }
        #expect(same(report.text, "c¸c b¹n"))
        #expect(choices.map(\.charset) == [.tcvn3, .unicode])
        #expect(choices.first?.preview == "các bạn")
        #expect(choices.last?.preview == "c¸c b¹n")
        // Until the user says which, there is no result to copy or save.
        let clipboard = PretendClipboard()
        #expect(!session.canUseResult)
        session.copyResult(to: clipboard)
        #expect(clipboard.written == nil)
        session.request.source = .tcvn3
        #expect(session.canUseResult)
        #expect(same(session.report?.text, "các bạn"))
        #expect(session.report?.reading == .chosen(.tcvn3))
        session.request.source = .unicode
        #expect(same(session.report?.text, "c¸c b¹n"))
    }

    @Test func aCapitalFontIsReadAsCapitals() {
        let session = ConvertSession()
        session.text = Self.inTCVN3
        session.request.capitalFont = true
        #expect(same(session.report?.text, Self.sentence.uppercased()))
    }

    @Test func capitalsWithoutACodeAreCounted() {
        let session = ConvertSession()
        session.text = "Ý kiến của Ủy ban Đà Nẵng"
        session.request.target = .tcvn3
        #expect(session.report?.capitalsWithoutCode == 2)
        session.request.target = .vniWindows
        #expect(session.report?.capitalsWithoutCode == 0)
    }

    @Test func linesInAnotherLanguageAreKept() {
        let session = ConvertSession()
        session.text = Self.inTCVN3 + "\nPrice list 2027, draft 3: 30 × 40 cm, ±5 %\n" + Self.inTCVN3
        #expect(session.report?.keptLines == [1])
        #expect(session.report?.convertedLines == 2)
        #expect(same(session.report?.text, Self.sentence + "\nPrice list 2027, draft 3: 30 × 40 cm, ±5 %\n" + Self.sentence))
    }

    // MARK: Clipboard

    @Test func pastingTakesTheClipboardOnlyWhenAsked() {
        let clipboard = PretendClipboard(.text(Self.inTCVN3, rtf: nil))
        let session = ConvertSession()
        session.text = "abc"
        session.request.removesMarks = true
        #expect(clipboard.reads == 0)
        session.paste(from: clipboard)
        #expect(clipboard.reads == 1)
        #expect(same(session.text, Self.inTCVN3))
        #expect(session.message == nil)
    }

    @Test func aClipboardThatCannotBeReadSaysWhy() {
        let session = ConvertSession()
        session.text = "abc"
        for (reading, message) in [
            (ClipboardReading.empty, ConvertSession.Message.clipboardEmpty),
            (.markedPrivate, .clipboardPrivate),
            (.denied, .clipboardDenied),
        ] {
            session.paste(from: PretendClipboard(reading))
            #expect(session.message == message)
            #expect(session.message?.isFailure == true)
            // What was there stays.
            #expect(session.text == "abc")
        }
    }

    @Test func theResultIsCopiedWithItsFormatting() throws {
        let clipboard = PretendClipboard()
        let session = ConvertSession()
        session.copyResult(to: clipboard)
        #expect(clipboard.written == nil)

        session.text = Self.inVNI
        session.copyResult(to: clipboard)
        #expect(same(clipboard.written?.text, Self.sentence))
        #expect(clipboard.written?.rtf == nil)
        #expect(session.message == .copied)
        // A new choice takes the confirmation away.
        session.request.removesMarks = true
        #expect(session.message == nil)

        session.request = ConvertRequest()
        session.load(text: "", rtf: Self.formatted)
        #expect(same(session.text, "Th«ng b¸o\nKÝnh göi: c¸c b¹n\n"))
        let report = try #require(session.report)
        #expect(same(report.text, "THÔNG BÁO\nKính gửi: các bạn\n"))
        #expect(report.reading == .fonts([".VnTimeH", ".VnArial"]))
        #expect(report.formatting == .kept)
        session.copyResult(to: clipboard)
        let rtf = try #require(clipboard.written?.rtf)
        let read = try #require(NSAttributedString(rtf: rtf, documentAttributes: nil))
        #expect(same(read.string, "THÔNG BÁO\nKính gửi: các bạn\n"))
        #expect(String(decoding: rtf, as: UTF8.self).contains("Arial"))
        #expect(!String(decoding: rtf, as: UTF8.self).contains(".Vn"))
    }

    @Test func formattingIsDroppedForAnyOtherChange() throws {
        let session = ConvertSession()
        session.load(text: "", rtf: Self.formatted)
        session.request.removesMarks = true
        var report = try #require(session.report)
        #expect(same(report.text, "THONG BAO\nKinh gui: cac ban\n"))
        #expect(report.formatting == .dropped)
        #expect(report.rtf == nil)
        // Typing in the field leaves the formatting behind too.
        session.request = ConvertRequest()
        session.text += "x"
        report = try #require(session.report)
        #expect(report.formatting == .none)
        #expect(session.rich == nil)
    }

    static let formatted = Data((#"{\rtf1\ansi\ansicpg1252\deff0{\fonttbl{\f0\fswiss .VnArial;}{\f1\froman .VnTimeH;}}"#
        + #"\f1\b Th\'abng b\'b8o\b0\par\f0 K\'ddnh g\'f6i: c\'b8c b\'b9n\par}"#).utf8)

    // MARK: Long texts

    @Test func aLongTextIsConvertedInTheBackgroundAndShownInPart() async {
        let session = ConvertSession()
        let long = String(repeating: Self.inTCVN3 + "\n", count: 4_000)
        #expect(long.utf8.count > ConvertSession.backgroundSize)
        session.load(text: long)
        #expect(session.isWorking)
        #expect(!session.canUseResult)
        #expect(session.showsOnlyTheBeginning)
        #expect(session.shownText.split(separator: "\n").count == ConvertSession.shownLines)
        await session.settle()
        #expect(!session.isWorking)
        #expect(same(session.report?.text, String(repeating: Self.sentence + "\n", count: 4_000)))
        #expect(session.shownResult.split(separator: "\n").count == ConvertSession.shownLines)
    }

    @Test func aNewTextTakesTheResultOfTheOldOneAway() async {
        let session = ConvertSession()
        session.load(text: String(repeating: Self.inTCVN3 + "\n", count: 4_000))
        #expect(session.isWorking)
        session.load(text: Self.inVNI)
        #expect(!session.isWorking)
        await session.settle()
        // The long conversion ended after the short one and did not overwrite it.
        #expect(same(session.report?.text, Self.sentence))
        #expect(session.report?.reading == .encoded(.vniWindows))
    }

    @Test func aFileThatCannotBeReadLeavesTheConversionUnderWayAlone() async {
        let folder = ScratchFolder()
        let session = ConvertSession()
        session.load(text: Self.inVNI)
        session.load(text: String(repeating: Self.inTCVN3 + "\n", count: 4_000))
        // The result of the text before is gone as soon as the new text is there.
        #expect(session.report == nil)
        session.open(write([0x50, 0x4B, 0x03, 0x04], named: "report.docx", in: folder))
        await session.settle()
        #expect(session.message == .unsupportedFile("docx"))
        #expect(!session.isWorking)
        #expect(same(session.report?.text, String(repeating: Self.sentence + "\n", count: 4_000)))
    }

    @Test func aChoiceMadeWhileAFileIsReadDoesNotLoseTheFile() async {
        let folder = ScratchFolder()
        let session = ConvertSession()
        session.open(write(Self.inTCVN3.unicodeScalars.map { UInt8($0.value) }, named: "old.txt", in: folder))
        session.request.letterCase = .capitals
        await session.settle()
        #expect(same(session.report?.text, Self.sentence.uppercased()))
        // A text given meanwhile is newer than the file, and stays.
        session.open(write(Self.inTCVN3.unicodeScalars.map { UInt8($0.value) }, named: "older.txt", in: folder))
        session.load(text: "abc")
        await session.settle()
        #expect(session.text == "abc")
        #expect(!session.isWorking)
    }

    @Test func aResultLongerThanWhatIsShownSaysSo() {
        let session = ConvertSession()
        // Short enough to be shown whole as it is; its letters take more room in Unicode.
        let count = (ConvertSession.backgroundSize - 1_000) / (Self.inTCVN3.utf8.count + 1)
        session.load(text: String(repeating: Self.inTCVN3 + "\n", count: count))
        #expect(!session.isLong)
        #expect((session.report?.text.utf8.count ?? 0) > ConvertSession.backgroundSize)
        #expect(session.shownResult.split(separator: "\n").count == ConvertSession.shownLines)
        #expect(session.showsOnlyTheBeginning)
    }

    @Test func formattedTextAloneThatCannotBeReadIsNotPasted() {
        let session = ConvertSession()
        session.text = "abc"
        session.paste(from: PretendClipboard(.text("", rtf: Data(#"{\rtf1 {\b unbalanced"#.utf8))))
        #expect(session.message == .clipboardEmpty)
        #expect(session.text == "abc")
    }

    @Test func aTextOverTheLimitIsRefused() {
        let session = ConvertSession()
        session.load(text: String(repeating: "a", count: ConvertSession.sizeLimit + 1))
        #expect(session.message == .tooLong)
        #expect(session.report == nil)
        #expect(!session.isWorking)
    }

    // MARK: Files

    private func write(_ bytes: [UInt8], named name: String, in folder: ScratchFolder) -> URL {
        let url = folder.url.appendingPathComponent(name)
        try? Data(bytes).write(to: url)
        return url
    }

    @Test func filesAreReadInWhateverEncodingTheyAreIn() async {
        let folder = ScratchFolder()
        let session = ConvertSession()
        // Bytes of a Windows program: one byte for each code of the font encoding.
        let windows = Self.inTCVN3.unicodeScalars.map { UInt8($0.value) }
        session.open(write(windows, named: "old.txt", in: folder))
        await session.settle()
        #expect(same(session.report?.text, Self.sentence))

        session.open(write(Array(Self.inVNI.utf8), named: "utf8.srt", in: folder))
        await session.settle()
        #expect(same(session.report?.text, Self.sentence))

        session.open(write([0xFF, 0xFE] + Self.inTCVN3.utf16.flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8)] }, named: "utf16.csv", in: folder))
        await session.settle()
        #expect(same(session.report?.text, Self.sentence))

        session.open(write(Array(Self.formatted), named: "notice.rtf", in: folder))
        await session.settle()
        #expect(same(session.report?.text, "THÔNG BÁO\nKính gửi: các bạn\n"))
        #expect(session.report?.formatting == .kept)
    }

    @Test func filesThatAreNotTextAreRefusedInWords() async {
        let folder = ScratchFolder()
        let session = ConvertSession()
        session.text = "abc"
        session.open(write([0x50, 0x4B, 0x03, 0x04, 0x00, 0x00], named: "report.docx", in: folder))
        await session.settle()
        #expect(session.message == .unsupportedFile("docx"))
        session.open(write([0x89, 0x50, 0x4E, 0x47, 0x00, 0x00, 0x00], named: "picture.txt", in: folder))
        await session.settle()
        #expect(session.message == .unreadableFile("picture.txt"))
        session.open(folder.url.appendingPathComponent("missing.txt"))
        await session.settle()
        #expect(session.message == .unreadableFile("missing.txt"))
        session.open(write(Array(#"{\rtf1 {\b unbalanced"#.utf8), named: "broken.rtf", in: folder))
        await session.settle()
        #expect(session.message == .unreadableFile("broken.rtf"))
        #expect(session.text == "abc")
        #expect(!session.isWorking)
    }

    @Test func theResultIsSavedBesideTheFileAndNeverOverIt() async throws {
        let folder = ScratchFolder()
        let session = ConvertSession()
        let windows = Self.inTCVN3.unicodeScalars.map { UInt8($0.value) }
        let original = write(windows, named: "old.txt", in: folder)
        session.open(original)
        await session.settle()
        #expect(session.suggestedFileName(untitled: "Text") == "old (Unicode).txt")

        #expect(!session.save(to: original))
        #expect(session.message == .wouldOverwrite)
        #expect(try Data(contentsOf: original) == Data(windows))

        // The same file under another spelling: through a link to its folder, by a second name
        // of the file, and in other capitals where the volume does not tell them apart.
        let manager = FileManager.default
        let link = folder.url.appendingPathComponent("link")
        try manager.createSymbolicLink(at: link, withDestinationURL: folder.url)
        let second = folder.url.appendingPathComponent("second name.txt")
        try manager.linkItem(at: original, to: second)
        var spellings = [link.appendingPathComponent("old.txt"), second, folder.url.appendingPathComponent("sub/../old.txt")]
        let capitals = folder.url.appendingPathComponent("OLD.TXT")
        if manager.fileExists(atPath: capitals.path) { spellings.append(capitals) }
        for spelling in spellings {
            session.message = nil
            #expect(!session.save(to: spelling), "\(spelling.lastPathComponent)")
            #expect(session.message == .wouldOverwrite)
        }
        #expect(try Data(contentsOf: original) == Data(windows))
        try manager.removeItem(at: link)
        try manager.removeItem(at: second)

        let target = folder.url.appendingPathComponent(session.suggestedFileName(untitled: "Text"))
        #expect(session.save(to: target))
        #expect(session.message == .saved("old (Unicode).txt"))
        #expect(try Data(contentsOf: target) == Data(Self.sentence.utf8))
        // Nothing else was written.
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path).sorted() == ["old (Unicode).txt", "old.txt"])

        // A spreadsheet's file gets the mark that makes spreadsheet programs read it as UTF-8.
        session.open(write(windows, named: "list.csv", in: folder))
        await session.settle()
        let sheet = folder.url.appendingPathComponent("list (Unicode).csv")
        #expect(session.suggestedFileName(untitled: "Text") == "list (Unicode).csv")
        #expect(session.save(to: sheet))
        #expect(try Data(contentsOf: sheet) == Data([0xEF, 0xBB, 0xBF] + Array(Self.sentence.utf8)))
    }

    @Test func formattedTextIsSavedAsRTF() async throws {
        let folder = ScratchFolder()
        let session = ConvertSession()
        session.open(write(Array(Self.formatted), named: "notice.rtf", in: folder))
        await session.settle()
        #expect(session.suggestedFileName(untitled: "Text") == "notice (Unicode).rtf")
        let target = folder.url.appendingPathComponent("notice (Unicode).rtf")
        #expect(session.save(to: target))
        let written = try Data(contentsOf: target)
        let saved = try #require(NSAttributedString(rtf: written, documentAttributes: nil))
        #expect(same(saved.string, "THÔNG BÁO\nKính gửi: các bạn\n"))
        // Any other change gives plain text, under a name that says so.
        session.request.target = .vniWindows
        #expect(session.suggestedFileName(untitled: "Text") == "notice (VNI).txt")
        session.clear()
        #expect(session.suggestedFileName(untitled: "Text") == "Text (VNI).txt")
    }

    @Test func theBarsOfKeptLinesStandWhereTheConversionCountsTheLines() {
        // A return with a line feed is one line end; a line separator is one too.
        let text = "a\r\nb\u{2028}c\n\nd"
        let ranges = MarkedTextView.ranges(ofLines: [0, 1, 2, 3, 4, 9], in: text as NSString)
        #expect(ranges == [0, 3, 5, 8].map { NSRange(location: $0, length: 1) })
        #expect(MarkedTextView.ranges(ofLines: [], in: text as NSString).isEmpty)
        // The same count as the conversion's: the English line of a mixed text is the one marked.
        let mixed = Self.inTCVN3 + "\r" + "Copyright © 2024 Example Company Limited, 30 × 40 cm" + "\r" + Self.inTCVN3
        let kept = Conversion.run(mixed, ConvertRequest()).keptLines
        #expect(kept == [1])
        let marked = MarkedTextView.ranges(ofLines: kept, in: mixed as NSString)
        #expect(marked.map { (mixed as NSString).substring(with: $0) } == ["Copyright © 2024 Example Company Limited, 30 × 40 cm"])
    }

    @Test func theSamplesReadAsWhatTheySay() {
        let session = ConvertSession()
        session.load(.letterInTCVN3)
        #expect(session.report?.reading == .encoded(.tcvn3))
        #expect(session.report?.text.hasPrefix("Kính gửi: Quý khách hàng\nBảng giá mới") == true)
        session.load(.orderInVNI)
        #expect(session.report?.reading == .encoded(.vniWindows))
        #expect(session.report?.text.hasPrefix("Đơn hàng số 0147\nNgười nhận: chị Lan") == true)
        session.load(.plainUnicode)
        #expect(session.report?.reading == .unicode)
    }
}
