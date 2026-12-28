import Cocoa
import VieTyperCore
import os

/// What every text field typed in shares: the settings, Vietnamese or English, and what has been
/// learned about the applications. Used on the main thread only, where InputMethodKit calls in.
final class Session: @unchecked Sendable {
    static let shared = Session()

    private(set) var settings = Settings.load()
    /// Goes up each time the settings are read again, so that a controller knows to apply them.
    private(set) var generation = 0
    /// The controller of the field that has the keyboard.
    weak var active: InputController?
    /// Vietnamese or English as it was in the field typed in last; nil before the first field.
    var languageInEffect: Bool?

    /// Applications that could not be typed in directly.
    private lazy var failedHosts = Set(defaults.stringArray(forKey: Session.failedHostsKey) ?? [])
    private var stamp: Date?
    private let defaults = UserDefaults.standard

    private init() {
        stamp = modificationDate()
        let center = DistributedNotificationCenter.default()
        center.addObserver(forName: .init(Messages.settingsChanged), object: nil, queue: .main) { _ in
            Session.shared.reload(force: true)
        }
        center.addObserver(forName: .init(Messages.forgetApplications), object: nil, queue: .main) { _ in
            Session.shared.forgetFailedHosts()
        }
        center.addObserver(forName: .init(Messages.askKeysPermission), object: nil, queue: .main) { _ in
            KeyWriter.shared.askToBeAllowed(again: true)
            KeyWriter.shared.announce()
        }
        center.addObserver(forName: .init(Messages.setLanguage), object: nil, queue: .main) { note in
            Session.shared.receive(note.object as? String ?? "")
        }
    }

    // MARK: Settings

    /// Reads the settings again when the file changed. The file is the app's; the input method
    /// has no permission to write there.
    func reload(force: Bool = false) {
        let modified = modificationDate()
        guard force || modified != stamp else { return }
        stamp = modified
        settings = Settings.load()
        generation += 1
        // Asked for while the user is at the switch, not at the first key typed afterwards.
        if settings.typesWithKeys, !KeyWriter.shared.isAllowed { KeyWriter.shared.askToBeAllowed() }
    }

    private func modificationDate() -> Date? {
        (try? Settings.fileURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    // MARK: Output mode

    func outputMode(for host: String) -> OutputMode {
        let kind = HostInspector.kind(of: host)
        let mode = settings.outputMode(for: host, kind: kind)
        if mode == .direct, !settings.hasFixedOutput(for: host), failedHosts.contains(host) {
            return Hosts.fallbackMode(for: kind)
        }
        return mode
    }

    /// Remembered until the next version: a newer one may type in that application again.
    func rememberDirectModeFailed(in host: String) {
        guard !host.isEmpty, Hosts.remembersFailure(HostInspector.kind(of: host)),
              failedHosts.insert(host).inserted else { return }
        defaults.set(Array(failedHosts), forKey: Session.failedHostsKey)
    }

    /// Every application is tried in `direct` mode again.
    func forgetFailedHosts() {
        Logger(subsystem: "com.dangkhoabach.inputmethod.vietyper", category: "host")
            .notice("forgot \(self.failedHosts.count) applications that could not be edited in place")
        failedHosts.removeAll()
        defaults.removeObject(forKey: Session.failedHostsKey)
        generation += 1
    }

    private static var failedHostsKey: String {
        "failedHosts." + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
    }

    // MARK: Vietnamese or English

    func isVietnamese(in host: String) -> Bool {
        switch settings.rule(for: host).language {
        case .vietnamese: return true
        case .english: return false
        case .remember:
            if settings.remembersLanguagePerApp, let own = defaults.object(forKey: "language." + host) as? Bool { return own }
            return defaults.object(forKey: "language") as? Bool ?? true
        }
    }

    func setVietnamese(_ vietnamese: Bool, in host: String) {
        languageInEffect = vietnamese
        if settings.remembersLanguagePerApp, !host.isEmpty {
            defaults.set(vietnamese, forKey: "language." + host)
        } else {
            defaults.set(vietnamese, forKey: "language")
        }
        announce(vietnamese)
    }

    /// Tells the app, so that its menu bar item shows the same.
    func announce(_ vietnamese: Bool) {
        DistributedNotificationCenter.default().postNotificationName(
            .init(Messages.languageChanged),
            object: vietnamese ? Messages.vietnamese : Messages.english,
            userInfo: nil, deliverImmediately: true)
    }

    private func receive(_ message: String) {
        switch message {
        case Messages.vietnamese: setLanguage(true)
        case Messages.english: setLanguage(false)
        case Messages.toggle: setLanguage(!(active?.isVietnamese ?? isVietnamese(in: "")))
        case Messages.report:
            announce(active?.isVietnamese ?? isVietnamese(in: ""))
            KeyWriter.shared.announce()
        default: break
        }
    }

    private func setLanguage(_ vietnamese: Bool) {
        if let active {
            active.setVietnamese(vietnamese)
        } else {
            setVietnamese(vietnamese, in: "")
        }
    }
}
