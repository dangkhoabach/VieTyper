import AppKit
import Observation
import VieTyperCore

/// A conversion to Unicode that asks nothing, for the Services menu and the menu bar panel: the
/// text is converted when its encoding is certain, and left alone when it is not.
enum QuietConversion {
    struct Converted: Equatable, Sendable {
        var text: String
        /// The text with its formatting, when it came with one.
        var rtf: Data?
        var letters: Int
        /// The encoding it was in. Nil for formatted text in old fonts of more than one encoding.
        var source: VietCharset?
    }

    enum Outcome: Equatable, Sendable {
        case converted(Converted)
        /// Unicode already, or not Vietnamese.
        case nothingToConvert
        /// Too little text to tell its encoding.
        case unsure
        case tooLong
    }

    /// - Parameter shortSource: The font encoding a text too short to tell is read in.
    nonisolated static func run(text: String, rtf: Data?, shortSource: VietCharset?) -> Outcome {
        guard max(text.utf8.count, rtf?.count ?? 0) <= ConvertSession.sizeLimit else { return .tooLong }
        if let rtf, let read = RTFConverter.toUnicode(rtf), read.changed > 0 {
            var charsets = Set(read.oldFonts.compactMap { LegacyFont.named($0)?.charset })
            if case .fontEncoding(let charset)? = read.detection?.verdict { charsets.insert(charset) }
            return .converted(Converted(
                text: read.text, rtf: read.rtf, letters: read.changed, source: charsets.count == 1 ? charsets.first : nil))
        }
        if let outcome = Conversion.toUnicode(text, shortSource: shortSource) {
            return .converted(Converted(text: outcome.text, rtf: nil, letters: outcome.changed, source: outcome.source))
        }
        return EncodingDetector.detect(text).verdict == .unsure ? .unsure : .nothingToConvert
    }
}

/// The button of the menu bar panel: converts what is on the clipboard and says what it did.
/// The clipboard is read when the button is pressed, never before.
@MainActor
@Observable
final class ClipboardConverter {
    static let shared = ClipboardConverter()

    enum Report: Equatable {
        case converted(source: VietCharset?, letters: Int)
        case nothingToConvert, unsure, tooLong
        case empty, markedPrivate, denied
        /// Something else was copied while the text was being converted. Nothing was written.
        case changedMeanwhile
    }

    private(set) var report: Report?
    private(set) var isWorking = false

    /// The panel was opened anew: what the last press did is no longer news.
    func forget() {
        if !isWorking { report = nil }
    }

    func convert(_ clipboard: ClipboardAccess, shortSource: VietCharset?) async {
        guard !isWorking else { return }
        switch clipboard.read() {
        case .empty: report = .empty
        case .markedPrivate: report = .markedPrivate
        case .denied: report = .denied
        case .text(let text, let rtf):
            let count = clipboard.changeCount
            isWorking = true
            defer { isWorking = false }
            // Off the main thread: a long text takes a moment.
            let outcome = await Task.detached(priority: .userInitiated) {
                QuietConversion.run(text: text, rtf: rtf, shortSource: shortSource)
            }.value
            switch outcome {
            case .converted(let result):
                // What was copied meanwhile is what the user wants on the clipboard now.
                guard clipboard.changeCount == count else { return report = .changedMeanwhile }
                clipboard.write(text: result.text, rtf: result.rtf)
                report = .converted(source: result.source, letters: result.letters)
            case .nothingToConvert: report = .nothingToConvert
            case .unsure: report = .unsure
            case .tooLong: report = .tooLong
            }
        }
    }
}

/// The entry of the Services menu, "Convert to Unicode with VieTyper": the application hands
/// over the selected text, and replaces it with what is written back.
@MainActor
final class ConvertServiceProvider: NSObject {
    static let shared = ConvertServiceProvider()

    /// Named in the app's Info.plist. Nothing is written back when there is nothing to convert
    /// or no telling: the selection then stays as it is, and the application is told that the
    /// service did nothing. The words go to the system's log, so they never hold any of the text.
    @objc func convertToUnicode(_ pasteboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        let selection = SystemClipboard(pasteboard: pasteboard)
        guard case .text(let text, let rtf) = selection.read(),
              case .converted(let result) = QuietConversion.run(
                  text: text, rtf: rtf, shortSource: SettingsStore.shared.settings.convertShortSelectionSource)
        else {
            NSSound.beep()
            error.pointee = "VieTyper found no text in an old Vietnamese encoding to convert." as NSString
            return
        }
        pasteboard.clearContents()
        if let rtf = result.rtf { pasteboard.setData(rtf, forType: .rtf) }
        pasteboard.setString(result.text, forType: .string)
    }
}
