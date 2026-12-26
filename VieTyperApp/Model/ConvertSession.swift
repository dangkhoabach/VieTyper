import Foundation
import Observation
import VieTyperCore

/// What became of the text on the Convert page.
struct ConvertReport: Equatable, Sendable {
    /// How the text was read.
    enum Reading: Equatable, Sendable {
        /// Unicode already, or nothing Vietnamese in it.
        case unicode
        /// The detector found this font encoding.
        case encoded(VietCharset)
        /// The user named the encoding.
        case chosen(VietCharset)
        /// Formatted text set in these old fonts, which tell the encoding by themselves.
        case fonts([String])
        /// Too little text to tell. Nothing was changed; these are the ways it can be read.
        case unsure([Choice])
    }

    /// One way to read a text the detector is unsure of, with a line of the text read that way.
    struct Choice: Equatable, Sendable, Identifiable {
        var charset: VietCharset
        var preview: String
        var id: VietCharset { charset }
    }

    enum Formatting: Equatable, Sendable {
        /// The text came without any.
        case none
        /// The result has the formatting of the text that came.
        case kept
        /// The text came formatted and the result is plain: only a conversion to Unicode keeps it.
        case dropped
    }

    var text: String
    /// The result with its formatting, as RTF.
    var rtf: Data?
    var reading: Reading
    var formatting = Formatting.none
    /// How many Vietnamese letters changed their encoding.
    var changed = 0
    /// Toned capitals that TCVN3 has no code for, written as small letters.
    var capitalsWithoutCode = 0
    /// How many signs and letters of other languages are codes of Vietnamese letters in the
    /// encoding the result is written in.
    var signsReadAsLetters = 0
    var convertedLines = 0
    /// Lines, counted from 0, left as they were among converted lines.
    var keptLines: [Int] = []
}

/// The text on the Convert page, what the user wants done with it, and the result.
///
/// Everything stays in memory: nothing is written anywhere but to the clipboard or the file the
/// user asks for, and nothing is kept once the text is cleared or the app quits.
@MainActor
@Observable
final class ConvertSession {
    /// The page's own: its text stays while the user looks at another page.
    static let shared = ConvertSession()

    /// Longer texts, in bytes of UTF-8, are converted off the main thread and shown in part.
    nonisolated static let backgroundSize = 200_000
    nonisolated static let sizeLimit = 20_000_000
    /// How many lines of a long text are shown.
    nonisolated static let shownLines = 2_000

    enum Message: Equatable {
        case clipboardEmpty, clipboardPrivate, clipboardDenied
        case tooLong
        /// A file that is not text, or cannot be opened. The value is its name.
        case unreadableFile(String)
        /// A kind of file that is not read, by its extension.
        case unsupportedFile(String)
        /// The file that was read is never written over.
        case wouldOverwrite
        case saveFailed(String)
        case copied
        case saved(String)

        var isFailure: Bool {
            switch self {
            case .copied, .saved: false
            default: true
            }
        }
    }

    enum Sample: CaseIterable {
        case letterInTCVN3, orderInVNI, plainUnicode
    }

    /// The text to convert. The page's field is bound to it while it is short.
    var text = "" {
        didSet {
            guard !isLoading, !text.utf8.elementsEqual(oldValue.utf8) else { return }
            // Edited by hand: the formatting that came with the text no longer belongs to it.
            forgetFileBeingRead()
            rich = nil
            message = nil
            refresh()
        }
    }

    var request = ConvertRequest() {
        didSet {
            guard request != oldValue else { return }
            if message?.isFailure == false { message = nil }
            refresh()
        }
    }

    /// The text as it came with its formatting, as RTF.
    private(set) var rich: Data?
    /// The file the text was read from.
    private(set) var file: URL?
    private var fileHadByteOrderMark = false

    private(set) var report: ConvertReport?
    /// A conversion is under way, or a file is being read.
    var isWorking: Bool { isConverting || isReading }
    private var isConverting = false
    private var isReading = false
    var message: Message?
    /// Goes up with every new text and every new result. Two texts that differ only in how their
    /// letters are composed are equal to Swift, so views cannot go by the strings alone.
    private(set) var revision = 0

    /// Goes up when the result of a text that was pasted, opened or chosen is there, for saying
    /// it to VoiceOver once. A text being typed does not count: that would speak at every key.
    private(set) var arrivals = 0
    private var arrivalIsDue = false

    /// The beginning of a long text, which is all the page shows of it.
    private(set) var shownText = ""
    private(set) var shownResult = ""
    /// The text, the result or both are longer than what the page shows.
    private(set) var showsOnlyTheBeginning = false

