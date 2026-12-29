import Testing
@testable import VieTyperCore

@Suite struct KeyRelayTests {
    private let backspace = KeyRelay.Press(code: KeyRelay.backspace)
    private let textKey = KeyRelay.Press(code: KeyRelay.textKey)
    private let a = KeyRelay.Press(code: 0, flags: 0)
    private let b = KeyRelay.Press(code: 11, flags: 0)

    /// The keys the relay wants sent, which are sent with this.
    private func sent(_ relay: inout KeyRelay) -> [KeyRelay.Press] {
        defer { relay.outbox = [] }
        return relay.outbox
    }

    /// Takes a rewrite of one letter to where the text can be written at the next key for it.
    private func rewriting(_ text: String) -> KeyRelay {
        var relay = KeyRelay()
        relay.begin(backspaces: 1, text: text, at: 10)
        _ = relay.receive(textKey, at: 10)
        _ = relay.receive(backspace, at: 10)
        _ = relay.receive(textKey, at: 10)
        relay.wake(at: 10)
        relay.outbox = []
        return relay
    }

    @Test func keysAreTheUsersWhenNothingWasSent() {
        var relay = KeyRelay()
        for key in [a, backspace, textKey] { #expect(relay.receive(key, at: 1) == .typed) }
        #expect(relay.due == nil)
    }

    @Test func aRewriteComesBackInOrder() {
        var relay = KeyRelay()
        relay.begin(backspaces: 2, text: "ào", at: 10)
        #expect(sent(&relay) == [textKey, backspace, backspace])
        #expect(relay.receive(textKey, at: 10) == .usedUp)
        #expect(relay.receive(backspace, at: 10) == .passes)
        #expect(sent(&relay) == [])
        #expect(relay.receive(backspace, at: 10) == .passes)
        #expect(sent(&relay) == [textKey])
        // However prompt, the first only tells that the application has got past the Backspaces.
        #expect(relay.receive(textKey, at: 10.001) == .usedUp)
        #expect(sent(&relay) == [])
        #expect(relay.due == 10.001 + KeyRelay.settling)
        relay.wake(at: 10.02)
        #expect(sent(&relay) == [textKey])
        #expect(relay.receive(textKey, at: 10.022) == .writes("ào"))
        #expect(relay.isIdle)
        #expect(relay.due == nil)
    }

    @Test func theTextWaitsForAnApplicationThatIsBusy() {
        var relay = rewriting("đ")
        #expect(relay.receive(textKey, at: 10 + KeyRelay.promptly * 3) == .usedUp)
        relay.wake(at: 11)
        #expect(sent(&relay) == [textKey])
        #expect(relay.receive(textKey, at: 11 + KeyRelay.promptly / 2) == .writes("đ"))
    }

    @Test func anApplicationThatIsAlwaysSlowGetsTheTextInTheEnd() {
        var relay = KeyRelay()
        relay.begin(backspaces: 1, text: "đ", at: 0)
        #expect(relay.receive(textKey, at: 0) == .usedUp)
        #expect(relay.receive(backspace, at: 0) == .passes)
        for round in 1..<KeyRelay.tries {
            #expect(relay.receive(textKey, at: Double(round) - 0.7) == .usedUp)
            relay.wake(at: Double(round))
        }
        #expect(relay.receive(textKey, at: Double(KeyRelay.tries) - 0.7) == .writes("đ"))
        #expect(relay.isIdle)
    }

    @Test func textThatReplacesNothingIsWrittenAtOnce() {
        var relay = KeyRelay()
        relay.begin(backspaces: 0, text: "o", at: 10)
        #expect(sent(&relay) == [textKey])
        #expect(relay.receive(textKey, at: 10.1) == .writes("o"))
    }

    @Test func keysTypedInTheMeantimeAreSentAgainInOrder() {
        var relay = KeyRelay()
        relay.begin(backspaces: 1, text: "đ", at: 10)
        // Typed before the keys of the rewrite were sent, so it arrives first.
        #expect(relay.receive(a, at: 10) == .usedUp)
        #expect(relay.receive(textKey, at: 10) == .usedUp)
        #expect(relay.receive(backspace, at: 10) == .passes)
        #expect(relay.receive(b, at: 10) == .usedUp)
        #expect(relay.receive(textKey, at: 10) == .usedUp)
        relay.wake(at: 10)
        // One Backspace more than was sent is the user's own.
        #expect(relay.receive(backspace, at: 10) == .usedUp)
        #expect(relay.receive(b, at: 10) == .usedUp)
        relay.outbox = []
        #expect(relay.receive(textKey, at: 10) == .writes("đ"))
        #expect(sent(&relay) == [textKey, a, b, backspace])
        // The same key, but in front of the mark: it was typed once more.
        #expect(relay.receive(a, at: 10) == .usedUp)
        #expect(relay.receive(textKey, at: 10) == .usedUp)
        for key in [a, b, backspace] { #expect(relay.receive(key, at: 10) == .typed) }
        // The last is being handled, the next ones wait for that.
        #expect(sent(&relay) == [])
        relay.wake(at: 10)
        #expect(sent(&relay) == [textKey, b, a])
        for key in [textKey, b, a] { _ = relay.receive(key, at: 10) }
        relay.wake(at: 10)
        #expect(relay.isIdle)
    }

    @Test func aKeySentAgainCanStartARewriteOfItsOwn() {
        var relay = rewriting("đ")
        #expect(relay.receive(a, at: 10) == .usedUp)
        #expect(relay.receive(b, at: 10) == .usedUp)
        #expect(relay.receive(textKey, at: 10) == .writes("đ"))
        #expect(sent(&relay) == [textKey, a, b])
        // Typed after both.
        #expect(relay.receive(a, at: 10) == .usedUp)
        #expect(relay.receive(textKey, at: 10) == .usedUp)
        #expect(relay.receive(a, at: 10) == .typed)
        relay.begin(backspaces: 1, text: "ê", at: 10)
        #expect(sent(&relay) == [textKey, backspace])
        #expect(relay.receive(b, at: 10) == .usedUp)
        for key in [textKey, backspace, textKey] { _ = relay.receive(key, at: 10) }
        relay.wake(at: 10)
        relay.outbox = []
        #expect(relay.receive(textKey, at: 10) == .writes("ê"))
        #expect(sent(&relay) == [textKey, b, a])
    }

    @Test func theKeyThatEndedTheWordComesBeforeTheOnesTypedAfterIt() {
        var relay = KeyRelay()
        relay.begin(backspaces: 1, text: "s", thenAgain: a, at: 10)
        #expect(relay.receive(b, at: 10) == .usedUp)
        #expect(relay.receive(textKey, at: 10) == .usedUp)
        #expect(relay.receive(backspace, at: 10) == .passes)
        #expect(relay.receive(textKey, at: 10) == .usedUp)
        relay.wake(at: 10)
        relay.outbox = []
        #expect(relay.receive(textKey, at: 10) == .writes("s"))
        #expect(sent(&relay) == [textKey, a, b])
    }

    @Test func aShortcutIsNotHeldBack() {
        var relay = rewriting("đ")
        #expect(relay.receive(.init(code: 9, isShortcut: true), at: 10) == .passes)
        #expect(relay.receive(textKey, at: 10) == .writes("đ"))
        #expect(relay.isIdle)
    }

    @Test func aRewriteWhoseKeysNeverComeBackIsGivenUp() {
        var relay = KeyRelay()
        relay.begin(backspaces: 2, text: "ào", at: 10)
        #expect(relay.receive(textKey, at: 10) == .usedUp)
        #expect(relay.receive(backspace, at: 10) == .passes)
        #expect(relay.receive(a, at: 10) == .usedUp)
        #expect(relay.due == 10 + KeyRelay.patience)
        relay.outbox = []
        relay.wake(at: 10.5)
        // The letter is not lost with it.
        #expect(sent(&relay) == [textKey, a])
        #expect(relay.receive(textKey, at: 10.51) == .usedUp)
        #expect(relay.receive(a, at: 10.51) == .typed)
        relay.wake(at: 10.51)
        #expect(relay.isIdle)
    }

    /// Letters, a key that changes the letter before it, one that also comes after its change, one
    /// that writes another letter in its own place, and Backspace, typed at any speed into an application that is slow now and then.
    @Test func anySpeedGivesTheSameText() {
        var random = SeededGenerator(state: 7)
        let change: UInt16 = 100, end: UInt16 = 101, other: UInt16 = 102
        for _ in 0..<3000 {
            let keys = (0..<12).map { _ in [0, 1, 2, 3, change, end, other, KeyRelay.backspace][Int(random.next() % 8)] as UInt16 }
            var expected: [Int] = []
            for key in keys {
                switch key {
                case KeyRelay.backspace: _ = expected.popLast()
                case change where expected.last.map { $0 < 50 } == true: expected[expected.count - 1] += 50
                case end where expected.last.map { $0 < 50 } == true: expected[expected.count - 1] += 50; expected.append(101)
                case other: expected.append(4)
                default: expected.append(Int(key))
                }
            }

            var relay = KeyRelay()
            var shown: [Int] = []
            var queue: [KeyRelay.Press] = []
            var typed = keys[...]
            let gap = random.next() % 6
            var clock = 0.0
            while !typed.isEmpty || !queue.isEmpty || !relay.isIdle {
                clock += 0.001 * Double(random.next() % 12)
                if !typed.isEmpty, random.next() % (gap + 1) == 0 { queue.append(.init(code: typed.removeFirst(), flags: 0)) }
                if let due = relay.due, due <= clock { relay.wake(at: clock) }
                queue += sent(&relay)
                guard random.next() % 3 > 0, !queue.isEmpty else { continue }
                let key = queue.removeFirst()
                switch relay.receive(key, at: clock) {
                case .usedUp: break
                case .writes(let text): shown.append(Int(text)!)
                case .passes: _ = shown.popLast()
                case .typed:
                    switch key.code {
                    case KeyRelay.backspace: _ = shown.popLast()
                    case change where shown.last.map { $0 < 50 } == true:
                        relay.begin(backspaces: 1, text: String(shown.last! + 50), at: clock)
                    case end where shown.last.map { $0 < 50 } == true:
                        relay.begin(backspaces: 1, text: String(shown.last! + 50), thenAgain: key, at: clock)
                    case other: relay.begin(backspaces: 0, text: "4", at: clock)
                    default: shown.append(Int(key.code))
                    }
                }
                queue += sent(&relay)
            }
            #expect(shown == expected, "\(keys)")
        }
    }
}
