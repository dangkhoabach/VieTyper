/// What the detector makes of a text.
public struct Detection: Equatable, Sendable {
    public enum Verdict: Equatable, Sendable {
        /// Nothing to convert: the text is Unicode already, or is not Vietnamese in any encoding
        /// known here.
        case unicode
        /// The text is Vietnamese when read in this font encoding.
        case fontEncoding(VietCharset)
        /// The text may be in one of `candidates`, and there is too little of it to tell.
        case unsure
    }

    public var verdict: Verdict
    /// The font encodings that make Vietnamese of the text, the likeliest first.
    public var candidates: [VietCharset]

    public init(verdict: Verdict, candidates: [VietCharset] = []) {
        self.verdict = verdict
        self.candidates = candidates
    }
}

/// Tells which encoding a Vietnamese text is in, by reading it each way and counting the words
/// that come out as Vietnamese syllables.
///
/// A font encoding uses the codes of ordinary Latin-1 characters, so a single word can be right in
/// two readings at once ("Mét" is a word, and is "Một" in TCVN3), and a sign such as © or × is a
/// letter in TCVN3. The detector therefore answers `unsure` rather than guess from little text.
public enum EncodingDetector {
    /// How many words must speak for a font encoding before it is believed.
    static let minimumEvidence = 4
    /// The share of the words in question that a font encoding must turn into Vietnamese.
    static let convincingShare = 0.9
    /// Below this share a font encoding is not even offered.
    static let openShare = 0.5
    /// How far a reading must be ahead of the text as written, as a share of the words in question.
    static let lead = 0.2
    /// A font encoding with too few words for it is not offered when the plain ASCII words that are
    /// not Vietnamese syllables outnumber its words this many times: the text is another language.
    static let foreignWordsThatOutweighOne = 4
    /// Only this much of a long text is looked at.
    static let sampleLength = 65_536

    static let fontEncodings: [VietCharset] = [.tcvn3, .vniWindows]

    public static func detect(_ text: String) -> Detection {
        var whole = Tally()
        var speakingFor: [VietCharset: Tally] = [:]
        let memo = WordMemo()
        for line in text.unicodeScalars.prefix(sampleLength).split(whereSeparator: { TextLines.endsLine($0.value) }) {
            let tally = tally(line, memo: memo)
            whole.add(tally)
            for charset in fontEncodings where !speaksAgainst(charset, tally) {
                speakingFor[charset, default: Tally()].add(tally)
            }
        }
        return judge(whole, speakingFor: speakingFor)
    }

    /// The verdict on a single line.
    static func judge(line tally: Tally) -> Detection {
        var speakingFor: [VietCharset: Tally] = [:]
        for charset in fontEncodings where !speaksAgainst(charset, tally) { speakingFor[charset] = tally }
        return judge(tally, speakingFor: speakingFor)
    }

    /// Whether a line does not read as Vietnamese in `charset`: the encoding makes nothing of its
    /// words, or the line is plainly another language. Such a line is left as it is among lines
    /// in the encoding, and does not count against the encoding either.
    static func speaksAgainst(_ charset: VietCharset, _ tally: Tally) -> Bool {
        guard let evidence = tally.evidence[charset] else { return false }
        if tally.hasUnicodeLetter { return true }
        if evidence.inQuestion > evidence.unexplained {
            return evidence.read == 0 || isOutweighed(evidence, in: tally) || restsOnSignsAmongForeignWords(evidence, in: tally)
        }
        if evidence.single > 0 { return readsAsAnotherLanguage(tally) }
        return evidence.unexplained > 0
    }

