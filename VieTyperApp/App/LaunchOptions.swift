import AppKit
import VieTyperCore

/// How this launch differs from an ordinary one, and the model objects built accordingly.
///
/// A Debug build takes arguments that open a given page in a made-up state, for looking at the
/// interface without changing anything on the Mac:
///
///     -debugPage typing|shortcuts|apps|setup|settings
///     -debugInputMethod notInstalled|outdated|installed|enabled|selected
///     -debugLanguage vietnamese|english|unknown
///     -debugSettingsFile <path>     settings are read from and written to this file
///     -debugSampleData YES          made-up text shortcuts and app rules
///     -debugNoInstall YES           an older installed input method is left as it is
///     -debugBench <keys>            keys typed into the try-it field at launch
///     -debugWindowSize <w>x<h>
///     -debugSheet shortcut|about    the sheet or window opened at launch
///     -debugPanel YES               the menu bar panel as a plain window
///     -debugBehind YES              windows open behind the others and the app stays inactive
///
/// The language and the appearance are ordinary defaults: `-languagePreference vi`,
/// `-themePreference dark`. A Release build reads none of the debug arguments.
@MainActor
enum LaunchOptions {
    #if DEBUG
    /// True while the app is the unit tests' host: it launches like the real app, so it must not
    /// touch the user's settings or input sources.
    static let isTestHost = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    private static let arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)

    private static func value(_ name: String) -> String? {
        switch arguments[name] {
        case let text as String: text
        case let number as NSNumber: number.stringValue
        default: nil
        }
    }

    private static func flag(_ name: String) -> Bool {
        ["yes", "true", "1"].contains(value(name)?.lowercased() ?? "")
    }
    #else
    static let isTestHost = false
    private static func value(_ name: String) -> String? { nil }
    private static func flag(_ name: String) -> Bool { false }
    #endif

    static var page: SidebarSection? { value("debugPage").flatMap(SidebarSection.init(rawValue:)) }
    static var benchKeys: String? { value("debugBench") }
    static var sheet: String? { value("debugSheet") }
    static var opensPanel: Bool { flag("debugPanel") }
    static var staysBehind: Bool { flag("debugBehind") }
    static var usesSampleData: Bool { flag("debugSampleData") }

    static var windowSize: CGSize? {
        let parts = value("debugWindowSize")?.split(separator: "x").compactMap { Double($0) } ?? []
        return parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : nil
    }

    private static var inputMethodState: String? { value("debugInputMethod") }
    private static var languageState: String? { value("debugLanguage") }

    /// Nothing of this launch may reach the real settings file, input sources or input method.
    static var isIsolated: Bool {
        isTestHost || staysBehind || opensPanel || usesSampleData
            || inputMethodState != nil || languageState != nil || value("debugSettingsFile") != nil
    }

    /// Whether an older installed input method is replaced at launch.
    static var updatesAtLaunch: Bool { !isIsolated && !flag("debugNoInstall") }

    private static let scratchFolder = FileManager.default.temporaryDirectory
        .appendingPathComponent("VieTyper-\(isTestHost ? "TestHost" : "Debug")-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)

    // MARK: Model objects

    static func makeSettingsStore() -> SettingsStore {
        #if DEBUG
        if isIsolated {
            let file = value("debugSettingsFile").map { URL(fileURLWithPath: $0) }
                ?? scratchFolder.appendingPathComponent("settings.json")
            let store = SettingsStore(fileURL: file, announce: {})
            if usesSampleData { store.settings = SampleData.apply(to: store.settings) }
            return store
        }
        #endif
        return SettingsStore()
    }

    static func makeInputMethodStatus() -> InputMethodStatus {
        let embedded = InputMethodStatus.bundledInputMethod
        #if DEBUG
        if isIsolated {
            let state = inputMethodState ?? "notInstalled"
            let control = PretendInputSources(
                isEnabled: state == "enabled" || state == "selected", isSelected: state == "selected")
            let installer = InputMethodInstaller(folder: scratchFolder.appendingPathComponent("Input Methods"), control: control)
            if state != "notInstalled" {
                let version = state == "outdated" ? "0.0.1" : (embedded.flatMap(BundleVersion.init(bundle:))?.version ?? "1.0.0")
                SampleData.writeInputMethod(version: version, at: installer.installedBundle)
            }
            return InputMethodStatus(installer: installer, embeddedBundle: embedded)
        }
        #endif
        let installer = InputMethodInstaller(folder: InputSources.folder, control: SystemInputSources())
        return InputMethodStatus(installer: installer, embeddedBundle: embedded)
    }

    static func makeLanguageStatus() -> LanguageStatus {
        let inputMethod = InputMethodStatus.shared
        #if DEBUG
        if isIsolated {
            // The made-up input method answers by itself.
            let box = Loopback()
            let status = LanguageStatus(isSelected: { inputMethod.isSelected }, send: { box.answer($0) })
            box.status = status
            switch languageState {
            case "english": box.isVietnamese = false
            case "unknown": box.isSilent = true
            default: break
            }
            return status
        }
        #endif
        return LanguageStatus(isSelected: { inputMethod.isSelected })
    }

    #if DEBUG
    /// Stands in for the input method at the other end of `LanguageStatus`.
    @MainActor
    private final class Loopback {
        weak var status: LanguageStatus?
        var isVietnamese = true
        var isSilent = false

        func answer(_ word: String) {
            guard !isSilent else { return }
            switch word {
            case Messages.vietnamese: isVietnamese = true
            case Messages.english: isVietnamese = false
            case Messages.toggle: isVietnamese.toggle()
            default: break
            }
            status?.receive(isVietnamese ? Messages.vietnamese : Messages.english)
        }
    }
    #endif
}

#if DEBUG
/// Made-up content for looking at the pages: no real text shortcut or app rule of anyone.
enum SampleData {
    static func apply(to settings: Settings) -> Settings {
        var settings = settings
        settings.macros = [
            Macro(shortcut: "vn", text: "Việt Nam"),
            Macro(shortcut: "hn", text: "Hà Nội"),
            Macro(shortcut: "tphcm", text: "Thành phố Hồ Chí Minh"),
            Macro(shortcut: "kg", text: "Kính gửi anh chị,"),
            Macro(shortcut: "cmon", text: "Cảm ơn bạn rất nhiều!"),
            Macro(shortcut: "dc", text: "12 Đường Hoa Sen, Phường Sông Xanh"),
        ]
        settings.remembersLanguagePerApp = true
        settings.apps = [
            "com.apple.Terminal": AppRule(output: .automatic, language: .english),
            "com.apple.Safari": AppRule(output: .automatic, language: .remember),
            "com.apple.TextEdit": AppRule(output: .direct, language: .vietnamese),
            "com.apple.Notes": AppRule(output: .composition, language: .remember),
        ]
        return settings
    }

    /// A bundle with nothing but a version, standing for an installed input method.
    static func writeInputMethod(version: String, at bundle: URL) {
        let contents = bundle.appendingPathComponent("Contents")
        try? FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleShortVersionString": version, "CFBundleVersion": version]
        let data = try? PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try? data?.write(to: contents.appendingPathComponent("Info.plist"))
    }
}
#endif
