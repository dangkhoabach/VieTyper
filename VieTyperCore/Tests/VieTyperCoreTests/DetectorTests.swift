import Testing
@testable import VieTyperCore

/// The detector on invented text of every length, in every encoding.
@Suite(.serialized) struct DetectorTests {
    enum Outcome { case right, unsure, wrong }

    static let sizes = [1, 2, 3, 4, 6, 10, 20]

    /// Every run of `size` words of the Vietnamese samples.
    static func windows(of size: Int) -> [String] {
        DetectorSamples.vietnamese.flatMap { text -> [String] in
            let words = text.split(whereSeparator: \.isWhitespace)
            guard words.count >= size else { return [] }
            return (0...(words.count - size)).map { words[$0..<($0 + size)].joined(separator: " ") }
        }
    }

    static func outcome(_ sample: String, expecting charset: VietCharset) -> Outcome {
        switch EncodingDetector.detect(sample).verdict {
        case .unsure: .unsure
        case .unicode: charset == .unicode ? .right : .wrong
        case .fontEncoding(let found): found == charset ? .right : .wrong
        }
    }

    /// The samples of one length in one encoding. Text that is the same in the encoding as in
    /// Unicode, or has nothing outside ASCII, has nothing to detect and is left out.
    static func samples(of size: Int, in charset: VietCharset) -> [String] {
        windows(of: size).compactMap { window in
            let written = Converter.convert(window, from: .unicode, to: charset).text
            guard !written.unicodeScalars.allSatisfy(\.isASCII) else { return nil }
            if charset != .unicode, written.utf8.elementsEqual(window.utf8) { return nil }
            return written
        }
    }

    @Test func samplesOfEveryLength() {
        var total = 0
        for size in Self.sizes {
            for charset in [VietCharset.tcvn3, .vniWindows, .unicode] {
                let samples = Self.samples(of: size, in: charset)
                var right = 0, unsure = 0, wrong: [String] = []
                for sample in samples {
                    switch Self.outcome(sample, expecting: charset) {
                    case .right: right += 1
                    case .unsure: unsure += 1
                    case .wrong: wrong.append(sample)
                    }
                }
                total += samples.count
                print("detector: \(size) words, \(charset.rawValue): \(samples.count) samples, \(right) right, \(unsure) unsure, \(wrong.count) wrong")
                for sample in wrong.prefix(5) { print("detector:   wrong: \(sample)") }
                // Never a wrong answer, whatever the length.
                #expect(wrong.isEmpty, "\(size) words in \(charset)")
                // From ten words on, hardly ever "unsure".
                if size >= 10 { #expect(unsure * 100 <= samples.count, "\(size) words in \(charset)") }
            }
        }
        print("detector: \(total) samples")
        #expect(total > 9_000)
    }

    @Test func foreignTextIsLeftAlone() {
        #expect(DetectorSamples.foreignLines.count >= 200)
        var unsure: [String] = []
        for line in DetectorSamples.foreignLines {
            switch EncodingDetector.detect(line).verdict {
            case .unicode: break
            case .unsure: unsure.append(line)
            case .fontEncoding(let charset): Issue.record("read as \(charset): \(line)")
            }
        }
        print("detector: \(DetectorSamples.foreignLines.count) foreign lines, \(unsure.count) unsure")
        for line in unsure { print("detector:   unsure: \(line)") }
    }
}
