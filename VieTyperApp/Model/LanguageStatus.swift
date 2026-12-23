import Foundation
import Observation
import VieTyperCore

/// Whether the input method is typing Vietnamese or English right now.
///
/// The input method owns that state; this class only hears about it and asks for changes.
@MainActor
@Observable
final class LanguageStatus {
    static let shared = LaunchOptions.makeLanguageStatus()

    enum Language: Equatable {
        case vietnamese, english
        /// The input method has not said, or is not the input source in use.
        case unknown
    }

    /// What the input method last reported.
    private(set) var reported = Language.unknown

    private let isSelected: @MainActor () -> Bool
    private let send: @MainActor (String) -> Void
    private var observer: NSObjectProtocol?

    /// `send` posts one word of `Messages` to the input method. `isSelected` says whether the
    /// input method is the input source in use.
    init(isSelected: @escaping @MainActor () -> Bool, send: @escaping @MainActor (String) -> Void = LanguageStatus.post) {
        self.isSelected = isSelected
        self.send = send
    }

    /// Unknown while another input source is in use: the answer would be about nothing.
    var language: Language { isSelected() ? reported : .unknown }

    /// Listens to the input method and asks it where it stands.
    func startObserving() {
        guard observer == nil else { return }
        observer = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(Messages.languageChanged), object: nil, queue: .main
        ) { [weak self] note in
            let word = note.object as? String
            MainActor.assumeIsolated { self?.receive(word) }
        }
        ask()
    }

    /// Takes in one word from the input method.
    func receive(_ word: String?) {
        switch word {
        case Messages.vietnamese: reported = .vietnamese
        case Messages.english: reported = .english
        default: break
        }
    }

    func ask() { send(Messages.report) }
    func toggle() { send(Messages.toggle) }

    func set(_ language: Language) {
        switch language {
        case .vietnamese: send(Messages.vietnamese)
        case .english: send(Messages.english)
        case .unknown: break
        }
    }

    static func post(_ word: String) {
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name(Messages.setLanguage), object: word, userInfo: nil, deliverImmediately: true)
    }
}
