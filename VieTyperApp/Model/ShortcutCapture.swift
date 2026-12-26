import Carbon
import Foundation
import VieTyperCore

extension Shortcut {
    /// The shortcut as key caps: the modifier keys in the order macOS writes them, then the key.
    var keyCaps: [String] {
        var caps: [String] = []
        if control { caps.append("⌃") }
        if option { caps.append("⌥") }
        if shift { caps.append("⇧") }
        if command { caps.append("⌘") }
        if let keyCode { caps.append(KeyNames.name(for: keyCode)) }
        return caps
    }

    /// Only the modifier keys of the shortcut.
    var modifiersOnly: Shortcut {
        Shortcut(command: command, control: control, option: option, shift: shift)
    }

    var modifierCount: Int { [command, control, option, shift].filter { $0 }.count }
}

/// What to write on the key cap of a key.
enum KeyNames {
    private static let named: [UInt16: String] = [
        36: "↩", 76: "⌤", 48: "⇥", 51: "⌫", 53: "Esc", 117: "⌦",
        123: "←", 124: "→", 125: "↓", 126: "↑", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]

    static func name(for keyCode: UInt16) -> String {
        if keyCode == 49 { return String(localized: "Space", bundle: AppLocale.bundle) }
        if let name = named[keyCode] { return name }
        if let letter = character(for: keyCode), !letter.isEmpty { return letter.uppercased() }
        return "#\(keyCode)"
    }

    /// The character the key types on the user's Latin keyboard layout, with no modifier held.
    private static func character(for keyCode: UInt16) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { bytes -> OSStatus in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return OSStatus(paramErr) }
            return UCKeyTranslate(
                layout, keyCode, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, characters.count, &length, &characters)
        }
        guard status == noErr, length > 0 else { return nil }
        let text = String(utf16CodeUnits: characters, count: length)
        return text.allSatisfy({ $0.isLetter || $0.isNumber || $0.isPunctuation || $0.isSymbol }) ? text : nil
    }
}

/// Turns the keys pressed while a shortcut is being recorded into that shortcut.
///
/// Modifier keys alone make a shortcut when they are let go: the most that were held together
/// count. A key makes one at once, with the modifier keys held at that moment.
struct ShortcutCapture {
    enum Outcome: Equatable {
        case recorded(Shortcut)
        /// Not a shortcut the input method could tell from typing. Recording goes on.
        case refused
        /// Keys every application edits text with, such as ⌘V. Recording goes on.
        case reserved
        case cancelled
    }

    /// Modifier keys alone are not taken: the shortcut needs a key.
    var requiresKey = false
    /// A shortcut that is in use for something else and is refused.
    var taken: Shortcut?

    private var most = Shortcut()

    /// The modifier keys held right now, for showing while the user presses them.
    private(set) var held = Shortcut()

    /// The modifier keys changed to `now`.
    mutating func modifiersChanged(to now: Shortcut) -> Outcome? {
        held = now.modifiersOnly
        if held.hasModifier {
            if held.modifierCount >= most.modifierCount { most = held }
            return nil
        }
        defer { most = Shortcut() }
        guard most.hasModifier else { return nil }
        return most.isUsable && !requiresKey && most != taken ? .recorded(most) : .refused
    }

    /// A key went down with the modifier keys of `modifiers` held.
    mutating func keyPressed(_ keyCode: UInt16, modifiers: Shortcut) -> Outcome {
        most = Shortcut()
        if keyCode == 53, !modifiers.hasModifier { return .cancelled }
        var shortcut = modifiers.modifiersOnly
        shortcut.keyCode = keyCode
        if shortcut.isEditingKey { return .reserved }
        return shortcut.isUsable && shortcut != taken ? .recorded(shortcut) : .refused
    }
}
