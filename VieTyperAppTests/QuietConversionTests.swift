import AppKit
import Foundation
import Testing
import VieTyperCore
@testable import VieTyper

@MainActor
struct QuietConversionTests {
    static let sentence = ConvertSessionTests.sentence

    private func same(_ a: String?, _ b: String) -> Bool { a.map { $0.utf8.elementsEqual(b.utf8) } ?? false }

    @Test func textInAnOldEncodingIsConverted() {
        for charset in [VietCharset.tcvn3, .vniWindows] {
            let old = Converter.convert(Self.sentence, from: .unicode, to: charset).text
            guard case .converted(let result) = QuietConversion.run(text: old, rtf: nil, shortSource: nil) else {
                Issue.record("\(charset) was not converted")
                continue
            }
            #expect(same(result.text, Self.sentence))
            #expect(result.source == charset)
            #expect(result.rtf == nil)
            #expect(result.letters > 10)
        }
    }

    @Test func whatIsNotCertainIsLeftAlone() {
        #expect(QuietConversion.run(text: Self.sentence, rtf: nil, shortSource: nil) == .nothingToConvert)
        #expect(QuietConversion.run(text: "Price: 30 × 40 cm, ±5 %", rtf: nil, shortSource: .tcvn3) == .nothingToConvert)
        #expect(QuietConversion.run(text: "c¸c b¹n", rtf: nil, shortSource: nil) == .unsure)
        #expect(QuietConversion.run(text: "c¸c b¹n", rtf: nil, shortSource: .vniWindows) == .unsure)
        guard case .converted(let result) = QuietConversion.run(text: "c¸c b¹n", rtf: nil, shortSource: .tcvn3) else {
            Issue.record("the short text was not read in the encoding the user set")
            return
        }
        #expect(same(result.text, "các bạn"))
    }

    @Test func formattedTextKeepsItsFormatting() throws {
        let outcome = QuietConversion.run(text: "Th«ng b¸o\nKÝnh göi: c¸c b¹n\n", rtf: ConvertSessionTests.formatted, shortSource: nil)
        guard case .converted(let result) = outcome else {
            Issue.record("\(outcome)")
            return
        }
        #expect(same(result.text, "THÔNG BÁO\nKính gửi: các bạn\n"))
        #expect(result.source == .tcvn3)
        let rtf = try #require(result.rtf)
        let read = try #require(NSAttributedString(rtf: rtf, documentAttributes: nil))
        #expect(same(read.string, "THÔNG BÁO\nKính gửi: các bạn\n"))
    }

    // MARK: The button of the menu bar panel

    @Test func theClipboardIsConvertedInPlace() async {
        let old = Converter.convert(Self.sentence, from: .unicode, to: .vniWindows).text
        let clipboard = PretendClipboard(.text(old, rtf: nil))
        let converter = ClipboardConverter()
        #expect(clipboard.reads == 0)
        await converter.convert(clipboard, shortSource: nil)
        #expect(clipboard.reads == 1)
        #expect(same(clipboard.written?.text, Self.sentence))
        guard case .converted(.vniWindows, let letters) = converter.report else {
            Issue.record("\(String(describing: converter.report))")
            return
        }
        #expect(letters > 10)
        #expect(!converter.isWorking)
        converter.forget()
        #expect(converter.report == nil)
    }

    @Test func aClipboardWithNothingToConvertIsNotWritten() async {
        let converter = ClipboardConverter()
        for (reading, report) in [
            (ClipboardReading.text(Self.sentence, rtf: nil), ClipboardConverter.Report.nothingToConvert),
            (.text("c¸c b¹n", rtf: nil), .unsure),
            (.empty, .empty),
            (.markedPrivate, .markedPrivate),
            (.denied, .denied),
        ] {
            let clipboard = PretendClipboard(reading)
            await converter.convert(clipboard, shortSource: nil)
            #expect(converter.report == report)
            #expect(clipboard.written == nil)
        }
    }

    /// A clipboard on which something else is copied while its text is being converted.
    @MainActor
    final class BusyClipboard: ClipboardAccess {
        let text: String
        var written = false
        private var asked = 0

        init(_ text: String) { self.text = text }

        func read() -> ClipboardReading { .text(text, rtf: nil) }
        func write(text: String, rtf: Data?) { written = true }
        var changeCount: Int {
            asked += 1
            return asked
        }
    }

    @Test func whatWasCopiedMeanwhileIsNotWrittenOver() async {
        let clipboard = BusyClipboard(Converter.convert(Self.sentence, from: .unicode, to: .tcvn3).text)
        let converter = ClipboardConverter()
        await converter.convert(clipboard, shortSource: nil)
        #expect(converter.report == .changedMeanwhile)
        #expect(!clipboard.written)
    }

    // MARK: The Services menu

    @Test func theServiceReplacesWhatItWasHanded() {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        var error: NSString = ""
        let old = Converter.convert(Self.sentence, from: .unicode, to: .tcvn3).text
        pasteboard.clearContents()
        pasteboard.setString(old, forType: .string)
        ConvertServiceProvider.shared.convertToUnicode(pasteboard, userData: "", error: &error)
        #expect(same(pasteboard.string(forType: .string), Self.sentence))

        pasteboard.clearContents()
        pasteboard.setData(ConvertSessionTests.formatted, forType: .rtf)
        pasteboard.setString("Th«ng b¸o\nKÝnh göi: c¸c b¹n\n", forType: .string)
        ConvertServiceProvider.shared.convertToUnicode(pasteboard, userData: "", error: &error)
        #expect(same(pasteboard.string(forType: .string), "THÔNG BÁO\nKính gửi: các bạn\n"))
        #expect(pasteboard.data(forType: .rtf).map { String(decoding: $0, as: UTF8.self).contains("Arial") } == true)
    }
}
