import Testing
@testable import VieTyperCore

/// How long conversion takes. As in `SpeedTests`, the limits are far above what is needed, so
/// that a slow test machine does not fail them; the printed figures are the ones to read.
@Suite(.serialized) struct ConvertSpeedTests {
    /// About ten megabytes of Unicode prose.
    static let large: String = {
        let unit = DetectorSamples.vietnamese.joined(separator: "\n") + "\n"
        return String(repeating: unit, count: 10_000_000 / unit.utf8.count + 1)
    }()

    static func milliseconds(_ work: () -> Void) -> Double {
        var best = Duration.seconds(1_000)
        for _ in 0..<3 { best = min(best, ContinuousClock().measure(work)) }
        return Double(best.components.attoseconds) / 1e15 + Double(best.components.seconds) * 1e3
    }

    @Test(arguments: [VietCharset.tcvn3, .vniWindows, .unicodeCombining])
    func tenMegabytes(charset: VietCharset) {
        let megabytes = Double(Self.large.utf8.count) / 1e6
        var written = ""
        let writing = Self.milliseconds { written = Converter.convert(Self.large, from: .unicode, to: charset).text }
        var read = ""
        let reading = Self.milliseconds { read = Converter.convert(written, from: charset, to: .unicode).text }
        var found = ConvertOutcome(text: "")
        let finding = Self.milliseconds { found = Conversion.run(written, ConvertRequest()) }
        print("speed: \(String(format: "%.1f", megabytes)) MB to \(charset.rawValue) in \(String(format: "%.0f", writing)) ms, back in \(String(format: "%.0f", reading)) ms, back with the encoding found line by line in \(String(format: "%.0f", finding)) ms")
        #expect(read.utf8.count == found.text.utf8.count)
        #expect(found.keptLines.isEmpty)
        #expect(writing < 30_000 && reading < 30_000 && finding < 60_000)
    }

    @Test func detectingTheEncoding() {
        for charset in [VietCharset.tcvn3, .vniWindows, .unicode] {
            let text = Converter.convert(Self.large, from: .unicode, to: charset).text
            var verdict = Detection.Verdict.unsure
            let elapsed = Self.milliseconds { verdict = EncodingDetector.detect(text).verdict }
            print("speed: encoding of \(charset.rawValue) text found in \(String(format: "%.1f", elapsed)) ms")
            #expect(verdict == (charset == .unicode ? .unicode : .fontEncoding(charset)))
            #expect(elapsed < 5_000)
        }
    }
}
