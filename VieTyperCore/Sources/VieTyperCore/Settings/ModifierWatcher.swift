/// The modifier keys a shortcut can be made of.
public struct ModifierKeys: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let command = ModifierKeys(rawValue: 1)
    public static let control = ModifierKeys(rawValue: 2)
    public static let option = ModifierKeys(rawValue: 4)
    public static let shift = ModifierKeys(rawValue: 8)
}

extension Shortcut {
    public var modifiers: ModifierKeys {
        var keys: ModifierKeys = []
        if command { keys.insert(.command) }
        if control { keys.insert(.control) }
        if option { keys.insert(.option) }
        if shift { keys.insert(.shift) }
        return keys
    }
}

extension PlainWordKey {
    /// The modifier key, or nil when the key is off.
    public var modifiers: ModifierKeys? {
        switch self {
        case .off: nil
        case .option: .option
        case .command: .command
        case .control: .control
        }
    }
}

/// Watches the modifier keys for the two things they can do on their own: a shortcut made of
/// modifier keys alone, and the key that leaves a word plain.
///
/// Pressing modifier keys arms an action; letting go fires it, unless another key was pressed in
/// between. Pressing one more modifier arms whatever the new set stands for, or nothing.
public struct ModifierWatcher: Sendable {
    public enum Action: Sendable {
        case toggleLanguage, leaveWordPlain
    }

    /// The modifier keys that switch between Vietnamese and English, when that shortcut has no
    /// other key.
    public var toggleKeys: ModifierKeys?
    /// The key that leaves the word being typed plain.
    public var plainWordKeys: ModifierKeys?

    /// The longest the plain-word key may be held and still count as a tap, in seconds. A key
    /// held for a click or a drag is held longer.
    public static let tapTime = 0.4

    private var armed: Action?
    private var armedAt = 0.0
    private var held: ModifierKeys = []

    public init(toggleKeys: ModifierKeys? = nil, plainWordKeys: ModifierKeys? = nil) {
        self.toggleKeys = toggleKeys
        self.plainWordKeys = plainWordKeys
    }

    /// Call when the set of modifier keys held down changes. `time` is in seconds on any clock.
    /// Returns the action to carry out now, if any.
    public mutating func modifiersChanged(to keys: ModifierKeys, at time: Double) -> Action? {
        defer { held = keys }
        guard keys.isStrictSubset(of: held) else {
            if let toggleKeys, keys == toggleKeys {
                armed = .toggleLanguage
            } else if let plainWordKeys, keys == plainWordKeys {
                armed = .leaveWordPlain
                armedAt = time
            } else {
                armed = nil
            }
            return nil
        }
        // A key was let go. Only the first release counts: letting go of the rest does nothing.
        defer { armed = nil }
        switch armed {
        case .toggleLanguage:
            return .toggleLanguage
        case .leaveWordPlain:
            return keys.isEmpty && time - armedAt < ModifierWatcher.tapTime ? .leaveWordPlain : nil
        case nil:
            return nil
        }
    }

    /// Call when any other key is pressed: the modifier keys are being used for something else.
    public mutating func keyPressed() {
        armed = nil
    }

    /// Call when the keyboard goes to another text field: keys held now were not pressed here.
    public mutating func reset() {
        armed = nil
        held = []
    }
}
