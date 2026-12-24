import Testing
@testable import VieTyperCore

@Suite struct KeyRelayTests {
    private func backspace(_ relay: inout KeyRelay, at time: Double) -> KeyRelay.Verdict {
        relay.receive(isBackspace: true, isTextKey: false, at: time)
    }

    private func textKey(_ relay: inout KeyRelay, at time: Double) -> KeyRelay.Verdict {
        relay.receive(isBackspace: false, isTextKey: true, at: time)
    }

    private func letter(_ relay: inout KeyRelay, at time: Double) -> KeyRelay.Verdict {
        relay.receive(isBackspace: false, isTextKey: false, at: time)
    }

    @Test func keysAreTheUsersWhenNothingWasSent() {
        var relay = KeyRelay()
        #expect(letter(&relay, at: 1) == .typed)
        #expect(backspace(&relay, at: 1) == .typed)
        #expect(textKey(&relay, at: 1) == .typed)
    }

    @Test func aRewriteComesBackInOrder() {
        var relay = KeyRelay()
        relay.begin(backspaces: 2, text: "ào", at: 10)
        #expect(backspace(&relay, at: 10.001) == .passes)
        #expect(backspace(&relay, at: 10.002) == .passes)
        #expect(textKey(&relay, at: 10.003) == .writes("ào"))
        #expect(relay.isIdle)
        #expect(letter(&relay, at: 10.004) == .typed)
    }

    @Test func aRewriteThatOnlyRemovesEndsWithItsLastBackspace() {
        var relay = KeyRelay()
        relay.begin(backspaces: 1, text: "", at: 10)
        #expect(backspace(&relay, at: 10.001) == .passes)
        #expect(relay.isIdle)
        #expect(backspace(&relay, at: 10.002) == .typed)
    }

    @Test func aKeyTypedInTheMeantimeIsSentAgain() {
        var relay = KeyRelay()
        relay.begin(backspaces: 1, text: "đ", at: 10)
        // Typed before the keys of the rewrite were sent, so it arrives first.
        #expect(letter(&relay, at: 10.001) == .sendAgain)
        #expect(backspace(&relay, at: 10.002) == .passes)
        // One Backspace more than was sent: the user's own, which now waits its turn.
        #expect(backspace(&relay, at: 10.003) == .sendAgain)
        #expect(textKey(&relay, at: 10.004) == .writes("đ"))
        #expect(letter(&relay, at: 10.005) == .typed)
        #expect(backspace(&relay, at: 10.006) == .typed)
    }

    @Test func keysThatNeverComeBackAreNotWaitedFor() {
        var relay = KeyRelay()
        relay.begin(backspaces: 2, text: "ào", at: 10)
        #expect(backspace(&relay, at: 10.1) == .passes)
        #expect(letter(&relay, at: 10 + KeyRelay.patience + 0.01) == .typed)
        #expect(relay.isIdle)
        #expect(textKey(&relay, at: 11) == .typed)
    }
}
