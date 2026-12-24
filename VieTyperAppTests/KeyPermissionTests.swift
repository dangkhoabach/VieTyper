import Testing
import VieTyperCore
@testable import VieTyper

@MainActor
@Suite struct KeyPermissionTests {
    @Test func nothingIsKnownUntilTheInputMethodAnswers() {
        var sent: [String] = []
        let permission = KeyPermission(send: { sent.append($0) })
        #expect(permission.isAllowed == nil)
        permission.ask()
        #expect(sent == [Messages.report])
    }

    @Test func theAnswerOfTheInputMethodIsKept() {
        let permission = KeyPermission(send: { _ in })
        permission.receive(Messages.notAllowed)
        #expect(permission.isAllowed == false)
        permission.receive(Messages.allowed)
        #expect(permission.isAllowed == true)
        // A word that is not an answer changes nothing.
        permission.receive("something else")
        permission.receive(nil)
        #expect(permission.isAllowed == true)
    }
}
