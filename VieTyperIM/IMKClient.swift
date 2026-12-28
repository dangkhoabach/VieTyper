import Cocoa
import InputMethodKit
import VieTyperCore

/// What was inserted while one key was handled, for a terminal, which gets it in one piece.
final class KeyText {
    var text = ""
}

/// The application that has the keyboard, as InputMethodKit hands it over.
struct IMKClient: TextClient {
    let client: IMKTextInput
    /// The key being handled, for an application that is typed in with keys.
    var key: NSEvent?
    /// Where inserted text is kept until the key is done with, instead of going to the application.
    var kept: KeyText?

    private static let nowhere = NSRange(location: NSNotFound, length: NSNotFound)

    func selection() -> TextSpan? {
        let range = client.selectedRange()
        guard range.location != NSNotFound else { return nil }
        return TextSpan(location: range.location, length: range.length)
    }

    func text(in range: TextSpan) -> String? {
        client.attributedSubstring(from: NSRange(location: range.location, length: range.length))?.string
    }

    func insert(_ text: String, replacing range: TextSpan?) {
        if let kept, range == nil {
            kept.text += text
            return
        }
        let target = range.map { NSRange(location: $0.location, length: $0.length) } ?? IMKClient.nowhere
        client.insertText(text, replacementRange: target)
    }

    func rewrite(last count: Int, with text: String, repeatsKey: Bool) {
        KeyWriter.shared.rewrite(last: count, with: text, thenAgain: repeatsKey ? key : nil)
    }

    func setComposition(_ text: String) {
        // The word goes out with a single underline of its own. An application built on Chromium
        // draws a composition that arrives without one on a coloured background, and the word
        // being typed then looks selected.
        let marked = NSAttributedString(
            string: text,
            attributes: [.underlineStyle: NSUnderlineStyle.single.rawValue, .markedClauseSegment: 0])
        client.setMarkedText(
            marked,
            selectionRange: NSRange(location: text.utf16.count, length: 0),
            replacementRange: IMKClient.nowhere)
    }

    func holdComposition(_ open: Bool) {
        // A word joiner with the caret before it: Terminal draws nothing for it and leaves the
        // caret where it is. With the caret after it the caret stands one cell to the right, a
        // zero-width space is drawn as an underlined cell, and an empty string is no composition.
        let held: Any = open ? NSAttributedString(string: "\u{2060}") : ""
        client.setMarkedText(held, selectionRange: NSRange(location: 0, length: 0), replacementRange: IMKClient.nowhere)
    }
}
