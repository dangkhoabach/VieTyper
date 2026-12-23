import AppKit
import SwiftUI
import VieTyperCore

/// A field to try VieTyper in. The app's own copy of the engine types here, so it works before
/// the input method is installed and whatever input source is in use.
struct TryItBench: View {
    let session: BenchSession
    let method: TypingMethod

    @State private var isFocused = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// As many key caps as fit beside the word in the smallest window.
    private static let shownKeys = 12

    private var example: (keys: String, word: String) {
        method == .vni ? ("vie65t", "việt") : ("vieejt", "việt")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(title: "Try it")
            VStack(alignment: .leading, spacing: 0) {
                field
                Theme.line.frame(height: 1)
                HStack(spacing: 12) {
                    Text("Typed by VieTyper's own engine, whatever input source is in use. Nothing typed here is kept.")
                        .font(.system(size: 12)).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Clear") { session.clear() }
                        .quietButton()
                        .disabled(session.isEmpty)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
            }
            .cardSurface()
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .strokeBorder(Theme.accentText, lineWidth: 2)
                    .opacity(isFocused ? 1 : 0)
                    .allowsHitTesting(false))
        }
    }

    private var field: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: session.sentence.isEmpty ? " " : session.sentence)
                .font(.system(size: 15))
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
                .truncationMode(.head)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .center, spacing: 3) {
                if session.word.isEmpty, session.isEmpty, !isFocused {
                    Text("Click here and type")
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.muted)
                } else {
                    Text(verbatim: session.word)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    if isFocused { caret }
                }
            }
            .frame(height: 42, alignment: .leading)
            keysRow.frame(height: 26, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .overlay(BenchKeyCatcher(onKey: { session.press($0) }, onFocus: { isFocused = $0 }))
    }

    /// The keys of the word being typed; before the first key, an example to follow.
    @ViewBuilder
    private var keysRow: some View {
        if session.keys.isEmpty {
            if session.isEmpty {
                HStack(spacing: 8) {
                    Text("For example").font(.system(size: 12)).foregroundStyle(Theme.muted)
                    KeyCaps(keys: example.keys.map(String.init), size: 22)
                    Image(systemName: "arrow.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                    Text(verbatim: example.word).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.accentText)
                }
            } else {
                Text("Type the next word. Return starts over.").font(.system(size: 12)).foregroundStyle(Theme.muted)
            }
        } else {
            HStack(spacing: 8) {
                if session.keys.count > Self.shownKeys {
                    Text(verbatim: "…").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.muted)
                }
                KeyCaps(keys: Array(session.keys.suffix(Self.shownKeys)), size: 22)
                Image(systemName: "arrow.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
                Text(verbatim: session.word).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.accentText)
            }
        }
    }

    /// Blinks only while the field has the keyboard; still under Reduce Motion.
    @ViewBuilder
    private var caret: some View {
        let bar = RoundedRectangle(cornerRadius: 1).fill(Theme.accentText).frame(width: 2.5, height: 34)
        if reduceMotion {
            bar
        } else {
            TimelineView(.periodic(from: .now, by: 0.55)) { context in
                bar.opacity(Int(context.date.timeIntervalSinceReferenceDate / 0.55) % 2 == 0 ? 1 : 0)
            }
        }
    }
}

/// Takes the keys for the try-it field straight from the window. It never asks the input context,
/// so the system's input source has no part in what is typed here.
private struct BenchKeyCatcher: NSViewRepresentable {
    let onKey: (Key) -> Void
    let onFocus: (Bool) -> Void

    func makeNSView(context: Context) -> KeyView {
        let view = KeyView()
        view.onKey = onKey
        view.onFocus = onFocus
        return view
    }

    func updateNSView(_ view: KeyView, context: Context) {
        view.onKey = onKey
        view.onFocus = onFocus
    }

    final class KeyView: NSView {
        var onKey: ((Key) -> Void)?
        var onFocus: ((Bool) -> Void)?

        override var acceptsFirstResponder: Bool { true }
        override var canBecomeKeyView: Bool { true }

        override init(frame: NSRect) {
            super.init(frame: frame)
            setAccessibilityElement(true)
            setAccessibilityRole(.textField)
            setAccessibilityLabel(String(localized: "Try typing Vietnamese here", bundle: AppLocale.bundle))
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func mouseDown(with event: NSEvent) {
            window?.makeFirstResponder(self)
        }

        override func keyDown(with event: NSEvent) {
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            // Shift-Tab leaves the field, so the keyboard alone can get out of it.
            if event.keyCode == 48, modifiers.contains(.shift) {
                window?.selectPreviousKeyView(self)
                return
            }
            // Arrows and the like mean nothing in a line whose caret is always at its end; passing
            // them up the responder chain would only make the Mac beep.
            let key = Key(event)
            if key != .other { onKey?(key) }
        }

        override func becomeFirstResponder() -> Bool {
            onFocus?(true)
            return true
        }

        override func resignFirstResponder() -> Bool {
            onFocus?(false)
            return true
        }
    }
}
