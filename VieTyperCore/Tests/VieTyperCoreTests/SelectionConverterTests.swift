import Foundation
import Testing
@testable import VieTyperCore

@Suite struct SelectionConverterTests {
    static let sentence = "Kính gửi các anh chị trong phòng, xin mời mọi người dự họp lúc tám giờ."

    /// A document with `selected` chosen between two stretches of text that must not change.
    private func client(before: String = "Title\n", selecting selected: String, after: String = "\nThe end.") -> FakeClient {
        let client = FakeClient(before + selected + after)
        client.caret = before.utf16.count
        client.selected = selected.utf16.count
        return client
    }

    private func same(_ a: String, _ b: String) -> Bool { a.utf8.elementsEqual(b.utf8) }

    @Test func aSelectionInAnOldEncodingIsReplacedWhereItStands() {
        for charset in [VietCharset.tcvn3, .vniWindows] {
            let old = Converter.convert(Self.sentence, from: .unicode, to: charset).text
            let client = client(selecting: old)
            let outcome = SelectionConverter.convertSelection(in: client)
            guard case .converted(let letters) = outcome else {
                Issue.record("\(charset): \(outcome)")
                continue
            }
            #expect(letters > 10)
            #expect(same(client.text, "Title\n" + Self.sentence + "\nThe end."))
            // One edit: the application's own Undo takes it back in one step.
            #expect(client.edits == 1)
        }
    }

    @Test func manyParagraphsAreConvertedInOneEdit() {
        let paragraphs = Array(repeating: Self.sentence, count: 40).joined(separator: "\n")
        let old = Converter.convert(paragraphs, from: .unicode, to: .tcvn3).text
        let client = client(selecting: old)
        #expect(SelectionConverter.convertSelection(in: client) != .nothingToConvert)
        #expect(same(client.text, "Title\n" + paragraphs + "\nThe end."))
        #expect(client.edits == 1)
    }

    @Test func nothingIsDoneWithoutASelection() {
        let client = FakeClient("c¸c b¹n")
        #expect(SelectionConverter.convertSelection(in: client, shortSource: .tcvn3) == .nothingSelected)
        client.reportsSelection = false
        #expect(SelectionConverter.convertSelection(in: client, shortSource: .tcvn3) == .nothingSelected)
        #expect(client.edits == 0)
        #expect(client.text == "c¸c b¹n")
    }

    @Test func unicodeAndOtherLanguagesAreLeftAlone() {
        for text in [Self.sentence, "Le garçon a déjà mangé à l'hôtel près de la forêt.", "Price: 30 × 40 cm, ±5 %", "plain words only"] {
            let client = client(selecting: text)
            #expect(SelectionConverter.convertSelection(in: client, shortSource: .tcvn3) == .nothingToConvert, "\(text)")
            #expect(client.edits == 0)
        }
    }

    @Test func aShortSelectionIsReadOnlyInTheEncodingTheUserSet() {
        var client = client(selecting: "c¸c b¹n")
        #expect(SelectionConverter.convertSelection(in: client) == .nothingToConvert)
        #expect(client.edits == 0)
        #expect(SelectionConverter.convertSelection(in: client, shortSource: .vniWindows) == .nothingToConvert)
        #expect(client.edits == 0)
        #expect(SelectionConverter.convertSelection(in: client, shortSource: .tcvn3) == .converted(letters: 2))
        #expect(same(client.text, "Title\ncác bạn\nThe end."))

        client = self.client(selecting: "caùc baïn")
        #expect(SelectionConverter.convertSelection(in: client, shortSource: .vniWindows) == .converted(letters: 2))
        #expect(same(client.text, "Title\ncác bạn\nThe end."))
    }

    @Test func aSelectionThatIsTooLongIsLeftAlone() {
        let old = Converter.convert(Self.sentence, from: .unicode, to: .tcvn3).text
        let long = String(repeating: old + "\n", count: SelectionConverter.longestSelection / old.utf16.count + 1)
        let client = client(selecting: long)
        #expect(SelectionConverter.convertSelection(in: client) == .tooLong)
        #expect(client.edits == 0)
    }

    @Test func anApplicationThatDoesNotHandOverTheSelectionIsLeftAlone() {
        let old = Converter.convert(Self.sentence, from: .unicode, to: .tcvn3).text
        var client = client(selecting: old)
        client.canReadText = false
        #expect(SelectionConverter.convertSelection(in: client) == .unreadable)
        #expect(client.edits == 0)

        // The application reports a selection that runs past the text it hands over.
        client = self.client(selecting: old, after: "")
        client.selected += 10
        #expect(SelectionConverter.convertSelection(in: client) == .unreadable)
        #expect(client.edits == 0)
        #expect(same(client.text, "Title\n" + old))
    }

    @Test func aSelectionWithAPictureInItIsLeftAlone() {
        let old = Converter.convert(Self.sentence, from: .unicode, to: .tcvn3).text
        let client = client(selecting: old + " \u{FFFC} " + old)
        let before = client.text
        #expect(SelectionConverter.convertSelection(in: client) == .unreadable)
        #expect(same(client.text, before))
    }

    @Test func theSoftHyphenOfTCVN3IsALetter() {
        // U+00AD is "ư" in TCVN3, and invisible as Unicode.
        let old = Converter.convert("Trường đại học ở đường lớn, người người đều thương.", from: .unicode, to: .tcvn3).text
        #expect(old.unicodeScalars.filter { $0.value == 0xAD }.count == 5)
        let client = client(selecting: old)
        #expect(SelectionConverter.convertSelection(in: client) != .nothingToConvert)
        #expect(same(client.text, "Title\nTrường đại học ở đường lớn, người người đều thương.\nThe end."))
    }
}
