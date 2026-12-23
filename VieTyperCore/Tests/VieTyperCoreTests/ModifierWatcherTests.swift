import Testing
@testable import VieTyperCore

@Suite struct ModifierWatcherTests {
    /// Feeds the watcher a sequence of held-key sets, 0.05 s apart, and collects what it fires.
    private func run(_ watcher: inout ModifierWatcher, _ steps: [ModifierKeys?], gap: Double = 0.05) -> [ModifierWatcher.Action] {
        var fired: [ModifierWatcher.Action] = []
        var time = 0.0
        for step in steps {
            time += gap
            if let step {
                if let action = watcher.modifiersChanged(to: step, at: time) { fired.append(action) }
            } else {
                watcher.keyPressed()
            }
        }
        return fired
    }

    @Test func aModifierShortcutFiresOnceWhenItIsLetGo() {
        var watcher = ModifierWatcher(toggleKeys: [.control, .shift])
        #expect(run(&watcher, [[.control], [.control, .shift], [.control], []]) == [.toggleLanguage])
        #expect(run(&watcher, [[.shift], [.control, .shift], [], [.shift], []]) == [.toggleLanguage])
    }

    @Test func aKeyInBetweenCancelsIt() {
        var watcher = ModifierWatcher(toggleKeys: [.control, .shift], plainWordKeys: .option)
        // Control-Shift-Tab, then Option-Left.
        #expect(run(&watcher, [[.control], [.control, .shift], nil, [.control], []]).isEmpty)
        #expect(run(&watcher, [[.option], nil, []]).isEmpty)
    }

    @Test func oneMoreModifierIsAnotherShortcut() {
        var watcher = ModifierWatcher(toggleKeys: [.control, .shift], plainWordKeys: .control)
        #expect(run(&watcher, [[.control], [.control, .shift], [.control, .shift, .option], [.control, .shift], [.control], []]).isEmpty)
        // Control alone is the plain-word key, Control-Shift the toggle: each fires as itself.
        #expect(run(&watcher, [[.control], []]) == [.leaveWordPlain])
        #expect(run(&watcher, [[.control], [.control, .shift], [.control], []]) == [.toggleLanguage])
    }

    @Test func thePlainWordKeyIsATapNotAHold() {
        var watcher = ModifierWatcher(plainWordKeys: .option)
        #expect(run(&watcher, [[.option], []]) == [.leaveWordPlain])
        // Held while the mouse does something: not a tap.
        #expect(run(&watcher, [[.option], []], gap: 0.6).isEmpty)
        #expect(run(&watcher, [[.command], []]).isEmpty)
    }

    @Test func keysHeldBeforeTheFieldGotTheKeyboardDoNothing() {
        var watcher = ModifierWatcher(toggleKeys: [.control, .shift], plainWordKeys: .command)
        // Command-Tab into the application: the field only sees Command let go.
        #expect(run(&watcher, [[]]).isEmpty)
        _ = watcher.modifiersChanged(to: [.command], at: 10)
        watcher.reset()
        #expect(watcher.modifiersChanged(to: [], at: 10.1) == nil)
    }

    @Test func nothingIsWatchedWhenBothAreOff() {
        var watcher = ModifierWatcher()
        #expect(run(&watcher, [[.control], [.control, .shift], [], [.option], []]).isEmpty)
    }
}
