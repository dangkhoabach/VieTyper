import AppKit
import Carbon
import Observation

/// Where the input method stands on this Mac: installed, turned on, selected.
@MainActor
@Observable
final class InputMethodStatus {
    static let shared = LaunchOptions.makeInputMethodStatus()

    /// The steps from nothing to typing, in order. Each includes the ones before it.
    enum Stage: Int, Comparable {
        case notInstalled, installed, enabled, selected

        static func < (lhs: Stage, rhs: Stage) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    private(set) var installedVersion: BundleVersion?
    private(set) var isEnabled = false
    private(set) var isSelected = false
    /// Why the last action failed, or nil when it worked.
    private(set) var failure: String?

    /// The copy inside this app, which is the one that gets installed.
    let embeddedBundle: URL?
    let embeddedVersion: BundleVersion?

    /// Called when VieTyper becomes the input source in use.
    var onSelected: (() -> Void)?

    private let installer: InputMethodInstaller
    private var observers: [NSObjectProtocol] = []

    init(installer: InputMethodInstaller, embeddedBundle: URL?) {
        self.installer = installer
        self.embeddedBundle = embeddedBundle
        embeddedVersion = embeddedBundle.flatMap(BundleVersion.init(bundle:))
        refresh()
    }

    /// The input method this app carries, at `Contents/Library/Input Methods`.
    static var bundledInputMethod: URL? {
        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/Library/Input Methods/\(InputMethodInstaller.bundleName)")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    var isInstalled: Bool { installedVersion != nil }
    var installedBundle: URL { installer.installedBundle }

    /// The installed copy is older than the one this app carries.
    var needsUpdate: Bool {
        guard let installedVersion, let embeddedVersion else { return false }
        return installedVersion < embeddedVersion
    }

    var stage: Stage {
        guard isInstalled else { return .notInstalled }
        guard isEnabled else { return .installed }
        return isSelected ? .selected : .enabled
    }

    /// Reads the three facts again. Called whenever the system says they changed.
    /// Told once: the input sources only need to know that it happened.
    private var toldMissing = false

    func refresh() {
        installedVersion = installer.installedVersion
        if installedVersion == nil, !toldMissing {
            toldMissing = true
            installer.control.bundleIsMissing()
        }
        isEnabled = installedVersion != nil && installer.control.isEnabled
        let wasSelected = isSelected
        isSelected = isEnabled && installer.control.isSelected
        if isSelected, !wasSelected { onSelected?() }
    }

    /// Follows changes made elsewhere: in System Settings, from the input menu, by a shortcut.
    func startObserving() {
        guard observers.isEmpty else { return }
        let system = DistributedNotificationCenter.default()
        let names = [kTISNotifyEnabledKeyboardInputSourcesChanged, kTISNotifySelectedKeyboardInputSourceChanged]
            .compactMap { $0 as String? }
        for name in names {
            observers.append(system.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            })
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        })
    }

    // MARK: Actions

    /// Installs the copy this app carries, or replaces an installed one with it, and turns it on.
    func install() {
        run { try self.copyEmbedded(enabling: true) }
    }

    /// Replaces an older installed copy without a word. A copy the user turned off stays off.
    func updateIfOlder() {
        guard needsUpdate else { return }
        run { try self.copyEmbedded(enabling: self.isEnabled) }
    }

    func turnOn() {
        run {
            self.installer.control.register(self.installer.installedBundle)
            guard self.installer.control.enable() else { throw Failure.notTurnedOn }
        }
    }

    /// Makes VieTyper the input source in use, turning it on first when needed.
    func select() {
        run {
            if !self.isEnabled {
                self.installer.control.register(self.installer.installedBundle)
                guard self.installer.control.enable() else { throw Failure.notTurnedOn }
            }
            guard self.installer.control.selectInputMethod() else { throw Failure.notSelected }
        }
    }

    func remove() {
        run { try self.installer.remove() }
    }

    private func copyEmbedded(enabling: Bool) throws {
        guard let embeddedBundle else { throw Failure.nothingToInstall }
        try installer.install(from: embeddedBundle, enabling: enabling)
    }

    private func run(_ action: () throws -> Void) {
        do {
            try action()
            failure = nil
        } catch let error as Failure {
            failure = error.message
        } catch {
            failure = error.localizedDescription
        }
        refresh()
    }

    private enum Failure: Error {
        case nothingToInstall, notTurnedOn, notSelected

        var message: String {
            switch self {
            case .nothingToInstall:
                String(localized: "This copy of VieTyper has no input method inside. Download VieTyper again.", bundle: AppLocale.bundle)
            case .notTurnedOn:
                String(localized: "macOS did not turn VieTyper on. Add it in System Settings › Keyboard › Input Sources.", bundle: AppLocale.bundle)
            case .notSelected:
                String(localized: "macOS did not switch to VieTyper. Choose it from the input menu in the menu bar.", bundle: AppLocale.bundle)
            }
        }
    }
}
