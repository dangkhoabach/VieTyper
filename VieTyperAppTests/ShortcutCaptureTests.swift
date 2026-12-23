import Testing
import VieTyperCore
@testable import VieTyper

struct ShortcutCaptureTests {
    @Test func twoModifiersAloneAreRecordedWhenLetGo() {
        var capture = ShortcutCapture()
        #expect(capture.modifiersChanged(to: Shortcut(control: true)) == nil)
        #expect(capture.modifiersChanged(to: Shortcut(control: true, shift: true)) == nil)
        #expect(capture.held == Shortcut(control: true, shift: true))
        // One finger leaves before the other: the most that were held together count.
        #expect(capture.modifiersChanged(to: Shortcut(shift: true)) == nil)
        #expect(capture.modifiersChanged(to: Shortcut()) == .recorded(.controlShift))
    }

    @Test func oneModifierAloneIsRefusedAndRecordingGoesOn() {
        var capture = ShortcutCapture()
        #expect(capture.modifiersChanged(to: Shortcut(shift: true)) == nil)
        #expect(capture.modifiersChanged(to: Shortcut()) == .refused)
        #expect(capture.modifiersChanged(to: Shortcut(command: true, option: true)) == nil)
        #expect(capture.modifiersChanged(to: Shortcut()) == .recorded(Shortcut(command: true, option: true)))
    }

    @Test func aKeyNeedsCommandControlOrOption() {
        var capture = ShortcutCapture()
        #expect(capture.keyPressed(49, modifiers: Shortcut(control: true)) == .recorded(Shortcut(keyCode: 49, control: true)))
        #expect(capture.keyPressed(6, modifiers: Shortcut(command: true, shift: true))
            == .recorded(Shortcut(keyCode: 6, command: true, shift: true)))
        #expect(capture.keyPressed(6, modifiers: Shortcut()) == .refused)
        #expect(capture.keyPressed(6, modifiers: Shortcut(shift: true)) == .refused)
    }

    @Test func aKeyPressedWhileModifiersAreHeldDoesNotAlsoRecordThem() {
        var capture = ShortcutCapture()
        _ = capture.modifiersChanged(to: Shortcut(control: true, shift: true))
        #expect(capture.keyPressed(6, modifiers: Shortcut(shift: true)) == .refused)
        #expect(capture.modifiersChanged(to: Shortcut()) == nil)
    }

    @Test func escapeAloneCancels() {
        var capture = ShortcutCapture()
        #expect(capture.keyPressed(53, modifiers: Shortcut()) == .cancelled)
        #expect(capture.keyPressed(53, modifiers: Shortcut(control: true)) == .recorded(Shortcut(keyCode: 53, control: true)))
    }

    @Test func keyCapsFollowTheOrderMacOSWritesThem() {
        #expect(Shortcut.controlShift.keyCaps == ["⌃", "⇧"])
        #expect(Shortcut(keyCode: 36, command: true, control: true, option: true, shift: true).keyCaps == ["⌃", "⌥", "⇧", "⌘", "↩"])
        #expect(Shortcut(keyCode: 122, option: true).keyCaps == ["⌥", "F1"])
    }
}
