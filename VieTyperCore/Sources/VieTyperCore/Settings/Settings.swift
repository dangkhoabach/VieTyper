import Foundation

/// How one application is treated.
public struct AppRule: Codable, Equatable, Sendable {
    public enum Output: String, Codable, Sendable, CaseIterable {
        case automatic, direct, composition, terminal
    }

    public enum Language: String, Codable, Sendable, CaseIterable {
        /// Vietnamese or English as it was last left in this application.
        case remember
        case vietnamese
        /// Never Vietnamese here: the application is on the exclusion list.
        case english
    }

    public var output = Output.automatic
    public var language = Language.remember

    public init(output: Output = .automatic, language: Language = .remember) {
        self.output = output
        self.language = language
    }

    public var isDefault: Bool { self == AppRule() }
}

/// A key press that switches between Vietnamese and English.
public struct Shortcut: Codable, Equatable, Sendable {
    /// The key, or nil for a shortcut made of modifier keys alone.
    public var keyCode: UInt16?
    public var command = false
    public var control = false
    public var option = false
    public var shift = false

    public init(keyCode: UInt16? = nil, command: Bool = false, control: Bool = false, option: Bool = false, shift: Bool = false) {
        self.keyCode = keyCode
        self.command = command
        self.control = control
        self.option = option
        self.shift = shift
    }

    public static let controlShift = Shortcut(control: true, shift: true)

    public var hasModifier: Bool { command || control || option || shift }
    /// A lone key or a lone modifier would fire while typing, so neither is a shortcut. Nor are
    /// the keys every application edits text with: the input method sees a key first, and would
    /// take them away from all of them.
    public var isUsable: Bool {
        let modifiers = [command, control, option, shift].filter { $0 }.count
        return keyCode == nil ? modifiers >= 2 : (command || control || option) && !isEditingKey
    }

    /// ⌘A, ⌘C, ⌘V, ⌘X, ⌘Z and ⇧⌘Z: select all, copy, paste, cut, undo and redo. The key codes
    /// are those of the layout VieTyper types with.
    public var isEditingKey: Bool {
        guard let keyCode, command, !control, !option else { return false }
        return shift ? keyCode == 6 : [0, 8, 9, 7, 6].contains(keyCode)
    }
}

/// A modifier key that, pressed and let go on its own, turns the word being typed back into the
/// keys as they were typed and leaves the rest of that word alone.
public enum PlainWordKey: String, Codable, CaseIterable, Sendable {
    case off, option, command, control
}

