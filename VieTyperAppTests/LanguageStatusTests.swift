import Testing
import VieTyperCore
@testable import VieTyper

@MainActor
struct LanguageStatusTests {
    @Test func itIsUnknownUntilTheInputMethodSays() {
        let status = LanguageStatus(isSelected: { true }, send: { _ in })
        #expect(status.language == .unknown)
        status.receive(Messages.vietnamese)
        #expect(status.language == .vietnamese)
        status.receive(Messages.english)
        #expect(status.language == .english)
    }

    @Test func aWordItDoesNotKnowChangesNothing() {
        let status = LanguageStatus(isSelected: { true }, send: { _ in })
        status.receive(Messages.vietnamese)
        status.receive("something else")
        status.receive(nil)
        #expect(status.language == .vietnamese)
    }

    @Test func itIsUnknownWhileAnotherInputSourceIsInUse() {
        let control = PretendInputSources()
        let status = LanguageStatus(isSelected: { control.isSelected }, send: { _ in })
        status.receive(Messages.vietnamese)
        #expect(status.language == .unknown)
        control.isSelected = true
        #expect(status.language == .vietnamese)
    }

    @Test func itAsksWithOneWordAndNeverGuessesTheAnswer() {
        var sent: [String] = []
        let status = LanguageStatus(isSelected: { true }, send: { sent.append($0) })
        status.ask()
        status.toggle()
        status.set(.vietnamese)
        status.set(.english)
        status.set(.unknown)
        #expect(sent == [Messages.report, Messages.toggle, Messages.vietnamese, Messages.english])
        #expect(status.reported == .unknown)
    }
}
