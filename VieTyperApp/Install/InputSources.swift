import AppKit
import Carbon

/// The system's list of keyboard input sources, and VieTyper's place in it.
enum InputSources {
    static let inputMethodID = "com.dangkhoabach.inputmethod.vietyper"

    /// Where the system looks for a user's own input methods.
    static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Input Methods")
    }

    static var installedBundle: URL { folder.appendingPathComponent("VieTyperIM.app") }

    /// The input method as the system knows it, whether or not the user has turned it on.
    static func inputMethod() -> TISInputSource? {
        let filter = [kTISPropertyInputSourceID as String: inputMethodID] as CFDictionary
        let sources = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource]
        return sources?.first
    }

    static var isEnabled: Bool { inputMethod().map { flag($0, kTISPropertyInputSourceIsEnabled) } ?? false }
    static var isSelected: Bool { inputMethod().map { flag($0, kTISPropertyInputSourceIsSelected) } ?? false }

    /// The identifier of the source in use now, so that it can be put back.
    static var currentID: String? {
        guard let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return string(current, kTISPropertyInputSourceID)
    }

    /// Makes the system read the input method at `bundle`. No logout is needed afterwards.
    @discardableResult
    static func register(_ bundle: URL = installedBundle) -> Bool {
        TISRegisterInputSource(bundle as CFURL) == noErr
    }

    @discardableResult
    static func enable() -> Bool {
        guard let source = inputMethod() else { return false }
        return TISEnableInputSource(source) == noErr
    }

    @discardableResult
    static func disable() -> Bool {
        guard let source = inputMethod() else { return false }
        return TISDisableInputSource(source) == noErr
    }

    @discardableResult
    static func select(_ id: String = inputMethodID) -> Bool {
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
    static func version(of url: URL = installedBundle) -> (version: String, build: String)? {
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

    private static func flag(_ source: TISInputSource, _ key: CFString) -> Bool {
        guard let pointer = TISGetInputSourceProperty(source, key) else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(pointer).takeUnretainedValue())
    }

    private static func string(_ source: TISInputSource, _ key: CFString) -> String? {
        guard let pointer = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
    }
}
