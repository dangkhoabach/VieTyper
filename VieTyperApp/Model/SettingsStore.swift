import Foundation
import Observation
import VieTyperCore

/// The user's settings, kept in the file the input method reads.
///
/// Every change is written at once and announced, so the input method types by the new settings
/// from the next key on.
@MainActor
@Observable
final class SettingsStore {
    static let shared = LaunchOptions.makeSettingsStore()

    var settings: Settings {
        didSet {
            guard settings != oldValue else { return }
            save()
        }
    }

    /// Why the last change could not be written, or nil when it was.
    private(set) var saveFailure: String?

    let fileURL: URL
    private let announce: @MainActor () -> Void

    /// `announce` tells the input method that the file changed.
    init(fileURL: URL = Settings.fileURL, announce: @escaping @MainActor () -> Void = SettingsStore.postChange) {
        self.fileURL = fileURL
        self.announce = announce
        settings = Settings.load(from: fileURL)
    }

    private func save() {
        do {
            try settings.save(to: fileURL)
            saveFailure = nil
            announce()
        } catch {
            saveFailure = error.localizedDescription
        }
    }

    /// The message carries nothing: the input method reads the file again.
    static func postChange() {
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name(Messages.settingsChanged), object: nil, userInfo: nil, deliverImmediately: true)
    }
}
