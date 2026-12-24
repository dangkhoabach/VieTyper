import Cocoa
import VieTyperCore

/// Sends keys to the application that has the keyboard, for one whose text cannot be replaced:
/// a Windows program run by Wine. macOS lets a program send keys only when the user has allowed
/// it under Privacy & Security, Accessibility. Used on the main thread only.
final class KeyWriter: @unchecked Sendable {
    static let shared = KeyWriter()

    private static let backspace: CGKeyCode = 51
    /// F20 stands for the text of a rewrite. No keyboard Apple sells has the key, and Wine hands
    /// it to the input method like any other.
    private static let textKey: CGKeyCode = 90

    private var relay = KeyRelay()
    private var asked = false
    private var pointerMonitor: Any?

    /// Whether macOS lets the input method send keys. Asked each time, since the user can give
    /// the permission and take it away while the input method runs.
    var isAllowed: Bool { AXIsProcessTrusted() || CGPreflightPostEventAccess() }

    /// Has macOS ask the user and list the input method under Accessibility. By itself the input
    /// method asks once each time it runs; the app's button asks `again`.
    func askToBeAllowed(again: Bool = false) {
        guard again || !asked else { return }
        asked = true
        CGRequestPostEventAccess()
    }

    /// Tells the app, which shows it next to the switch.
    func announce() {
        DistributedNotificationCenter.default().postNotificationName(
            .init(Messages.keysPermission),
            object: isAllowed ? Messages.allowed : Messages.notAllowed,
            userInfo: nil, deliverImmediately: true)
    }

    /// A word typed with keys cannot be checked against the application, so a press of the
    /// pointer, which may move the caret, ends it.
    func watchPointer() {
        guard pointerMonitor == nil else { return }
        pointerMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { _ in
            Session.shared.active?.pointerPressed()
        }
    }

    /// Says what a key that the application handed over is. See `KeyRelay`.
    func receive(_ event: NSEvent) -> KeyRelay.Verdict {
        relay.receive(
            isBackspace: event.keyCode == KeyWriter.backspace,
            isTextKey: event.keyCode == KeyWriter.textKey,
            at: ProcessInfo.processInfo.systemUptime)
    }

    /// Sends `count` Backspace keys, the key that stands for `text`, and `key` again when given.
    func rewrite(last count: Int, with text: String, thenAgain key: NSEvent?) {
        relay.begin(backspaces: count, text: text, at: ProcessInfo.processInfo.systemUptime)
        for _ in 0..<count { press(KeyWriter.backspace) }
        if !text.isEmpty { press(KeyWriter.textKey) }
        if let key { send(again: key) }
    }

    /// Sends a key the user typed once more, behind the keys already sent. It is made anew from
    /// its key and its modifier keys: an event that came through InputMethodKit cannot be sent.
    func send(again event: NSEvent) {
        press(event.keyCode, holding: CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue)))
    }

    /// The modifier keys stay as they are held unless others are given: Wine reads them from
    /// every key it is sent.
    private func press(_ key: CGKeyCode, holding flags: CGEventFlags? = nil) {
        let held = flags ?? CGEventSource.flagsState(.combinedSessionState)
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down) else { continue }
            event.flags = held
            event.post(tap: .cgSessionEventTap)
        }
    }
}