/// Everything the user can set. The app writes it as JSON; the input method reads it.
public struct Settings: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version = Settings.currentVersion
    public var method = TypingMethod.telex
    public var modernTonePlacement = true
    public var checksSpelling = true
    public var restoresNonVietnamese = true
    /// After a doubled key took a mark back, a dictionary decides whether the short or the long
    /// spelling is the English word ("issue", not "isue").
    public var consultsDictionary = true
    public var allowsExtraOnsets = false
    public var editsExistingWords = true
    /// Vietnamese or English is remembered for each application instead of once for all.
    public var remembersLanguagePerApp = false
    public var toggleShortcutEnabled = true
    public var toggleShortcut = Shortcut.controlShift
    /// A label on the screen says Vietnamese or English each time the language changes.
    public var showsLanguageIndicator = true
    public var plainWordKey = PlainWordKey.off
    /// An application that reports nothing about its text, a Windows program run by Wine, is
    /// typed in with keys: the input method sends Backspace and the letters again. It needs the
    /// Accessibility permission, so it is off until the user turns it on.
    public var typesWithKeys = false
    public var macrosEnabled = true
    public var macrosMatchCase = false
    public var macros: [Macro] = []
    /// A shortcut converts the selected text from an old encoding to Unicode where it stands.
    /// Off and without keys until the user sets it: a shortcut nobody chose would take a key
    /// away from some application.
    public var convertShortcutEnabled = false
    public var convertShortcut = Shortcut()
    /// The font encoding a selection too short to tell is read in. Nil leaves it as it is.
    public var convertShortSelectionSource: VietCharset?
    /// Rules by bundle identifier. An application without a rule gets the defaults.
    public var apps: [String: AppRule] = [:]
    /// Overrides the output mode for every application. For measuring; not shown in the app.
    public var forcedOutput: OutputMode?

    public init() {}

    /// Keys that are missing keep their defaults, so a file written by an older version still loads.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? values.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        let defaults = Settings()
        version = value(.version, defaults.version)
        method = value(.method, defaults.method)
        modernTonePlacement = value(.modernTonePlacement, defaults.modernTonePlacement)
        checksSpelling = value(.checksSpelling, defaults.checksSpelling)
        restoresNonVietnamese = value(.restoresNonVietnamese, defaults.restoresNonVietnamese)
        consultsDictionary = value(.consultsDictionary, defaults.consultsDictionary)
        allowsExtraOnsets = value(.allowsExtraOnsets, defaults.allowsExtraOnsets)
        editsExistingWords = value(.editsExistingWords, defaults.editsExistingWords)
        remembersLanguagePerApp = value(.remembersLanguagePerApp, defaults.remembersLanguagePerApp)
        toggleShortcutEnabled = value(.toggleShortcutEnabled, defaults.toggleShortcutEnabled)
        toggleShortcut = value(.toggleShortcut, defaults.toggleShortcut)
        showsLanguageIndicator = value(.showsLanguageIndicator, defaults.showsLanguageIndicator)
        plainWordKey = value(.plainWordKey, defaults.plainWordKey)
        typesWithKeys = value(.typesWithKeys, defaults.typesWithKeys)
        macrosEnabled = value(.macrosEnabled, defaults.macrosEnabled)
        macrosMatchCase = value(.macrosMatchCase, defaults.macrosMatchCase)
        macros = value(.macros, defaults.macros)
        convertShortcutEnabled = value(.convertShortcutEnabled, defaults.convertShortcutEnabled)
        convertShortcut = value(.convertShortcut, defaults.convertShortcut)
        convertShortSelectionSource = (try? values.decodeIfPresent(VietCharset.self, forKey: .convertShortSelectionSource))
            .flatMap { $0 }.flatMap { $0.isFontEncoding ? $0 : nil }
        apps = value(.apps, defaults.apps)
        forcedOutput = try? values.decodeIfPresent(OutputMode.self, forKey: .forcedOutput)
    }

    public var engineConfig: EngineConfig {
        EngineConfig(
            method: method,
            modernTonePlacement: modernTonePlacement,
            checksSpelling: checksSpelling,
            restoresNonVietnamese: restoresNonVietnamese,
            allowsExtraOnsets: allowsExtraOnsets)
    }

    public var macroTable: MacroTable {
        macrosEnabled ? MacroTable(macros, matchesCase: macrosMatchCase) : MacroTable()
    }

    /// Whether the mode of an application was chosen by the user, here or for measuring.
    public func hasFixedOutput(for bundleID: String) -> Bool {
        forcedOutput != nil || rule(for: bundleID).output != .automatic
    }

    public func rule(for bundleID: String) -> AppRule {
        apps[bundleID] ?? AppRule()
    }

    /// The mode an application is typed in: the measuring override, then the user's rule, then
    /// what is known about that kind of application.
    public func outputMode(for bundleID: String, kind: Hosts.Kind) -> OutputMode {
        if let forcedOutput { return forcedOutput }
        switch rule(for: bundleID).output {
        case .automatic: return Hosts.defaultMode(for: kind, bundleID: bundleID)
        case .direct: return .direct
        case .composition: return .composition
        case .terminal: return .terminal
        }
    }

    public static let directoryName = "com.dangkhoabach.vietyper"

    /// Where the app keeps the settings. The home folder is asked from the user database, not from
    /// Foundation, because a sandboxed process is told its own container instead.
    public static var fileURL: URL {
        var home = NSHomeDirectory()
        if let entry = getpwuid(getuid()), let folder = entry.pointee.pw_dir {
            home = String(cString: folder)
        }
        return URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Application Support/\(directoryName)/settings.json")
    }
}

extension Settings {
    /// Reads the settings file. A missing or unreadable file gives the defaults.
    public static func load(from url: URL = Settings.fileURL) -> Settings {
        guard let data = try? Data(contentsOf: url),
              let settings = try? JSONDecoder().decode(Settings.self, from: data)
        else { return Settings() }
        return settings
    }

    /// Writes the settings file in one step, so that a reader never sees half of it.
    public func save(to url: URL = Settings.fileURL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }
}
