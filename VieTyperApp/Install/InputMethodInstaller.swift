import AppKit

/// What the installer asks of the system's input sources. The app passes the real ones; tests
/// pass a stand-in, so that no test touches the input sources of the Mac it runs on.
@MainActor
protocol InputSourceControl: AnyObject {
    var isEnabled: Bool { get }
    var isSelected: Bool { get }
    @discardableResult func register(_ bundle: URL) -> Bool
    @discardableResult func enable() -> Bool
    @discardableResult func disable() -> Bool
    @discardableResult func selectInputMethod() -> Bool
    @discardableResult func selectKeyboardLayout() -> Bool
    func stopInputMethod()
    func startInputMethod(at bundle: URL)
    /// There is no installed copy: never installed, or deleted by the app or by anyone else.
    func bundleIsMissing()
}

/// The input sources of this Mac.
@MainActor
final class SystemInputSources: InputSourceControl {
    var isEnabled: Bool { InputSources.isEnabled }
    var isSelected: Bool { InputSources.isSelected }
    @discardableResult func register(_ bundle: URL) -> Bool { InputSources.register(bundle) }
    @discardableResult func enable() -> Bool { InputSources.enable() }
    @discardableResult func disable() -> Bool { InputSources.disable() }
    @discardableResult func selectInputMethod() -> Bool { InputSources.select() }
    @discardableResult func selectKeyboardLayout() -> Bool { InputSources.selectKeyboardLayout() }
    func stopInputMethod() { InputSources.stopRunningInputMethod() }
    func startInputMethod(at bundle: URL) { InputSources.startInputMethod(at: bundle) }
    func bundleIsMissing() { InputSources.asksNewProcess = true }
}

/// The version of an application bundle, compared number by number: 1.10 is newer than 1.9.
struct BundleVersion: Equatable, Comparable, CustomStringConvertible {
    var version: String
    var build: String

    init(version: String, build: String? = nil) {
        self.version = version
        self.build = build ?? version
    }

    /// Reads `Contents/Info.plist` of the bundle at `url`. Nil when there is no such bundle.
    init?(bundle url: URL) {
        guard let found = InputSources.version(of: url) else { return nil }
        self.init(version: found.version, build: found.build)
    }

    var description: String { build == version ? version : "\(version) (\(build))" }

    static func < (lhs: BundleVersion, rhs: BundleVersion) -> Bool {
        let order = compare(lhs.version, rhs.version)
        return order == .orderedSame ? compare(lhs.build, rhs.build) == .orderedAscending : order == .orderedAscending
    }

    private static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let left = numbers(lhs), right = numbers(rhs)
        for index in 0..<max(left.count, right.count) {
            let a = index < left.count ? left[index] : 0
            let b = index < right.count ? right[index] : 0
            if a != b { return a < b ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }

    private static func numbers(_ text: String) -> [Int] {
        text.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
    }
}

/// Puts the input method into a folder the system reads, and takes it out again.
///
/// The folder is a parameter: the app passes `~/Library/Input Methods`, tests a temporary one.
@MainActor
struct InputMethodInstaller {
    static let bundleName = "VieTyperIM.app"

    let folder: URL
    let control: InputSourceControl

    var installedBundle: URL { folder.appendingPathComponent(Self.bundleName) }
    var installedVersion: BundleVersion? { BundleVersion(bundle: installedBundle) }

    /// Copies the input method at `source` into the folder, over any copy already there.
    ///
    /// A copy that was selected is selected again afterwards. `enabling` turns the input method
    /// on in the list of input sources, which an update of a copy the user turned off must not do.
    func install(from source: URL, enabling: Bool) throws {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        // Copied beside its place first: a copy that fails leaves the old input method untouched.
        let staged = folder.appendingPathComponent(".\(Self.bundleName).new")
        if files.fileExists(atPath: staged.path) { try files.removeItem(at: staged) }
        try files.copyItem(at: source, to: staged)
        Self.removeDownloadMark(from: staged)

        let wasSelected = control.isSelected
        if wasSelected { control.selectKeyboardLayout() }
        control.stopInputMethod()
        do {
            if files.fileExists(atPath: installedBundle.path) { try files.removeItem(at: installedBundle) }
            try files.moveItem(at: staged, to: installedBundle)
        } catch {
            try? files.removeItem(at: staged)
            throw error
        }
        control.register(installedBundle)
        if enabling { control.enable() }
        control.startInputMethod(at: installedBundle)
        if wasSelected { control.selectInputMethod() }
    }

    /// Takes the mark of a downloaded file off the bundle and everything in it.
    ///
    /// An app copied out of a downloaded disk image carries the mark on every file, and a copy
    /// of the input method inherits it.
    nonisolated static func removeDownloadMark(from bundle: URL) {
        removexattr(bundle.path, downloadMark, XATTR_NOFOLLOW)
        let inside = FileManager.default.enumerator(at: bundle, includingPropertiesForKeys: nil)
        while let file = inside?.nextObject() as? URL {
            removexattr(file.path, downloadMark, XATTR_NOFOLLOW)
        }
    }

    nonisolated static let downloadMark = "com.apple.quarantine"

    /// Deletes the input method from the folder and takes it out of the list of input sources.
    func remove() throws {
        if control.isSelected { control.selectKeyboardLayout() }
        control.disable()
        control.stopInputMethod()
        let files = FileManager.default
        if files.fileExists(atPath: installedBundle.path) { try files.removeItem(at: installedBundle) }
    }
}

#if DEBUG
/// Input sources that exist only in memory, for the tests and for launching the app in a made-up
/// state. Nothing here reaches the system.
@MainActor
final class PretendInputSources: InputSourceControl {
    var isEnabled: Bool
    var isSelected: Bool
    /// The calls made, in order, for tests to read.
    private(set) var calls: [String] = []

    init(isEnabled: Bool = false, isSelected: Bool = false) {
        self.isEnabled = isEnabled
        self.isSelected = isSelected
    }

    @discardableResult func register(_ bundle: URL) -> Bool { calls.append("register"); return true }
    @discardableResult func enable() -> Bool { calls.append("enable"); isEnabled = true; return true }
    @discardableResult func disable() -> Bool { calls.append("disable"); isEnabled = false; isSelected = false; return true }

    @discardableResult func selectInputMethod() -> Bool {
        calls.append("select")
        guard isEnabled else { return false }
        isSelected = true
        return true
    }

    @discardableResult func selectKeyboardLayout() -> Bool { calls.append("selectKeyboardLayout"); isSelected = false; return true }
    func stopInputMethod() { calls.append("stop") }
    func startInputMethod(at bundle: URL) { calls.append("start") }
    func bundleIsMissing() { calls.append("bundleIsMissing") }
}
#endif
