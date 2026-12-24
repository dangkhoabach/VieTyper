import Foundation
import Observation
import VieTyperCore

/// Whether macOS lets the input method send keys, which typing in place in a Windows program
/// needs. The permission is the input method's, so only it can say; this class hears the answer.
@MainActor
@Observable
final class KeyPermission {
    static let shared = KeyPermission()

    /// What the input method last said; nil when it has not answered.
    private(set) var isAllowed: Bool?

    private let send: @MainActor (String) -> Void
    private var observer: NSObjectProtocol?

    /// `send` posts one word of `Messages` to the input method.
    init(send: @escaping @MainActor (String) -> Void = LanguageStatus.post) {
        self.send = send
    }

    /// Listens to the input method and asks it where it stands.
    func startObserving() {
        if observer == nil {
            observer = DistributedNotificationCenter.default().addObserver(
                forName: Notification.Name(Messages.keysPermission), object: nil, queue: .main
            ) { [weak self] note in
                let word = note.object as? String
                MainActor.assumeIsolated { self?.receive(word) }
            }
        }
        ask()
    }

    /// Takes in one word from the input method.
    func receive(_ word: String?) {
        switch word {
        case Messages.allowed: isAllowed = true
        case Messages.notAllowed: isAllowed = false
        default: break
        }
    }

    func ask() { send(Messages.report) }

    /// Has the input method ask macOS for the permission, which makes System Settings list or
    /// offer it on the page of the permission, for the user to allow.
    func request() {
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name(Messages.askKeysPermission), object: nil, userInfo: nil, deliverImmediately: true)
    }
}
