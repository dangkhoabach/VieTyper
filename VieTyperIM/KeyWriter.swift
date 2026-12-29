import Cocoa
import VieTyperCore

/// Sends keys to the application that has the keyboard, for one whose text cannot be replaced:
/// a Windows program run by Wine. macOS lets a program send keys only when the user has allowed
/// it under Privacy & Security: Accessibility, or System & App Protection Override from
/// macOS 27.3. Used on the main thread only.
final class KeyWriter: @unchecked Sendable {
    static let shared = KeyWriter()

    private var relay = KeyRelay()
    private var alarm: DispatchWorkItem?
    private var asked = false
    private var pointerMonitor: Any?

    /// Whether macOS lets the input method send keys. Asked each time, since the user can give
    /// the permission and take it away while the input method runs.
    var isAllowed: Bool { AXIsProcessTrusted() || CGPreflightPostEventAccess() }

    /// Whether macOS lets the input method send keys to `application`, a bundle identifier. From
    /// macOS 27.3 the user can allow it for some applications only, and `isAllowed` is true as
    /// soon as there is one of them.
    func isAllowed(in application: String) -> Bool {
        guard isAllowed else { return false }
        guard !application.isEmpty, let option = KeyWriter.applicationOption else { return true }
        return AXIsProcessTrustedWithOptions([option: application] as CFDictionary)
    }

    /// `kAXTrustedCheckOptionTargetBundleIdentifier`, which macOS 27.3 added. Looked up by name
    /// while running, so this builds with an older SDK, and is nil on an older macOS.
    private static let applicationOption: String? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "kAXTrustedCheckOptionTargetBundleIdentifier") else { return nil }
        return symbol.assumingMemoryBound(to: CFString?.self).pointee as String?
    }()

    /// Has macOS note that the input method asked. Up to macOS 27.2 it shows its request and
    /// lists the input method under Accessibility. From 27.3 it shows nothing, and offers the
    /// input method under Recently Requested for the user to add. By itself the input method
    /// asks once each time it runs; the app's button asks `again`.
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

    /// Says what to do with a key that the application handed over. See `KeyRelay`.
    func receive(_ event: NSEvent) -> KeyRelay.Answer {
        guard !relay.isIdle else { return .typed }
        let answer = relay.receive(KeyWriter.press(of: event), at: ProcessInfo.processInfo.systemUptime)
        follow()
        return answer
    }

    /// Replaces the last `count` characters with `text`, and sends `key` again behind it when given.
    func rewrite(last count: Int, with text: String, thenAgain key: NSEvent?) {
        relay.begin(backspaces: count, text: text, thenAgain: key.map(KeyWriter.press), at: ProcessInfo.processInfo.systemUptime)
        follow()
    }

    private static func press(of event: NSEvent) -> KeyRelay.Press {
        let flags = event.modifierFlags
        return KeyRelay.Press(
            code: event.keyCode, shift: flags.contains(.shift),
            isShortcut: !flags.isDisjoint(with: [.command, .option]), flags: flags.rawValue)
    }

    /// Sends what the relay wants sent, and wakes it when it wants to be woken.
    private func follow() {
        for key in relay.outbox { send(key) }
        relay.outbox = []
        alarm?.cancel()
        alarm = nil
        guard let due = relay.due else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            relay.wake(at: ProcessInfo.processInfo.systemUptime)
            follow()
        }
        alarm = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, due - ProcessInfo.processInfo.systemUptime), execute: work)
    }

    /// Presses a key. One the user typed is made anew from its key and its modifier keys: an event
    /// that came through InputMethodKit cannot be sent. With the others the modifier keys stay as
    /// they are held, since Wine reads them from every key it is sent.
    private func send(_ key: KeyRelay.Press) {
        let flags = key.flags.map { CGEventFlags(rawValue: UInt64($0)) } ?? CGEventSource.flagsState(.combinedSessionState)
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key.code, keyDown: down) else { continue }
            event.flags = flags
            event.post(tap: .cgSessionEventTap)
        }
    }
}
