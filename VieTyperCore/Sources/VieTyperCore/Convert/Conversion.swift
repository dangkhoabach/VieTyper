/// What to do with a text.
public struct ConvertRequest: Equatable, Sendable {
    /// The encoding the text is in, or nil to work it out from the text.
    public var source: VietCharset?
    /// With TCVN3 as the source: the text was in a font that draws capitals only.
    public var capitalFont = false
    public var target = VietCharset.unicode
    public var removesMarks = false
    public var tonePlacement = TonePlacement.asWritten
    public var letterCase = LetterCase.asWritten

    public init(
        source: VietCharset? = nil, capitalFont: Bool = false, target: VietCharset = .unicode,
        removesMarks: Bool = false, tonePlacement: TonePlacement = .asWritten, letterCase: LetterCase = .asWritten
    ) {
        self.source = source
        self.capitalFont = capitalFont
        self.target = target
        self.removesMarks = removesMarks
        self.tonePlacement = tonePlacement
        self.letterCase = letterCase
    }
}

/// What came of a request.
public struct ConvertOutcome: Equatable, Sendable {
    public var text: String
    /// What the detector made of the text. Nil when the request named the encoding.
    public var detection: Detection?
    /// The encoding the text was read in. Nil when the detector was unsure: nothing was changed.
    public var source: VietCharset?
    /// How many Vietnamese letters changed their encoding.
    public var changed = 0
    public var capitalsWithoutCode = 0
    /// How many characters that are no Vietnamese letters are codes of Vietnamese letters in the
    /// font encoding the text was written in, and will be read as those letters there.
    public var signsReadAsLetters = 0
    /// How many lines were read in a font encoding the detector found.
    public var convertedLines = 0
    /// The lines, counted from 0, that were left exactly as they were among lines in a font
    /// encoding, because they do not read as Vietnamese in it.
    public var keptLines: [Int] = []
}

/// Converts a whole text: finds its encoding when asked to, line by line where the text is
/// mixed, then applies the changes of the request.
public enum Conversion {
    public static func run(_ text: String, _ request: ConvertRequest) -> ConvertOutcome {
        var text = text
        text.makeContiguousUTF8()
        var outcome = ConvertOutcome(text: "")
        if let source = request.source {
            outcome.source = source
            outcome.text = convert(text[...], from: source, request, into: &outcome)
            return outcome
        }
        let detection = EncodingDetector.detect(text)
        outcome.detection = detection
        let found: VietCharset?
        switch detection.verdict {
        case .unsure:
            outcome.text = text
            return outcome
        case .fontEncoding(let charset): found = charset
        case .unicode: found = nil
        }
        outcome.source = found ?? .unicode

        // Lines that take the same treatment are converted together.
        var output = ""
        output.reserveCapacity(text.utf8.count)
        var pending: (start: String.Index, source: VietCharset?)?
        func flush(upTo end: String.Index) {
            guard let stretch = pending else { return }
            let part = text[stretch.start..<end]
            if let source = stretch.source {
                output += convert(part, from: source, request, into: &outcome)
            } else {
                output += part
            }
        }
        let memo = WordMemo()
        var lineStart = text.startIndex
        var lineNumber = 0
        for lineEnd in TextLines.ends(in: text) {
            let line = text[lineStart..<lineEnd]
            let source = reading(of: line, in: found, memo: memo)
            if source == nil { outcome.keptLines.append(lineNumber) }
            if let source, source.isFontEncoding {
                outcome.convertedLines += 1
                if outcome.source == .unicode { outcome.source = source }
            }
            if pending == nil {
                pending = (lineStart, source)
            } else if pending?.source != source {
                flush(upTo: lineStart)
                pending = (lineStart, source)
            }
            lineStart = lineEnd
            lineNumber += 1
        }
        flush(upTo: text.endIndex)
        outcome.text = output
        return outcome
    }

