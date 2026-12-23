import Foundation
import Sparkle

/// Thin wrapper around Sparkle's `SPUStandardUpdaterController`, which reads `SUFeedURL` and
/// `SUPublicEDKey` from Info.plist.
///
/// A build without both cannot check for updates, and Sparkle would greet the user with an error
/// if it were started anyway. Such a build never starts it; the menu item and the button in
/// Settings are off and Settings says why.
///
/// Whether it checks on its own is the user's answer, not a build setting: Info.plist does not pin
/// `SUEnableAutomaticChecks`, so Sparkle asks on the first launch and stores the reply, which
/// Settings reads and writes through `automaticallyChecksForUpdates`.
@MainActor
enum AppUpdater {
    static let isConfigured = isConfigured(info: Bundle.main.infoDictionary ?? [:])

    static func isConfigured(info: [String: Any]) -> Bool {
        ["SUFeedURL", "SUPublicEDKey"].allSatisfy { !((info[$0] as? String) ?? "").isEmpty }
    }

    /// Not made as the tests' host or in a made-up state: such a launch must not check for
    /// updates or ask whether to.
    private static let controller: SPUStandardUpdaterController? =
        isConfigured && !LaunchOptions.isIsolated
            ? SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
            : nil

    /// The controller is lazy; touching it at launch starts the scheduled check.
    static func start() { _ = controller }

    static var canCheck: Bool { controller != nil }

    /// Sparkle's own preference, not a copy that could drift from the answer Sparkle acts on.
    static var automaticallyChecksForUpdates: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }

    static func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }
}
