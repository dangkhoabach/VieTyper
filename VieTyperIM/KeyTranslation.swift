import Cocoa
import VieTyperCore

extension Key {
    /// What a key press means to the composer. Shortcuts and navigation keys are `other`: they end
    /// the word and go to the application untouched.
    init(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if modifiers.contains(.command) {
            self = .other
            return
        }
        switch event.keyCode {
        case 51:
            // Backspace alone removes a letter; with Option or Control it removes more, which is
            // the application's business.
            self = modifiers.isDisjoint(with: [.option, .control]) ? .backspace : .other
            return
        case 36, 76:
            self = .control("\r")
            return
        case 48:
            self = modifiers.contains(.shift) ? .other : .control("\t")
            return
        case 53:
            self = .control("\u{1B}")
            return
        default:
            break
        }
        guard let characters = event.characters, characters.count == 1, let character = characters.first else {
            self = .other
            return
        }
        let scalars = character.unicodeScalars
        if modifiers.contains(.control) {
            // Control-C and its kind arrive as the control character itself.
            self = scalars.count == 1 && scalars.first!.value < 0x20 ? .control(character) : .other
            return
        }
        guard !character.isNewline,
              scalars.allSatisfy({ $0.value >= 0x20 && $0.value != 0x7F && !(0xF700...0xF8FF).contains($0.value) })
        else {
            self = .other
            return
        }
        self = .character(character)
    }
}

extension Shortcut {
    /// The modifier keys of the shortcut, as an event reports them.
    var flags: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if command { flags.insert(.command) }
        if control { flags.insert(.control) }
        if option { flags.insert(.option) }
        if shift { flags.insert(.shift) }
        return flags
    }
}

extension ModifierKeys {
    init(_ flags: NSEvent.ModifierFlags) {
        self = []
        if flags.contains(.command) { insert(.command) }
        if flags.contains(.control) { insert(.control) }
        if flags.contains(.option) { insert(.option) }
        if flags.contains(.shift) { insert(.shift) }
    }
}
