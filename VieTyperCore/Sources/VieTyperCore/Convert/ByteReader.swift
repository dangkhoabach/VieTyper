import Foundation

/// Reads the text of a file whose encoding nobody wrote down.
public enum ByteReader {
    /// UTF-16 with a byte order mark and valid UTF-8 are read as such. Anything else is taken one
    /// byte a character, as Windows-1252: that is how text in a font encoding is stored, and it
    /// gives the same characters as the same text copied out of a document.
    public static func text(of data: Data) -> String {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]),
           let text = String(data: data, encoding: .utf16) {
            return text
        }
        let body = data.starts(with: [0xEF, 0xBB, 0xBF]) ? data.dropFirst(3) : data
        if let text = String(data: body, encoding: .utf8) { return text }
        return String(data: data, encoding: .windowsCP1252) ?? String(String.UnicodeScalarView(data.map { Unicode.Scalar($0) }))
    }
}