    /// How one font encoding reads the words of a text that have a character outside ASCII.
    struct Evidence: Equatable {
        /// Words the encoding changes into Vietnamese and that are not Vietnamese as written.
        var onlyRead = 0
        /// Words that are Vietnamese as written and no longer are when read in the encoding.
        var onlyWritten = 0
        /// Words that are Vietnamese both ways.
        var both = 0
        /// Words the encoding changes that are Vietnamese neither way.
        var neither = 0
        /// Words the encoding leaves alone and that are not Vietnamese as written.
        var unexplained = 0
        /// Words of a single character that the encoding reads as a letter: © × ½ µ and the like.
        /// One character says nothing about its encoding.
        var single = 0
        var singleRead = 0
        /// How many of the words the encoding reads as Vietnamese have a code that is a letter
        /// in Latin-1 too. The others are made of ASCII letters and codes that are signs as
        /// written (µ × ¶ and the like), which text in any language can hold: "5 µm", "n×n".
        var lettered = 0
        /// The different words the encoding reads as Vietnamese, up to as many as it takes to
        /// believe it. The same word many times over is one witness, not many.
        var different: Set<[UInt32]> = []

        var read: Int { onlyRead + both }
        var inQuestion: Int { onlyRead + onlyWritten + both + neither + unexplained }
        /// The share of the words in question that the encoding turns into Vietnamese.
        var share: Double { inQuestion == 0 ? 0 : Double(read) / Double(inQuestion) }
        /// How far the encoding is ahead of the text as written, as a share of the same words.
        var ahead: Double { inQuestion == 0 ? 0 : Double(onlyRead - onlyWritten) / Double(inQuestion) }

        mutating func add(_ other: Evidence) {
            onlyRead += other.onlyRead
            onlyWritten += other.onlyWritten
            both += other.both
            neither += other.neither
            unexplained += other.unexplained
            single += other.single
            singleRead += other.singleRead
            lettered += other.lettered
            for word in other.different where different.count < EncodingDetector.minimumEvidence { different.insert(word) }
        }

        /// Counts a word that the encoding reads as Vietnamese.
        mutating func witness(_ word: [UInt32]) {
            if word.contains(where: { $0 >= 0xC0 && $0 < 0x100 && $0 != 0xD7 && $0 != 0xF7 }) { lettered += 1 }
            if different.count < EncodingDetector.minimumEvidence { different.insert(word) }
        }
    }

    struct Tally: Equatable {
        var evidence: [VietCharset: Evidence] = [.tcvn3: Evidence(), .vniWindows: Evidence()]
        /// Whether the text has a Vietnamese letter outside Latin-1, which no font encoding uses.
        var hasUnicodeLetter = false
        /// Words of plain ASCII, two letters or more, and how many of them are Vietnamese syllables.
        var asciiWords = 0
        var asciiSyllables = 0

        mutating func add(_ other: Tally) {
            for (charset, evidence) in other.evidence { self.evidence[charset, default: Evidence()].add(evidence) }
            hasUnicodeLetter = hasUnicodeLetter || other.hasUnicodeLetter
            asciiWords += other.asciiWords
            asciiSyllables += other.asciiSyllables
        }
    }

    static func tally<Scalars: Sequence<Unicode.Scalar>>(
        _ scalars: Scalars, for charsets: [VietCharset] = fontEncodings, memo: WordMemo = WordMemo()
    ) -> Tally {
        var tally = Tally()
        var word: [UInt32] = []
        var isWitness = false
        var reading: [UInt32] = []
        func close() {
            defer {
                word.removeAll(keepingCapacity: true)
                isWitness = false
            }
            guard isWitness else {
                if word.count >= 2 {
                    tally.asciiWords += 1
                    if memo.isVietnamese(word, plain: true) { tally.asciiSyllables += 1 }
                }
                return
            }
            let written = memo.isVietnamese(word)
            for charset in charsets {
                guard let table = CodeTable.table(for: charset) else { continue }
                reading.removeAll(keepingCapacity: true)
                table.read(word, into: &reading)
                var evidence = tally.evidence[charset] ?? Evidence()
                if reading == word {
                    if !written, word.count > 1 { evidence.unexplained += 1 }
                } else if word.count == 1 {
                    evidence.single += 1
                    if memo.isVietnamese(reading) { evidence.singleRead += 1 }
                } else {
                    switch (memo.isVietnamese(reading), written) {
                    case (true, false):
                        evidence.onlyRead += 1
                        evidence.witness(word)
                    case (false, true): evidence.onlyWritten += 1
                    case (true, true):
                        evidence.both += 1
                        evidence.witness(word)
                    case (false, false): evidence.neither += 1
                    }
                }
                tally.evidence[charset] = evidence
            }
        }
        for scalar in scalars {
            let value = scalar.value
            if value < 0x80 {
                if value | 0x20 >= 0x61, value | 0x20 <= 0x7A {
                    word.append(value)
                } else {
                    close()
                }
            } else if scalar.properties.isWhitespace || (value >= 0x100 && !scalar.properties.isAlphabetic) {
                // Punctuation outside Latin-1 (curly quotes, dashes) is no code of a font encoding.
                close()
            } else {
                word.append(value)
                isWitness = true
                if value >= 0x100, VietAlphabet.parts[value] != nil { tally.hasUnicodeLetter = true }
            }
        }
        close()
        return tally
    }