    /// Converts `text` to Unicode without asking anything, for a selection or the clipboard.
    /// Returns nil when there is nothing to change or the encoding cannot be told.
    ///
    /// - Parameter shortSource: The font encoding to read the text in when there is too little
    ///   of it to tell. It is used only when every word of the text reads as Vietnamese in it,
    ///   and at least one of them is not Vietnamese as it stands.
    public static func toUnicode(_ text: String, shortSource: VietCharset? = nil) -> ConvertOutcome? {
        var outcome = run(text, ConvertRequest())
        if outcome.detection?.verdict == .unsure, let shortSource, shortSource.isFontEncoding,
           outcome.detection?.candidates.contains(shortSource) == true {
            // At least one word must be Vietnamese only when read in the encoding: text whose
            // every word is Vietnamese as it stands is Unicode, and reading it again would spoil it.
            let tally = EncodingDetector.tally(text.unicodeScalars, for: [shortSource])
            if let evidence = tally.evidence[shortSource], evidence.onlyRead > 0,
               evidence.onlyWritten + evidence.neither + evidence.unexplained + evidence.single - evidence.singleRead == 0 {
                outcome = run(text, ConvertRequest(source: shortSource))
            }
        }
        guard outcome.source != nil, !outcome.text.utf8.elementsEqual(text.utf8) else { return nil }
        return outcome
    }

    /// How each line of `text` is to be read once the detector has spoken: an encoding, or nil to
    /// leave the line exactly as it is. Empty when the detector is unsure.
    static func lineReadings(of text: String) -> (detection: Detection, lines: [VietCharset?]) {
        let detection = EncodingDetector.detect(text)
        let found: VietCharset?
        switch detection.verdict {
        case .unsure: return (detection, [])
        case .fontEncoding(let charset): found = charset
        case .unicode: found = nil
        }
        let memo = WordMemo()
        var lines: [VietCharset?] = []
        var lineStart = text.startIndex
        for lineEnd in TextLines.ends(in: text) {
            lines.append(reading(of: text[lineStart..<lineEnd], in: found, memo: memo))
            lineStart = lineEnd
        }
        return (detection, lines)
    }

    /// How one line is to be read: an encoding, or nil to leave the line exactly as it is.
    /// `found` is the font encoding of the text as a whole, if it has one.
    private static func reading(of line: Substring, in found: VietCharset?, memo: WordMemo) -> VietCharset? {
        guard line.unicodeScalars.contains(where: { $0.value >= 0x80 && $0.value < 0x100 }) else {
            return found ?? .unicode
        }
        guard let found else {
            // In a text that is Unicode, a line counts as a font encoding only on its own evidence.
            if line.unicodeScalars.contains(where: { $0.value >= 0x100 && VietAlphabet.parts[$0.value] != nil }) {
                return .unicode
            }
            let tally = EncodingDetector.tally(line.unicodeScalars, memo: memo)
            if case .fontEncoding(let charset) = EncodingDetector.judge(line: tally).verdict { return charset }
            return .unicode
        }
        let tally = EncodingDetector.tally(line.unicodeScalars, for: [found], memo: memo)
        if tally.hasUnicodeLetter { return .unicode }
        return EncodingDetector.speaksAgainst(found, tally) ? nil : found
    }

    private static func convert(
        _ text: Substring, from source: VietCharset, _ request: ConvertRequest, into outcome: inout ConvertOutcome
    ) -> String {
        let read = Converter.decode(String(text), from: source, capitalFont: request.capitalFont && source == .tcvn3)
        var unicode = read.text
        unicode = TextTransforms.placingTones(request.tonePlacement, in: unicode)
        if request.removesMarks { unicode = TextTransforms.removingMarks(from: unicode) }
        unicode = TextTransforms.applying(request.letterCase, to: unicode)
        let written = Converter.encode(unicode, to: request.target)
        if source != request.target { outcome.changed += max(read.changed, written.changed) }
        outcome.capitalsWithoutCode += written.capitalsWithoutCode
        outcome.signsReadAsLetters += written.signsReadAsLetters
        return written.text
    }
}