    private var isLoading = false
    private var inputIsCut = false
    private var work: Task<Void, Never>?
    private var generation = 0
    /// A file being read has a count of its own: a choice made meanwhile starts a conversion of
    /// the text that is there, and must not take the file away.
    private var reader: Task<Void, Never>?
    private var readings = 0

    var isEmpty: Bool { text.isEmpty }
    var isLong: Bool { text.utf8.count > Self.backgroundSize }
    /// There is a result to copy or save. A text whose encoding is not certain has none yet.
    var canUseResult: Bool {
        guard let report, !isWorking else { return false }
        if case .unsure = report.reading { return false }
        return true
    }

    // MARK: Text in

    func paste(from clipboard: ClipboardAccess) {
        switch clipboard.read() {
        case .text(let text, let rtf):
            guard max(text.utf8.count, rtf?.count ?? 0) <= Self.sizeLimit else { return message = .tooLong }
            // Formatted text alone that cannot be read: nothing is taken, the page stays as it is.
            if text.isEmpty, rtf.flatMap({ RTFConverter.toUnicode($0) }) == nil { return message = .clipboardEmpty }
            load(text: text, rtf: rtf)
        case .empty: message = .clipboardEmpty
        case .markedPrivate: message = .clipboardPrivate
        case .denied: message = .clipboardDenied
        }
    }

    func load(_ sample: Sample) {
        load(text: Self.text(of: sample))
    }

    func clear() {
        load(text: "")
    }

    /// Takes a new text, with its formatting when it has one.
    func load(text newText: String, rtf: Data? = nil, file: URL? = nil, hadByteOrderMark: Bool = false) {
        forgetFileBeingRead()
        isLoading = true
        text = newText
        // A clipboard with formatted text alone: its text is read out of the RTF.
        if newText.isEmpty, let rtf, let read = RTFConverter.toUnicode(rtf) { text = read.original }
        isLoading = false
        rich = rtf
        self.file = file
        fileHadByteOrderMark = hadByteOrderMark
        message = nil
        arrivalIsDue = !text.isEmpty
        refresh()
    }

    /// Reads a file of text: `.txt`, `.csv`, `.srt` and the like in any encoding, or `.rtf`.
    func open(_ url: URL) {
        forgetFileBeingRead()
        let reading = readings
        isReading = true
        message = nil
        reader = Task.detached(priority: .userInitiated) {
            let outcome = Self.read(url)
            await MainActor.run { [weak self] in
                guard let self, self.readings == reading else { return }
                self.isReading = false
                switch outcome {
                case .success(let loaded):
                    self.load(text: loaded.text, rtf: loaded.rtf, file: url, hadByteOrderMark: loaded.hadByteOrderMark)
                case .failure(let problem):
                    self.message = problem.message
                }
            }
        }
    }

    /// A newer text, or a newer file, takes the place of a file that is still being read.
    private func forgetFileBeingRead() {
        readings += 1
        reader?.cancel()
        isReading = false
    }

    // MARK: Result out

    func copyResult(to clipboard: ClipboardAccess) {
        guard canUseResult, let report else { return }
        clipboard.write(text: report.text, rtf: report.rtf)
        message = .copied
    }

    /// A name for the file the result is saved to, beside the file that was read.
    func suggestedFileName(untitled: String) -> String {
        let base = file?.deletingPathExtension().lastPathComponent ?? untitled
        let label = switch request.target {
        case .unicode, .unicodeCombining: "Unicode"
        case .tcvn3: "TCVN3"
        case .vniWindows: "VNI"
        }
        return "\(base) (\(label)).\(resultExtension)"
    }

    var resultExtension: String {
        if report?.rtf != nil { return "rtf" }
        let original = file?.pathExtension.lowercased() ?? ""
        return original.isEmpty || original == "rtf" ? "txt" : original
    }

    /// Writes the result as UTF-8, or as RTF when it has formatting.
    @discardableResult
    func save(to url: URL) -> Bool {
        guard canUseResult, let report else { return false }
        if let file, Self.isSameFile(url, file) {
            message = .wouldOverwrite
            return false
        }
        var data = Data()
        if let rtf = report.rtf, url.pathExtension.lowercased() == "rtf" {
            data = rtf
        } else {
            // Spreadsheet programs read a CSV file as UTF-8 only when it starts with the mark.
            if fileHadByteOrderMark || url.pathExtension.lowercased() == "csv" { data.append(contentsOf: [0xEF, 0xBB, 0xBF]) }
            data.append(contentsOf: report.text.utf8)
        }
        do {
            try data.write(to: url, options: .atomic)
            message = .saved(url.lastPathComponent)
            return true
        } catch {
            message = .saveFailed(error.localizedDescription)
            return false
        }
    }

