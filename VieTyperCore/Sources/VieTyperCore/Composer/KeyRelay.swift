/// Keeps the keys the input method sends to an application apart from the keys the user types,
/// while a rewrite made with keys is under way.
///
/// A rewrite is a row of Backspace keys, then one key that stands for the text. They reach the
/// application the way typed keys do, and it hands each one to the input method first, like any
/// key. Nothing marks them as sent: the first Backspaces that arrive are taken to be the ones
/// sent, which gives the same text even when one of them was typed. A key the user typed in the
/// meantime is sent again, so that it comes after the rewrite and not in the middle of it.
public struct KeyRelay: Sendable {
    public enum Verdict: Equatable, Sendable {
        /// No rewrite is under way: the user typed this key.
        case typed
        /// A Backspace of the rewrite: the application takes it.
        case passes
        /// The key that stands for the text: it is used up and the text is written.
        case writes(String)
        /// Typed while the rewrite was under way: it is used up and sent again.
        case sendAgain
    }

    /// How long, in seconds, a rewrite is waited for. Keys that have not come back by then went
    /// to another application or were dropped.
    public static let patience = 0.5

    private var backspaces = 0
    private var text: String?
    private var began = 0.0

    public init() {}

    public var isIdle: Bool { backspaces == 0 && text == nil }

    /// A rewrite was sent: `backspaces` Backspace keys, then the key for `text` unless it is empty.
    public mutating func begin(backspaces count: Int, text new: String, at time: Double) {
        backspaces = count
        text = new.isEmpty ? nil : new
        began = time
    }

    /// Says what a key that arrived is.
    public mutating func receive(isBackspace: Bool, isTextKey: Bool, at time: Double) -> Verdict {
        guard !isIdle else { return .typed }
        guard time - began <= KeyRelay.patience, time >= began else {
            backspaces = 0
            text = nil
            return .typed
        }
        if isBackspace, backspaces > 0 {
            backspaces -= 1
            return .passes
        }
        if isTextKey, backspaces == 0, let written = text {
            text = nil
            return .writes(written)
        }
        return .sendAgain
    }
}
