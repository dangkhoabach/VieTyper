import Testing
@testable import VieTyperCore

/// How long the engine takes. The limits are far above what it needs, so that a slow test
/// machine does not fail them; the printed figures are the ones to read.
@Suite(.serialized) struct SpeedTests {
    /// The input method builds the syllable tables once, when it starts.
    @Test func buildingTheSyllableTables() {
        let clock = ContinuousClock()
        var best = Duration.seconds(1_000)
        var size = 0
        for _ in 0..<5 {
            let elapsed = clock.measure { size = SyllableTable(extraOnsets: []).syllables.count }
            best = min(best, elapsed)
        }
        let milliseconds = Double(best.components.attoseconds) / 1e15 + Double(best.components.seconds) * 1e3
        print("speed: syllable tables (\(size) syllables) built in \(String(format: "%.2f", milliseconds)) ms")
        #expect(best < .milliseconds(1_000))
    }

    @Test(arguments: [TypingMethod.telex, .vni])
    func typing(method: TypingMethod) {
        var stream: [Character] = []
        for chunk in ProseTests.chunks {
            stream += ProseTests.keys(for: chunk, method, .wordEnd)
            stream.append(" ")
        }
        // The tables are built by the first key; that cost is measured above, not here.
        var engine = Engine(config: EngineConfig(method: method))
        engine.type("a")
        engine.reset()

        let rounds = 40
        var characters = 0
        let elapsed = ContinuousClock().measure {
            for _ in 0..<rounds {
                for key in stream {
                    if engine.type(key) {
                        characters &+= engine.text.unicodeScalars.count
                    } else {
                        characters &+= engine.finish().unicodeScalars.count
                    }
                }
            }
        }
        let keys = stream.count * rounds
        let nanoseconds = (Double(elapsed.components.attoseconds) / 1e9 + Double(elapsed.components.seconds) * 1e9) / Double(keys)
        print("speed: \(method.rawValue), \(keys) keys, \(String(format: "%.2f", nanoseconds / 1_000)) µs a key")
        #expect(characters > 0)
        #expect(nanoseconds < 500_000)
    }
}
