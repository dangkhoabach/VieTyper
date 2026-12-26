/// Where the lines of a text end.
///
/// A line feed ends a line, and so does what other programs end lines and paragraphs with: a
/// carriage return (with a line feed after it the two are one ending), a vertical tab and a form
/// feed (a line break and a page break in text taken out of a word processor), and Unicode's
/// line and paragraph separators.
public enum TextLines {
    public static func endsLine(_ value: UInt32) -> Bool {
        (value >= 0x0A && value <= 0x0D) || value == 0x2028 || value == 0x2029
    }

    /// The end of every line of `text`, each just past the line's ending. The last one is the
    /// end of the text.
    static func ends(in text: String) -> [String.Index] {
        let utf8 = text.utf8
        var ends: [String.Index] = []
        let fast: Void? = utf8.withContiguousStorageIfAvailable { bytes in
            let count = bytes.count
            var index = 0
            while index < count {
                let byte = bytes[index]
                // Nearly every byte is neither a control character nor the start of a separator.
                if byte > 0x0D, byte != 0xE2 {
                    index += 1
                    continue
                }
                if byte == 0x0D {
                    index += index + 1 < count && bytes[index + 1] == 0x0A ? 2 : 1
                } else if byte >= 0x0A, byte <= 0x0C {
                    index += 1
                } else if byte == 0xE2, index + 2 < count, bytes[index + 1] == 0x80, bytes[index + 2] == 0xA8 || bytes[index + 2] == 0xA9 {
                    index += 3
                } else {
                    index += 1
                    continue
                }
                ends.append(utf8.index(utf8.startIndex, offsetBy: index))
            }
        }
        if fast == nil {
            let scalars = text.unicodeScalars
            var index = scalars.startIndex
            while index < scalars.endIndex {
                let value = scalars[index].value
                var next = scalars.index(after: index)
                if endsLine(value) {
                    if value == 0x0D, next < scalars.endIndex, scalars[next].value == 0x0A { next = scalars.index(after: next) }
                    ends.append(next)
                }
                index = next
            }
        }
        if ends.last != text.endIndex, !text.isEmpty { ends.append(text.endIndex) }
        return ends
    }
}