    /// Whether two addresses lead to one file, however they are spelled: through a link, in other
    /// capitals on a volume that does not tell them apart, or under a second name of the file.
    nonisolated static func isSameFile(_ one: URL, _ other: URL) -> Bool {
        let one = one.resolvingSymlinksInPath().standardizedFileURL
        let other = other.resolvingSymlinksInPath().standardizedFileURL
        if one == other { return true }
        let identifiers = [one, other].map { try? $0.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier }
        guard let first = identifiers[0], let second = identifiers[1] else { return false }
        return first.isEqual(second)
    }

    // MARK: Converting

    /// Waits for a conversion or a file that is still being worked on.
    func settle() async {
        var seen = (-1, -1)
        while seen != (generation, readings) {
            seen = (generation, readings)
            await reader?.value
            await work?.value
        }
    }

    private func refresh() {
        generation += 1
        let generation = generation
        work?.cancel()
        isConverting = false
        revision += 1
        let beginning = Self.beginning(of: text)
        shownText = beginning.text
        inputIsCut = beginning.isCut
        showsOnlyTheBeginning = inputIsCut

        guard text.contains(where: { !$0.isWhitespace }) else { return show(nil) }
        guard max(text.utf8.count, rich?.count ?? 0) <= Self.sizeLimit else {
            message = .tooLong
            return show(nil)
        }
        let text = text, rich = rich, request = request
        guard max(text.utf8.count, rich?.count ?? 0) > Self.backgroundSize else {
            return show(Self.convert(text, rich: rich, request))
        }
        // The result of the text or the choice before this one is no longer the result.
        report = nil
        shownResult = ""
        isConverting = true
        work = Task.detached(priority: .userInitiated) {
            let report = Self.convert(text, rich: rich, request)
            await MainActor.run { [weak self] in
                // A text or a choice that came meanwhile has its own conversion under way.
                guard let self, self.generation == generation else { return }
                self.isConverting = false
                self.show(report)
            }
        }
    }

    private func show(_ report: ConvertReport?) {
        self.report = report
        let beginning = report.map { Self.beginning(of: $0.text) }
        shownResult = beginning?.text ?? ""
        showsOnlyTheBeginning = inputIsCut || beginning?.isCut == true
        revision += 1
        if arrivalIsDue, !isConverting {
            arrivalIsDue = false
            arrivals += 1
        }
    }

    /// The first lines of a text, all of it when it is short.
    nonisolated static func beginning(of text: String) -> (text: String, isCut: Bool) {
        guard text.utf8.count > backgroundSize else { return (text, false) }
        var lines = 0
        var bytes = 0
        var end = text.unicodeScalars.startIndex
        for index in text.unicodeScalars.indices {
            let scalar = text.unicodeScalars[index]
            bytes += UTF8.width(scalar)
            if scalar == "\n" { lines += 1 }
            end = text.unicodeScalars.index(after: index)
            if lines == shownLines || bytes >= backgroundSize { break }
        }
        return (String(text.unicodeScalars[..<end]), end < text.unicodeScalars.endIndex)
    }

    nonisolated static func convert(_ text: String, rich: Data?, _ request: ConvertRequest) -> ConvertReport {
        // Formatted text is read by its fonts, unless the user says it is Unicode as it stands.
        if let rich, request.source != .unicode,
           let read = RTFConverter.toUnicode(rich, source: request.source, capitalFont: request.capitalFont) {
            return convert(formatted: read, text: text, request)
        }
        let outcome = Conversion.run(text, request)
        var report = ConvertReport(text: outcome.text, reading: .unicode)
        if let source = request.source {
            report.reading = .chosen(source)
        } else if outcome.source == nil {
            report.reading = .unsure(choices(for: text, among: outcome.detection?.candidates ?? []))
        } else if let source = outcome.source, source.isFontEncoding {
            report.reading = .encoded(source)
        }
        report.changed = outcome.changed
        report.capitalsWithoutCode = outcome.capitalsWithoutCode
        report.signsReadAsLetters = outcome.signsReadAsLetters
        report.convertedLines = outcome.convertedLines
        report.keptLines = outcome.keptLines
        if rich != nil {
            // Said to be Unicode as it stands: converting to Unicode changes nothing, formatting included.
            let untouched = outcome.text.utf8.elementsEqual(text.utf8)
            report.rtf = untouched ? rich : nil
            report.formatting = untouched ? .kept : .dropped
        }
        return report
    }

