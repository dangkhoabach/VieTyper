/// What is known about the applications people type in, by bundle identifier.
public enum Hosts {
    /// The kinds of application that need their own way of receiving text.
    public enum Kind: String, Sendable {
        /// A terminal emulator: text goes to a program as a stream of characters.
        case terminal
        /// A Chromium browser or an Electron application. It answers questions about its text
        /// from a copy that can be a moment out of date.
        case chromium
        /// An editor built on the Visual Studio Code editor. Its editor reports the text one
        /// replacement behind, which the composer allows for; the terminal it carries sends what
        /// is typed to a program and cannot take a replacement at all.
        case codeEditor
        /// Everything else, which is tried in `direct` mode and watched.
        case other
    }

    /// Terminal emulators that pass a delete character typed by an input method on to the shell.
    static let terminals: Set<String> = [
        "com.apple.Terminal",
        "com.googlecode.iterm2",
        "net.kovidgoyal.kitty",
        "org.alacritty",
        "com.github.wez.wezterm",
        "com.mitchellh.ghostty",
    ]

    /// Terminals that draw nothing for a composition holding only a word joiner (U+2060) with
    /// the caret before it, and go on passing every key to the input method while it is open.
    /// Measured in Terminal of macOS 27; the others have not been tried.
    static let terminalsTypedInPlace: Set<String> = ["com.apple.Terminal"]

    /// Visual Studio Code and editors made from its source. Only Visual Studio Code itself was
    /// measured (macOS 27: typed in place, its editor takes every word and its terminal garbles
    /// each word that has a mark); the others carry the same editor and terminal.
    static let codeEditorPrefixes: [String] = [
        "com.microsoft.VSCode",
        "com.vscodium",
        "com.visualstudio.code.oss",
        "com.todesktop.230313mzl4w4u92",
        "com.exafunction.windsurf",
    ]

    /// Chromium browsers and well-known Electron applications. An application that is not listed
    /// here is still recognised when its bundle carries the Chromium or Electron framework.
    static let chromiumPrefixes: [String] = [
        "com.google.Chrome",
        "com.microsoft.edgemac",
        "com.brave.Browser",
        "com.vivaldi.Vivaldi",
        "com.operasoftware.Opera",
        "org.chromium.Chromium",
        "company.thebrowser.Browser",
        "com.tinyspeck.slackmacgap",
        "com.hnc.Discord",
        "com.electron.",
        "com.todesktop.",
    ]

    /// The kind of an application. `carriesChromium` is what a look inside its bundle found.
    public static func kind(of bundleID: String, carriesChromium: Bool = false) -> Kind {
        if terminals.contains(bundleID) { return .terminal }
        if codeEditorPrefixes.contains(where: bundleID.hasPrefix) { return .codeEditor }
        if carriesChromium || chromiumPrefixes.contains(where: bundleID.hasPrefix) { return .chromium }
        return .other
    }

    /// The mode an application starts in when the user has not chosen one. A terminal starts
    /// with a composition because it tells the input method nothing about Return, Backspace or
    /// the arrows unless one is open, so letters typed before cannot be replaced safely. Where
    /// a composition can be kept open without anything to see, it is typed in place under one.
    /// A code editor starts in place for the sake of its editor, though the terminal inside it
    /// cannot be typed in place and the input method cannot tell the two apart.
    public static func defaultMode(for kind: Kind, bundleID: String = "") -> OutputMode {
        switch kind {
        case .terminal: terminalsTypedInPlace.contains(bundleID) ? .terminalInPlace : .terminal
        case .codeEditor, .chromium, .other: .direct
        }
    }

    /// Whether an application is moved to its fallback mode, and remembered there, once `direct`
    /// mode gives wrong answers in it. Not a code editor: its terminal gives them, and one word
    /// typed there would put the underline back in its editor.
    public static func fallsBackByItself(_ kind: Kind) -> Bool {
        kind != .codeEditor
    }

    /// Whether an application that left `direct` mode is kept out of it until the next version.
    /// Not a browser or an application built like one: what can be done there depends on the page
    /// in it, so each field is tried in place again.
    public static func remembersFailure(_ kind: Kind) -> Bool {
        kind == .other
    }

    /// Whether the application's answers about the text around the caret can be believed when
    /// a word begins. Chromium keeps a copy that the page's own script does not update (measured
    /// in Microsoft Edge on macOS 27: a field emptied by the page still reported its old text).
    public static func reportsLiveText(_ kind: Kind) -> Bool {
        kind != .chromium && kind != .codeEditor
    }

    /// Whether the application passes every key on to the input method. A terminal keeps
    /// Backspace, Return and the arrows to itself unless a composition is open.
    public static func tellsEveryKey(_ kind: Kind) -> Bool {
        kind != .terminal
    }

    /// The mode an application is moved to when `direct` mode turns out not to work in it.
    public static func fallbackMode(for kind: Kind) -> OutputMode {
        kind == .terminal ? .terminal : .composition
    }
}
