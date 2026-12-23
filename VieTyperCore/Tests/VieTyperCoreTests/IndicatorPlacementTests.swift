import CoreGraphics
import Testing
@testable import VieTyperCore

@Suite struct IndicatorPlacementTests {
    private let size = CGSize(width: 120, height: 28)
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let second = CGRect(x: 1440, y: 100, width: 1920, height: 1080)

    private func origin(caret: CGRect?, pointer: CGPoint = CGPoint(x: 10, y: 10)) -> CGPoint? {
        IndicatorPlacement.origin(size: size, caret: caret, screens: [screen, second], pointer: pointer)
    }

    @Test func theLabelSitsUnderTheLineBeingTyped() {
        let caret = CGRect(x: 400, y: 500, width: 0, height: 18)
        #expect(origin(caret: caret) == CGPoint(x: 400, y: 500 - 6 - 28))
    }

    @Test func aLineAtTheBottomOfTheScreenGetsTheLabelAboveIt() {
        let caret = CGRect(x: 400, y: 12, width: 0, height: 18)
        #expect(origin(caret: caret) == CGPoint(x: 400, y: 12 + 18 + 6))
    }

    @Test func theLabelStaysOnTheScreenTheCaretIsOn() {
        let nearTheRightEdge = CGRect(x: 1430, y: 500, width: 0, height: 18)
        #expect(origin(caret: nearTheRightEdge) == CGPoint(x: 1440 - 8 - 120, y: 500 - 6 - 28))
        let onTheSecondScreen = CGRect(x: 1441, y: 600, width: 0, height: 18)
        #expect(origin(caret: onTheSecondScreen) == CGPoint(x: 1448, y: 600 - 6 - 28))
    }

    @Test func withoutACaretTheLabelRestsNearTheBottomOfThePointersScreen() {
        let rest = CGPoint(x: 1440 + 1920 / 2 - 60, y: 100 + 1080 / 6)
        let pointer = CGPoint(x: 2000, y: 400)
        #expect(origin(caret: nil, pointer: pointer) == rest)
        // What applications answer when they do not know: nothing at all, or a place on no screen.
        #expect(origin(caret: .zero, pointer: pointer) == rest)
        #expect(origin(caret: CGRect(x: -500, y: 3000, width: 0, height: 18), pointer: pointer) == rest)
        #expect(origin(caret: CGRect(x: 400, y: 500, width: 0, height: 0), pointer: pointer) == rest)
    }

    @Test func aPointerOnNoScreenFallsBackToTheFirstOne() {
        #expect(origin(caret: nil, pointer: CGPoint(x: -50, y: -50)) == CGPoint(x: 720 - 60, y: 150))
    }

    @Test func noScreenNoLabel() {
        #expect(IndicatorPlacement.origin(size: size, caret: nil, screens: [], pointer: .zero) == nil)
    }
}