    /// - Parameter speakingFor: For each font encoding, the tally of the lines that do not speak
    ///   against it. A text in a font encoding often has lines in another language, and those must
    ///   not weigh on the lines beside them.
    static func judge(_ tally: Tally, speakingFor: [VietCharset: Tally]) -> Detection {
        if tally.hasUnicodeLetter { return Detection(verdict: .unicode) }
        var convincing: [VietCharset] = []
        var open: [VietCharset] = []
        var singlesOnly: [VietCharset] = []
        for charset in fontEncodings {
            if let lines = speakingFor[charset], let own = lines.evidence[charset], own.different.count >= minimumEvidence,
               own.share >= convincingShare, own.ahead >= lead, !restsOnSignsAmongForeignWords(own, in: lines) {
                convincing.append(charset)
                continue
            }
            guard let evidence = tally.evidence[charset] else { continue }
            guard evidence.inQuestion > 0 else {
                if evidence.singleRead > 0 { singlesOnly.append(charset) }
                continue
            }
            if evidence.read > 0, evidence.share >= openShare, evidence.ahead > -lead,
               !isOutweighed(evidence, in: tally) {
                open.append(charset)
            }
        }
        func likeliestFirst(_ charsets: [VietCharset]) -> [VietCharset] {
            charsets.sorted { (tally.evidence[$0]?.read ?? 0) > (tally.evidence[$1]?.read ?? 0) }
        }
        if convincing.count == 1 { return Detection(verdict: .fontEncoding(convincing[0]), candidates: convincing) }
        if !convincing.isEmpty || !open.isEmpty {
            return Detection(verdict: .unsure, candidates: likeliestFirst(convincing + open))
        }
        // Nothing but single characters could be letters. Among words that are not Vietnamese
        // they are signs; alone, or among Vietnamese words, nobody can tell.
        if !singlesOnly.isEmpty, !readsAsAnotherLanguage(tally) {
            return Detection(verdict: .unsure, candidates: singlesOnly)
        }
        return Detection(verdict: .unicode)
    }

    /// Whether the plain ASCII words that are not Vietnamese syllables outnumber the words that
    /// speak for a font encoding by so much that the text must be another language.
    static func isOutweighed(_ evidence: Evidence, in tally: Tally) -> Bool {
        tally.asciiWords - tally.asciiSyllables >= evidence.read * foreignWordsThatOutweighOne
    }

    /// Whether every word that speaks for a font encoding is made of ASCII letters and signs,
    /// with no letter of Latin-1 in it, while the plain words around are not Vietnamese
    /// syllables: "a 5 µm filter", "an n×n matrix". That is another language with a sign in it.
    static func restsOnSignsAmongForeignWords(_ evidence: Evidence, in tally: Tally) -> Bool {
        evidence.read > 0 && evidence.lettered == 0
            && (tally.asciiWords - tally.asciiSyllables) * 2 > evidence.different.count
    }

    /// Whether the plain ASCII words around say the text is not Vietnamese: in Vietnamese written
    /// in a font encoding, a word without marks is still a Vietnamese syllable.
    static func readsAsAnotherLanguage(_ tally: Tally) -> Bool {
        tally.asciiWords >= 2 && tally.asciiSyllables * 2 < tally.asciiWords
    }
}