    private nonisolated static func convert(formatted read: RTFConverter.Result, text: String, _ request: ConvertRequest) -> ConvertReport {
        var report = ConvertReport(text: read.text, reading: .unicode)
        if let source = request.source {
            report.reading = .chosen(source)
        } else if !read.oldFonts.isEmpty {
            report.reading = .fonts(read.oldFonts)
        } else {
            switch read.detection?.verdict {
            case .fontEncoding(let charset): report.reading = .encoded(charset)
            case .unsure:
                report.reading = .unsure(choices(for: read.original, among: read.detection?.candidates ?? []))
                report.rtf = read.rtf
                report.formatting = .kept
                return report
            default: break
            }
        }
        report.changed = read.changed
        var rest = request
        rest.source = .unicode
        rest.capitalFont = false
        guard rest != ConvertRequest(source: .unicode) else {
            report.rtf = read.rtf
            report.formatting = .kept
            return report
        }
        // Any other change is made on the plain text, read by its fonts first.
        let outcome = Conversion.run(read.text, rest)
        report.text = outcome.text
        report.changed += outcome.changed
        report.capitalsWithoutCode = outcome.capitalsWithoutCode
        report.signsReadAsLetters = outcome.signsReadAsLetters
        report.formatting = .dropped
        return report
    }

    /// The ways to read a text the detector is unsure of, each with the first line that the
    /// reading changes.
    private nonisolated static func choices(for text: String, among candidates: [VietCharset]) -> [ConvertReport.Choice] {
        let charsets = candidates.isEmpty ? VietCharset.allCases.filter(\.isFontEncoding) : candidates
        let lines = text.split(whereSeparator: \.isNewline).prefix(200)
        var choices = charsets.compactMap { charset -> ConvertReport.Choice? in
            for line in lines {
                let read = Converter.convert(String(line), from: charset, to: .unicode)
                if read.changed > 0 { return ConvertReport.Choice(charset: charset, preview: preview(read.text)) }
            }
            return nil
        }
        if let line = lines.first(where: { $0.unicodeScalars.contains { $0.value >= 0x80 } }) ?? lines.first {
            choices.append(ConvertReport.Choice(charset: .unicode, preview: preview(String(line))))
        }
        return choices
    }

    private nonisolated static func preview(_ line: String) -> String {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.count > 90 ? String(trimmed.prefix(90)) + "…" : trimmed
    }

    // MARK: Files

    struct Loaded: Sendable {
        var text: String
        var rtf: Data?
        var hadByteOrderMark = false
    }

    struct Problem: Error {
        var message: Message
    }

    /// Kinds of file that hold text but are not read here.
    nonisolated static let unsupportedExtensions: Set<String> = [
        "doc", "docx", "dot", "dotx", "xls", "xlsx", "ppt", "pptx", "pdf", "pages", "numbers", "key", "odt", "ods", "rtfd",
    ]

    nonisolated static func read(_ url: URL) -> Result<Loaded, Problem> {
        let name = url.lastPathComponent
        let kind = url.pathExtension.lowercased()
        if unsupportedExtensions.contains(kind) { return .failure(Problem(message: .unsupportedFile(kind))) }
        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > sizeLimit {
            return .failure(Problem(message: .tooLong))
        }
        guard let data = try? Data(contentsOf: url) else {
            return .failure(Problem(message: .unreadableFile(name)))
        }
        if data.starts(with: Array(#"{\rtf"#.utf8)) {
            guard let read = RTFConverter.toUnicode(data) else { return .failure(Problem(message: .unreadableFile(name))) }
            return .success(Loaded(text: read.original, rtf: data))
        }
        let hasUTF16Mark = data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])
        // A zero byte in a file that is not UTF-16: a program's own format, not text.
        if !hasUTF16Mark, data.prefix(8_192).contains(0) { return .failure(Problem(message: .unreadableFile(name))) }
        let hasMark = hasUTF16Mark || data.starts(with: [0xEF, 0xBB, 0xBF])
        return .success(Loaded(text: ByteReader.text(of: data), hadByteOrderMark: hasMark))
    }

    // MARK: Samples

    /// Made-up texts to try the page with. The old encodings are written from the Unicode text.
    nonisolated static func text(of sample: Sample) -> String {
        switch sample {
        case .letterInTCVN3:
            Converter.convert("""
            Kính gửi: Quý khách hàng
            Bảng giá mới áp dụng từ ngày 01/01/2027, mời anh chị xem tệp gửi kèm.
            Mọi thắc mắc xin gọi phòng kinh doanh trong giờ làm việc.
            Trân trọng cảm ơn.
            """, from: .unicode, to: .tcvn3).text
        case .orderInVNI:
            Converter.convert("""
            Đơn hàng số 0147
            Người nhận: chị Lan, phường Sông Xanh
            2 hộp trà sen, 1 túi cà phê rang xay
            Giao trước 17 giờ thứ Sáu, gọi trước khi đến.
            """, from: .unicode, to: .vniWindows).text
        case .plainUnicode:
            """
            Hoà bình, thuỷ chung, khoẻ mạnh.
            Thử bỏ dấu, đổi chữ hoa hay đổi cách đặt dấu thanh với mấy dòng này.
            """
        }
    }
}
