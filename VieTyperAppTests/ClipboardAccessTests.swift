import AppKit
import Testing
@testable import VieTyper

/// Run on a pasteboard of its own: the user's clipboard is never touched by a test.
@MainActor
struct ClipboardAccessTests {
    private func clipboard() -> (SystemClipboard, NSPasteboard) {
        let pasteboard = NSPasteboard.withUniqueName()
        return (SystemClipboard(pasteboard: pasteboard), pasteboard)
    }

    @Test func anEmptyClipboardIsEmpty() {
        let (clipboard, pasteboard) = clipboard()
        defer { pasteboard.releaseGlobally() }
        #expect(clipboard.read() == .empty)
        pasteboard.clearContents()
        pasteboard.setData(Data([1, 2, 3]), forType: .png)
        #expect(clipboard.read() == .empty)
    }

    @Test func textIsReadWithItsFormatting() {
        let (clipboard, pasteboard) = clipboard()
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString("c¸c b¹n", forType: .string)
        #expect(clipboard.read() == .text("c¸c b¹n", rtf: nil))
        let rtf = Data(#"{\rtf1 c\'b8c b\'b9n}"#.utf8)
        pasteboard.setData(rtf, forType: .rtf)
        #expect(clipboard.read() == .text("c¸c b¹n", rtf: rtf))
    }

    @Test func whatIsMarkedPrivateIsNotRead() {
        for mark in SystemClipboard.privateTypes {
            let (clipboard, pasteboard) = clipboard()
            defer { pasteboard.releaseGlobally() }
            pasteboard.clearContents()
            pasteboard.setString("a password", forType: .string)
            pasteboard.setString("", forType: NSPasteboard.PasteboardType(mark))
            #expect(clipboard.read() == .markedPrivate, "\(mark)")
        }
    }

    @Test func theResultIsWrittenWithItsSource() {
        let (clipboard, pasteboard) = clipboard()
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString("old", forType: .string)
        pasteboard.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))

        let rtf = Data(#"{\rtf1 new}"#.utf8)
        clipboard.write(text: "các bạn", rtf: rtf)
        #expect(pasteboard.string(forType: .string) == "các bạn")
        #expect(pasteboard.data(forType: .rtf) == rtf)
        #expect(pasteboard.string(forType: SystemClipboard.sourceType) == Bundle.main.bundleIdentifier)
        // What was there before is gone with its marks.
        #expect(clipboard.read() == .text("các bạn", rtf: rtf))

        clipboard.write(text: "plain", rtf: nil)
        #expect(pasteboard.data(forType: .rtf) == nil)
        #expect(clipboard.read() == .text("plain", rtf: nil))
    }
}