extension CodeTable {
    /// The letter that starts with `code`: with `next` when the two make a pair, alone otherwise.
    /// A code that stands for no letter is returned as it is.
    func letter(_ code: UInt32, _ next: UInt32?) -> (letter: UInt32, isPair: Bool) {
        guard code < 0x100 else { return (code, false) }
        if startsPair[Int(code)], let next, next < 0x100, let pair = pairs[UInt16(code) << 8 | UInt16(next)] {
            return (pair, true)
        }
        return (single[Int(code)] != 0 ? single[Int(code)] : code, false)
    }

    /// Reads `codes` as letters of this encoding, onto the end of `letters`.
    func read(_ codes: [UInt32], into letters: inout [UInt32]) {
        var index = 0
        while index < codes.count {
            let found = letter(codes[index], index + 1 < codes.count ? codes[index + 1] : nil)
            letters.append(found.letter)
            index += found.isPair ? 2 : 1
        }
    }
}

/// Tells a Vietnamese word from anything else, in Unicode text.
enum VietWord {
    /// Whether the letters are one Vietnamese syllable, with at most one tone, on a vowel that
    /// can carry it.
    static func isSyllable(_ word: ArraySlice<UInt32>) -> Bool {
        var letters: [Letter] = []
        letters.reserveCapacity(word.count)
        var tone = Tone.none
        var toneAt = 0
        for value in word {
            if let parts = VietAlphabet.parts[value] {
                if parts.tone != .none {
                    guard tone == .none else { return false }
                    tone = parts.tone
                    toneAt = letters.count
                }
                letters.append(Letter(base: parts.base, upper: false, mark: parts.mark))
            } else if value < 0x80, value | 0x20 >= 0x61, value | 0x20 <= 0x7A, let scalar = Unicode.Scalar(value | 0x20) {
                letters.append(Letter(base: Character(scalar), upper: false))
            } else {
                return false
            }
        }
        guard SyllableTable.standard.isSyllable(letters) else { return false }
        let shape = SyllableShape(letters)
        if shape.hasStopCoda, !tone.fitsStopCoda { return false }
        guard tone != .none else { return true }
        return toneAt == shape.toneIndex(in: letters, modernStyle: true)
            || toneAt == shape.toneIndex(in: letters, modernStyle: false)
    }

    /// Whether every run of letters in `word` that has a letter outside ASCII is a Vietnamese
    /// syllable, and there is at least one. Signs and punctuation separate the runs.
    static func isVietnamese(_ word: [UInt32]) -> Bool {
        var found = false
        var start = 0
        var hasWideLetter = false
        func closes(_ end: Int) -> Bool {
            defer {
                start = end + 1
                hasWideLetter = false
            }
            guard hasWideLetter else { return true }
            found = true
            return isSyllable(word[start..<end])
        }
        for (index, value) in word.enumerated() {
            if value < 0x80 { continue }
            if VietAlphabet.parts[value] != nil || Unicode.Scalar(value)?.properties.isAlphabetic == true {
                hasWideLetter = true
            } else if !closes(index) {
                return false
            }
        }
        return closes(word.count) && found
    }
}

/// Remembers which words are Vietnamese. A long text repeats its words, and looking one up is
/// much quicker than taking it apart again.
final class WordMemo {
    private var answers: [[UInt32]: Bool] = [:]
    private var plainAnswers: [[UInt32]: Bool] = [:]

    /// - Parameter plain: The word is plain ASCII, and the question is whether it is a syllable.
    func isVietnamese(_ word: [UInt32], plain: Bool = false) -> Bool {
        if let known = plain ? plainAnswers[word] : answers[word] { return known }
        let answer = plain ? VietWord.isSyllable(word[...]) : VietWord.isVietnamese(word)
        // Text made of words that never repeat is not worth remembering without end.
        if plain {
            if plainAnswers.count < 50_000 { plainAnswers[word] = answer }
        } else if answers.count < 50_000 {
            answers[word] = answer
        }
        return answer
    }
}
