import AppKit
import SwiftUI
import VieTyperCore

/// A field of plain text that leaves every character as it is: no smart quotes or dashes, no
/// spelling correction, no links. Text in an old encoding is made of signs that those would change.
///
/// `revision` tells that `text` changed: two texts that differ only in how their letters are
/// composed are equal to Swift, and SwiftUI would not pass the new one on.
struct PlainTextView: NSViewRepresentable {
    @Binding var text: String
    var revision = 0
    var isEditable = true
    /// Lines, counted from 0 by their line feeds, with a bar in the margin.
    var markedLines: [Int] = []
    /// A text that follows another one being typed keeps its place when it changes, and is shown
    /// from its first line only when this number changes. Nil: every text set from outside is new.
    var startsOverAt: Int?
    var label: String
    var focusChanged: (Bool) -> Void = { _ in }

    static let font = NSFont.systemFont(ofSize: 13)

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        // TextKit 1, made by hand: the margin bars are drawn from its layout manager.
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layout.addTextContainer(container)

        let view = MarkedTextView(frame: .zero, textContainer: container)
        view.delegate = context.coordinator
        view.isRichText = false
        view.importsGraphics = false
        view.allowsUndo = true
        view.font = Self.font
        view.drawsBackground = false
        view.textContainerInset = NSSize(width: 6, height: 0)
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticTextCompletionEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.isAutomaticDataDetectionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        view.smartInsertDeleteEnabled = false
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        // The margin above and below belongs to the scroll view, not to the text view: a text view
        // that changes width shows its first line again at the very top, and would hide a margin of its own.
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 8, left: 0, bottom: 8, right: 0)
        scroll.documentView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? MarkedTextView else { return }
        context.coordinator.parent = self
        view.focusChanged = focusChanged
        view.isEditable = isEditable
        view.isSelectable = true
        view.textColor = NSColor(Theme.text)
        view.insertionPointColor = NSColor(Theme.accentText)
        view.setAccessibilityLabel(label)
        // Compared unit by unit: Swift's own comparison calls differently composed texts equal.
        view.allowsUndo = isEditable
        if !(view.string as NSString).isEqual(to: text) {
            // A syllable an input method is still composing would be written into the new text.
            if view.hasMarkedText() {
                view.inputContext?.discardMarkedText()
                view.unmarkText()
            }
            let place = scroll.contentView.bounds
            let startsOver = startsOverAt == nil || startsOverAt != context.coordinator.startedOverAt
            view.string = text
            context.coordinator.undo.removeAllActions()
            // Later: the text view scrolls to its cursor once it has laid the text out. A new text
            // is shown from its first line, with the margin above it; any other stays where it was.
            DispatchQueue.main.async {
                let clip = scroll.contentView
                let top = NSPoint(x: 0, y: -scroll.contentInsets.top)
                clip.scroll(to: startsOver ? top : clip.constrainBoundsRect(place).origin)
                scroll.reflectScrolledClipView(clip)
            }
        }
        context.coordinator.startedOverAt = startsOverAt
        if view.markedLines != markedLines {
            view.markedLines = markedLines
            view.needsDisplay = true
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PlainTextView
        var startedOverAt: Int?
        /// The field's own: the window's would be shared with the other field, and emptied
        /// whenever that one is given a new text.
        let undo = UndoManager()

        init(_ parent: PlainTextView) { self.parent = parent }

        func undoManager(for view: NSTextView) -> UndoManager? { undo }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            parent.text = view.string
        }
    }
}

/// A text view that draws a bar in the margin beside given lines and tells when it has the focus.
final class MarkedTextView: NSTextView {
    /// Lines counted from 0 by their line feeds, as the conversion counts them.
    var markedLines: [Int] = [] {
        didSet { if markedLines != oldValue { markedRanges = nil } }
    }
    var focusChanged: (Bool) -> Void = { _ in }
    /// Where the marked lines are in the text, found once for each text.
    private var markedRanges: [NSRange]?

    override var string: String {
        didSet { markedRanges = nil }
    }

    override func didChangeText() {
        super.didChangeText()
        markedRanges = nil
    }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { focusChanged(true) }
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { focusChanged(false) }
        return resigned
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard !markedLines.isEmpty, let layoutManager, let textContainer else { return }
        let ranges = markedRanges ?? Self.ranges(ofLines: markedLines, in: string as NSString)
        markedRanges = ranges
        let origin = textContainerOrigin
        let shown = layoutManager.characterRange(
            forGlyphRange: layoutManager.glyphRange(forBoundingRect: rect.offsetBy(dx: -origin.x, dy: -origin.y), in: textContainer),
            actualGlyphRange: nil)
        NSColor(Theme.muted).withAlphaComponent(0.7).setFill()
        for range in ranges where NSIntersectionRange(range, shown).length > 0 {
            let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            let box = layoutManager.boundingRect(forGlyphRange: glyphs, in: textContainer)
            let bar = NSRect(x: 2, y: box.minY + origin.y + 1, width: 3, height: box.height - 2)
            if bar.intersects(rect) { NSBezierPath(roundedRect: bar, xRadius: 1.5, yRadius: 1.5).fill() }
        }
    }

    /// The ranges of the given lines, without their line ends. Lines end where the conversion
    /// ends them (`TextLines`).
    static func ranges(ofLines lines: [Int], in text: NSString) -> [NSRange] {
        guard let last = lines.max() else { return [] }
        let wanted = Set(lines)
        var ranges: [NSRange] = []
        var line = 0
        var start = 0
        var index = 0
        let length = text.length
        while index <= length, line <= last {
            let unit = index < length ? text.character(at: index) : 0x0A
            guard TextLines.endsLine(UInt32(unit)) else {
                index += 1
                continue
            }
            if wanted.contains(line), index > start { ranges.append(NSRange(location: start, length: index - start)) }
            // A carriage return and the line feed after it are one ending.
            index += unit == 0x0D && index + 1 < length && text.character(at: index + 1) == 0x0A ? 2 : 1
            start = index
            line += 1
        }
        return ranges
    }
}
