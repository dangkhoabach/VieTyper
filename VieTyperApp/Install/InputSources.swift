import AppKit
import Carbon

/// The system's list of keyboard input sources, and VieTyper's place in it.
@MainActor
enum InputSources {
    static let inputMethodID = "com.dangkhoabach.inputmethod.vietyper"

    /// Where the system looks for a user's own input methods.
    nonisolated static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Input Methods")
    }

    nonisolated static var installedBundle: URL { folder.appendingPathComponent("VieTyperIM.app") }

    /// The input method as the system knows it, whether or not the user has turned it on.
    static func inputMethod() -> TISInputSource? {
        let filter = [kTISPropertyInputSourceID as String: inputMethodID] as CFDictionary
        let sources = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource]
        return sources?.first
    }

    static var isEnabled: Bool {
        if asksNewProcess { return askNewProcess("enabled") }
        return inputMethod().map { flag($0, kTISPropertyInputSourceIsEnabled) } ?? false
    }

    static var isSelected: Bool {
        if asksNewProcess { return askNewProcess("selected") }
        return inputMethod().map { flag($0, kTISPropertyInputSourceIsSelected) } ?? false
    }

    /// The identifier of the source in use now, so that it can be put back.
    static var currentID: String? {
        guard let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return string(current, kTISPropertyInputSourceID)
    }

    /// Makes the system read the input method at `bundle`. No logout is needed afterwards.
    @discardableResult
    static func register(_ bundle: URL = installedBundle) -> Bool {
        if asksNewProcess { return askNewProcess("register", bundle.path) }
        return TISRegisterInputSource(bundle as CFURL) == noErr
    }

    @discardableResult
    static func enable() -> Bool {
        if asksNewProcess { return askNewProcess("enable") }
        guard let source = inputMethod() else { return false }
        return TISEnableInputSource(source) == noErr
    }

    @discardableResult
    static func disable() -> Bool {
        if asksNewProcess { return askNewProcess("disable") }
        guard let source = inputMethod() else { return false }
        return TISDisableInputSource(source) == noErr
    }

    @discardableResult
    static func select(_ id: String = inputMethodID) -> Bool {
        if asksNewProcess, id == inputMethodID { return askNewProcess("select") }
        let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
        guard let source = (TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource])?.first else {
            return false
        }
        return TISSelectInputSource(source) == noErr
    }

    /// Switches to the user's first plain keyboard layout, for the moments the input method is away.
    @discardableResult
    static func selectKeyboardLayout() -> Bool {
        let filter = [
            kTISPropertyInputSourceType as String: kTISTypeKeyboardLayout as String,
            kTISPropertyInputSourceIsSelectCapable as String: true,
        ] as CFDictionary
        guard let layout = (TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource])?.first else {
            return false
        }
        return TISSelectInputSource(layout) == noErr
    }

    /// Stops the running input method so that the system starts the copy now on disk.
    static func stopRunningInputMethod() {
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: inputMethodID) {
            app.forceTerminate()
        }
    }

    /// Starts the input method at `bundle` without bringing anything forward. The system starts
    /// it by itself the next time a key needs it, but not right after a first install.
    static func startInputMethod(at bundle: URL = installedBundle) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.addsToRecentItems = false
        NSWorkspace.shared.openApplication(at: bundle, configuration: configuration)
    }

    /// The version of the bundle at `url`, as its Info.plist states it.
    nonisolated static func version(of url: URL = installedBundle) -> (version: String, build: String)? {
        let plist = url.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let version = info["CFBundleShortVersionString"] as? String
        else { return nil }
        return (version, info["CFBundleVersion"] as? String ?? version)
    }

    /// Copies the input method into place, replacing an older copy, and registers it.
    static func install(from source: URL) throws {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let wasSelected = isSelected
        if wasSelected { selectKeyboardLayout() }
        stopRunningInputMethod()
        if files.fileExists(atPath: installedBundle.path) { try files.removeItem(at: installedBundle) }
        try files.copyItem(at: source, to: installedBundle)
        register()
        if wasSelected { select() }
    }

    static func uninstall() throws {
        if isSelected { selectKeyboardLayout() }
        disable()
        stopRunningInputMethod()
        let files = FileManager.default
        if files.fileExists(atPath: installedBundle.path) { try files.removeItem(at: installedBundle) }
    }

    // MARK: - A process started for one request

    /// True once this process has seen the Mac without the input method's bundle: at launch
    /// before a first install, or after the bundle went away. From then on macOS shows this
    /// process the source as it was at that moment: installed and turned on, it cannot be
    /// selected from here and never reads as selected, and after a removal it stays "off" for
    /// good. A process started afterwards sees it as it is (measured on macOS 27.3). So every
    /// question and request about the input method is then passed to a copy of this app started
    /// for it.
    static var asksNewProcess = false

    private static let requestFlag = "--input-source"

    /// Answers `VieTyper --input-source <request> [bundle]` through the exit status and never
    /// returns; returns at once on an ordinary launch. Called first thing in `main`.
    static func answerIfStartedForOneRequest() {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: requestFlag), index + 1 < arguments.count else { return }
        let done: Bool
        switch arguments[index + 1] {
        case "enabled": done = isEnabled
        case "selected": done = isSelected
        case "register": done = index + 2 < arguments.count && register(URL(fileURLWithPath: arguments[index + 2]))
        case "enable": done = enable()
        case "disable": done = disable()
        case "select": done = select()
        default: done = false
        }
        exit(done ? 0 : 1)
    }

    private static func askNewProcess(_ request: String, _ argument: String? = nil) -> Bool {
        guard let executable = Bundle.main.executableURL else { return false }
        let process = Process()
        process.executableURL = executable
        process.arguments = [requestFlag, request] + (argument.map { [$0] } ?? [])
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    private static func flag(_ source: TISInputSource, _ key: CFString) -> Bool {
        guard let pointer = TISGetInputSourceProperty(source, key) else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(pointer).takeUnretainedValue())
    }

    private static func string(_ source: TISInputSource, _ key: CFString) -> String? {
        guard let pointer = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
    }
}
