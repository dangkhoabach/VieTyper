/// Keeps the keys the input method sends to an application apart from the keys the user types,
/// while a rewrite made with keys is under way.
///
/// A rewrite is a row of Backspace keys, then a key that stands for the text. They reach the
/// application the way typed keys do, and it hands each one to the input method first, like any
/// key. Nothing marks them as sent, so the key that stands for the text goes in front of them:
/// what arrives before it was typed. A key the user typed in the meantime waits until the rewrite
/// is over, and is sent again then. When one of the keys sent again starts a rewrite, those
/// behind it wait once more, in front of all that were typed later.
///
/// A program may put keys in a queue of its own and take text at once, as those made with Qt do.
/// Text written right behind the Backspaces gets ahead of them, and they remove it. Such a program
/// empties its queue when it has nothing else to do, and a program that has nothing to do hands a
/// key over promptly. So the key for the text goes out more than once: the first says that the
/// program has got past the Backspaces, and the text is written at the first one after that,
/// sent when the program had a moment to itself, that comes back promptly.
public struct KeyRelay: Sendable {
    /// A key with the modifier keys held with it.
    public struct Press: Equatable, Sendable {
        public let code: UInt16
        public let shift: Bool
        /// Whether Command or Option is held. A shortcut is let through as it is: Wine reports its
        /// modifier keys by other names, and sent again it could be another shortcut.
        public let isShortcut: Bool
        /// The modifier keys as the system gives them, for a key that is sent again.
        public let flags: UInt?

        public init(code: UInt16, shift: Bool = false, isShortcut: Bool = false, flags: UInt? = nil) {
            self.code = code
            self.shift = shift
            self.isShortcut = isShortcut
            self.flags = flags
        }
    }

    public enum Answer: Equatable, Sendable {
        /// The user typed this key.
        case typed
        /// The application takes it: a Backspace of the rewrite, or a shortcut.
        case passes
        /// The input method takes it, and nothing is written.
        case usedUp
        /// The input method takes it, and this text is written in its place.
        case writes(String)
    }

    public static let backspace: UInt16 = 51
    /// F20 stands for the text of a rewrite. No keyboard Apple sells has the key, and Wine hands
    /// it to the input method like any other.
    public static let textKey: UInt16 = 90

    /// How long, in seconds, a key is waited for. One that has not come back by then went to
    /// another application or was dropped.
    public static let patience = 0.5
    /// How long, in seconds, the application is left alone before the key for the text is sent again.
    public static let settling = 0.01
    /// How soon, in seconds, a key comes back from an application that has nothing else to do.
    public static let promptly = 0.01
    /// How often the key for the text is sent at most. An application that is always slow gets
    /// the text all the same.
    public static let tries = 8
    /// How many keys that waited are sent again in one row. In a long row most would only come
    /// back to wait once more, since one in a few starts a rewrite.
    public static let row = 4

    private enum Stage {
        case idle
        /// So many Backspaces have not come back yet.
        case removing(Int)
        /// The application is left alone for a moment.
        case settling
        /// The key for the text is on its way.
        case waiting
        /// Keys the user typed are on their way again.
        case replaying
        /// The last of them is back and being handled.
        case handling
    }

    private var stage = Stage.idle
    private var text = ""
    private var sent = 0.0
    private var round = 0
    /// Whether the key in front of the Backspaces, or of the keys that are sent again, has come back.
    private var marked = false
    /// Keys that wait, in the order they were typed in.
    private var held: [Press] = []
    /// Keys that were sent again and have not come back yet, and how many of their row wait in
    /// front of the other keys, because one before them started a rewrite.
    private var replayed: [Press] = []
    private var front = 0

    /// Keys to send now, in this order. Whoever sends them empties it.
    public var outbox: [Press] = []
    /// When `wake` is to be called, unless something else happens first.
    public private(set) var due: Double?

    public init() {}

    public var isIdle: Bool {
        if case .idle = stage { true } else { false }
    }

    /// Replaces the last `count` characters with `new`, and sends `key` again behind it when given.
    public mutating func begin(backspaces count: Int, text new: String, thenAgain key: Press? = nil, at time: Double) {
        text = new
        if let key { held.insert(key, at: 0) }
        front = key == nil ? 0 : 1
        if count > 0 {
            round = 0
            stage = .removing(count)
            sendMark()
            outbox += Array(repeating: Press(code: KeyRelay.backspace), count: count)
            due = time + KeyRelay.patience
        } else {
            // Nothing has to be out of the way first.
            round = KeyRelay.tries - 1
            sendTextKey(at: time)
        }
    }

    /// Says what to do with a key that arrived.
    public mutating func receive(_ key: Press, at time: Double) -> Answer {
        switch stage {
        case .idle:
            return .typed
        case .removing where !marked && key.code == KeyRelay.textKey:
            marked = true
            replayed = []
            return .usedUp
        case .removing(let count) where marked && key.code == KeyRelay.backspace:
            if count > 1 {
                stage = .removing(count - 1)
                due = time + KeyRelay.patience
            } else {
                sendTextKey(at: time)
            }
            return .passes
        case .waiting where key.code == KeyRelay.textKey:
            replayed = []
            guard round >= KeyRelay.tries || (round > 1 && time - sent <= KeyRelay.promptly) else {
                stage = .settling
                due = time + KeyRelay.settling
                return .usedUp
            }
            replay(at: time)
            return .writes(text)
        case .replaying where !marked:
            if key.code == KeyRelay.textKey {
                marked = true
                return .usedUp
            }
        case .replaying where comesBack(key):
            if replayed.isEmpty { stage = .handling }
            due = replayed.isEmpty ? time : time + KeyRelay.patience
            return .typed
        case .removing where comesBack(key), .waiting where comesBack(key):
            held.insert(key, at: front)
            front += 1
            return .usedUp
        case .removing, .settling, .waiting, .replaying, .handling:
            break
        }
        if key.isShortcut { return .passes }
        held.append(key)
        return .usedUp
    }

    /// Whether `key` is the next of those that were sent again.
    private mutating func comesBack(_ key: Press) -> Bool {
        guard let next = replayed.first, next.code == key.code, next.shift == key.shift else { return false }
        replayed.removeFirst()
        return true
    }

    /// The time in `due` has come.
    public mutating func wake(at time: Double) {
        switch stage {
        case .idle:
            due = nil
        case .settling:
            sendTextKey(at: time)
        case .removing, .waiting, .replaying, .handling:
            replay(at: time)
        }
    }

    private mutating func sendMark() {
        marked = false
        outbox.append(Press(code: KeyRelay.textKey))
    }

    private mutating func sendTextKey(at time: Double) {
        round += 1
        sent = time
        stage = .waiting
        outbox.append(Press(code: KeyRelay.textKey))
        due = time + KeyRelay.patience
    }

    /// Sends a row of the keys that waited. It ends with the first Backspace: text typed right
    /// behind one would get ahead of it in a program that queues its keys.
    private mutating func replay(at time: Double) {
        guard !held.isEmpty else {
            stage = .idle
            due = nil
            return
        }
        replayed = Array(held.prefix(KeyRelay.row))
        if let end = replayed.firstIndex(where: { $0.code == KeyRelay.backspace }) {
            replayed.removeSubrange((end + 1)...)
        }
        held.removeFirst(replayed.count)
        stage = .replaying
        sendMark()
        outbox += replayed
        due = time + KeyRelay.patience
    }
}
