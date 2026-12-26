import AppKit
import SwiftUI
import VieTyperCore

/// The row that shows a shortcut as key caps and records a new one.
struct ShortcutRecorderRow: View {
    @Binding var shortcut: Shortcut
    /// The shortcut needs a key: modifier keys alone are refused.
    var requiresKey = false
    /// A shortcut already in use for something else, which is refused.
    var taken: Shortcut?
    /// Told when the row starts and stops listening to the keyboard.
    var recordingChanged: (Bool) -> Void = { _ in }

    @State private var isRecording = false
    @State private var held = Shortcut()
    @State private var wasRefused = false
    @State private var wasReserved = false

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Keys").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.text)
                Group {
                    if wasRefused {
                        Text(refusal).foregroundStyle(Theme.warning)
                    } else if isRecording {
                        Text("Press the keys, then let go. Esc cancels.").foregroundStyle(Theme.muted)
                    } else {
                        Text(rule).foregroundStyle(Theme.muted)
                    }
                }
                .font(.system(size: 12))
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)

            if isRecording {
                if held.hasModifier {
                    KeyCaps(keys: held.keyCaps)
                } else {
                    Text("Press keys…").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.accentText)
                }
                Button("Cancel") { stop() }.quietButton()
            } else {
                if shortcut.isUsable {
                    KeyCaps(keys: shortcut.keyCaps)
                } else {
                    Text("Not set").font(.system(size: 13)).foregroundStyle(Theme.muted)
                }
                Button("Record…") {
                    wasRefused = false
                    wasReserved = false
                    isRecording = true
                }
                .quietButton()
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 50)
        .background {
            if isRecording {
                ShortcutCatcher(requiresKey: requiresKey, taken: taken) { outcome, heldNow in
                    held = heldNow
                    switch outcome {
                    case .recorded(let recorded):
                        shortcut = recorded
                        stop()
                    case .refused:
                        wasRefused = true
                        wasReserved = false
                    case .reserved:
                        wasRefused = true
                        wasReserved = true
                    case .cancelled:
                        stop()
                    case nil:
                        break
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .onChange(of: isRecording) { _, now in recordingChanged(now) }
        .onDisappear { if isRecording { recordingChanged(false) } }
    }

    /// What makes a shortcut, and the same said after one was refused.
    private var rule: LocalizedStringKey {
        requiresKey ? "A key together with ⌃, ⌥ or ⌘." : "Two or more of ⌃ ⌥ ⇧ ⌘ alone, or a key together with ⌃, ⌥ or ⌘."
    }

    private var refusal: LocalizedStringKey {
        if wasReserved { return "⌘A, ⌘C, ⌘V, ⌘X and ⌘Z belong to every app. Choose other keys." }
        return requiresKey
            ? "Use a key together with ⌃, ⌥ or ⌘ that is not the shortcut for Vietnamese and English."
            : taken == nil
                ? "Use two or more of ⌃ ⌥ ⇧ ⌘ alone, or a key together with ⌃, ⌥ or ⌘."
                : "Use two or more of ⌃ ⌥ ⇧ ⌘ alone, or a key together with ⌃, ⌥ or ⌘, that is not the shortcut for converting text."
    }

    private func stop() {
        isRecording = false
        held = Shortcut()
        wasRefused = false
        wasReserved = false
    }
}

/// Holds the keyboard while a shortcut is recorded and passes what is pressed through
/// `ShortcutCapture`.
private struct ShortcutCatcher: NSViewRepresentable {
    var requiresKey = false
    var taken: Shortcut?
    let report: (ShortcutCapture.Outcome?, Shortcut) -> Void

    func makeNSView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.capture.requiresKey = requiresKey
        view.capture.taken = taken
        view.report = report
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return view
    }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.report = report
    }

    final class CatcherView: NSView {
        var report: ((ShortcutCapture.Outcome?, Shortcut) -> Void)?
        var capture = ShortcutCapture()

        override var acceptsFirstResponder: Bool { true }

        override func flagsChanged(with event: NSEvent) {
            let outcome = capture.modifiersChanged(to: Shortcut(event.modifierFlags))
            report?(outcome, capture.held)
        }

        override func keyDown(with event: NSEvent) {
            guard !event.isARepeat else { return }
            let outcome = capture.keyPressed(event.keyCode, modifiers: Shortcut(event.modifierFlags))
            report?(outcome, capture.held)
        }

        /// A key with ⌘ would otherwise go to the menu bar first.
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard window?.firstResponder === self, event.type == .keyDown else { return false }
            keyDown(with: event)
            return true
        }

        /// Clicking elsewhere ends the recording.
        override func resignFirstResponder() -> Bool {
            report?(.cancelled, Shortcut())
            return true
        }
    }
}

extension Shortcut {
    /// The modifier keys an event reports, with no key.
    init(_ flags: NSEvent.ModifierFlags) {
        let flags = flags.intersection(.deviceIndependentFlagsMask)
        self.init(command: flags.contains(.command), control: flags.contains(.control),
                  option: flags.contains(.option), shift: flags.contains(.shift))
    }
}
