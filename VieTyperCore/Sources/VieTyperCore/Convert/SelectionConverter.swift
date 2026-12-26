/// Converts the text selected in an application from an old encoding to Unicode, where it stands.
///
/// Nothing is asked and nothing is shown: when the selection cannot be read, or its encoding
/// cannot be told, it is left exactly as it is.
public enum SelectionConverter {
    /// The longest selection that is converted, in UTF-16 units.
    public static let longestSelection = 200_000

    public enum Outcome: Equatable, Sendable {
        /// The selection was replaced. The value is how many letters changed.
        case converted(letters: Int)
        case nothingSelected
        case tooLong
        /// The application did not hand over the text of its selection.
        case unreadable
        /// Unicode already, or too little text to tell its encoding.
        case nothingToConvert
    }

    /// - Parameter shortSource: The font encoding a selection too short to tell is read in.
    @discardableResult
    public static func convertSelection(in client: TextClient, shortSource: VietCharset? = nil) -> Outcome {
        guard let selection = client.selection(), selection.length > 0 else { return .nothingSelected }
        guard selection.length <= longestSelection else { return .tooLong }
        // An application may hand over less than it was asked for, or a copy that is behind its
        // document. Only a text as long as the selection is taken for the selection.
        guard let text = client.text(in: selection), text.utf16.count == selection.length else { return .unreadable }
        // A picture or a file in the selection would be lost with the text that replaces it.
        guard !text.unicodeScalars.contains("\u{FFFC}") else { return .unreadable }
        guard let outcome = Conversion.toUnicode(text, shortSource: shortSource) else { return .nothingToConvert }
        client.insert(outcome.text, replacing: selection)
        return .converted(letters: outcome.changed)
    }
}
