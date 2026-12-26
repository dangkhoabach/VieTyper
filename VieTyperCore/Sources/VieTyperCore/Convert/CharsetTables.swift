/// The code table of a font encoding: which codes above ASCII stand for which Vietnamese letter.
///
/// Text in such an encoding reaches this code as Latin-1 characters (U+00A1 to U+00FF), because
/// that is what the codes are to a program that does not know the font.
struct CodeTable: Sendable {
    /// The letter a code stands for on its own, or 0. Indexed by the code.
    let single: [UInt32]
    /// The letter a first and a second code stand for together. The key is `first << 8 | second`.
    let pairs: [UInt16: UInt32]
    /// Whether a code can be the first of a pair. Indexed by the code.
    let startsPair: [Bool]
    /// Whether a code can be the second of a pair. Indexed by the code.
    let endsPair: [Bool]
    /// The codes of a letter: the first one in the low byte, the second one, or 0, above it.
    let codes: [UInt32: UInt16]

    /// Reads rows of `letter code`, the code in hexadecimal: two digits, or four for two codes.
    init(_ rows: String) {
        var single = [UInt32](repeating: 0, count: 256)
        var pairs: [UInt16: UInt32] = [:]
        var startsPair = [Bool](repeating: false, count: 256)
        var endsPair = [Bool](repeating: false, count: 256)
        var codes: [UInt32: UInt16] = [:]
        let fields = rows.split(whereSeparator: \.isWhitespace)
        precondition(fields.count.isMultiple(of: 2))
        for index in stride(from: 0, to: fields.count, by: 2) {
            guard let letter = fields[index].unicodeScalars.first, fields[index].unicodeScalars.count == 1,
                  let code = UInt16(fields[index + 1], radix: 16)
            else { preconditionFailure("unreadable row in a code table") }
            precondition(codes[letter.value] == nil, "a letter is in a code table twice")
            if fields[index + 1].count == 2 {
                precondition(single[Int(code)] == 0, "a code is in a code table twice")
                single[Int(code)] = letter.value
                codes[letter.value] = code
            } else {
                precondition(pairs[code] == nil, "a pair of codes is in a code table twice")
                pairs[code] = letter.value
                startsPair[Int(code >> 8)] = true
                endsPair[Int(code & 0xFF)] = true
                codes[letter.value] = code >> 8 | (code & 0xFF) << 8
            }
        }
        self.single = single
        self.pairs = pairs
        self.startsPair = startsPair
        self.endsPair = endsPair
        self.codes = codes
    }

    /// TCVN 5712:1993, variant VN3 (also written TCVN3), the encoding of the ABC fonts.
    ///
    /// One code for each letter. Only 74 letters have one: the 67 small letters and the seven
    /// capitals without a tone. A capital with a tone is written with the code of its small letter
    /// and shown in a font that draws capitals only (.VnTimeH and the like).
    /// The code of ư, AD, is the soft hyphen of Latin-1.
    static let tcvn3: CodeTable = {
        let table = CodeTable("""
            á B8  à B5  ả B6  ã B7  ạ B9
            ă A8  ắ BE  ằ BB  ẳ BC  ẵ BD  ặ C6
            â A9  ấ CA  ầ C7  ẩ C8  ẫ C9  ậ CB
            é D0  è CC  ẻ CE  ẽ CF  ẹ D1
            ê AA  ế D5  ề D2  ể D3  ễ D4  ệ D6
            í DD  ì D7  ỉ D8  ĩ DC  ị DE
            ó E3  ò DF  ỏ E1  õ E2  ọ E4
            ô AB  ố E8  ồ E5  ổ E6  ỗ E7  ộ E9
            ơ AC  ớ ED  ờ EA  ở EB  ỡ EC  ợ EE
            ú F3  ù EF  ủ F1  ũ F2  ụ F4
            ư AD  ứ F8  ừ F5  ử F6  ữ F7  ự F9
            ý FD  ỳ FA  ỷ FB  ỹ FC  ỵ FE
            đ AE
            Ă A1  Â A2  Ê A3  Ô A4  Ơ A5  Ư A6  Đ A7
            """)
        precondition(table.codes.count == 74 && table.pairs.isEmpty)
        return table
    }()

    /// The encoding of the VNI fonts for Windows.
    ///
    /// Eighteen letters have a code of their own. The other 116 are a vowel followed by the code of
    /// its mark and tone; there are seventeen such codes for small letters and seventeen others
    /// for capitals. The vowel is an ASCII letter, or the code of ơ or ư.
    static let vniWindows: CodeTable = {
        let table = CodeTable("""
            á 61F9  à 61F8  ả 61FB  ã 61F5  ạ 61EF
            ă 61EA  ắ 61E9  ằ 61E8  ẳ 61FA  ẵ 61FC  ặ 61EB
            â 61E2  ấ 61E1  ầ 61E0  ẩ 61E5  ẫ 61E3  ậ 61E4
            é 65F9  è 65F8  ẻ 65FB  ẽ 65F5  ẹ 65EF
            ê 65E2  ế 65E1  ề 65E0  ể 65E5  ễ 65E3  ệ 65E4
            í ED  ì EC  ỉ E6  ĩ F3  ị F2
            ó 6FF9  ò 6FF8  ỏ 6FFB  õ 6FF5  ọ 6FEF
            ô 6FE2  ố 6FE1  ồ 6FE0  ổ 6FE5  ỗ 6FE3  ộ 6FE4
            ơ F4  ớ F4F9  ờ F4F8  ở F4FB  ỡ F4F5  ợ F4EF
            ú 75F9  ù 75F8  ủ 75FB  ũ 75F5  ụ 75EF
            ư F6  ứ F6F9  ừ F6F8  ử F6FB  ữ F6F5  ự F6EF
            ý 79F9  ỳ 79F8  ỷ 79FB  ỹ 79F5  ỵ EE
            đ F1
            Á 41D9  À 41D8  Ả 41DB  Ã 41D5  Ạ 41CF
            Ă 41CA  Ắ 41C9  Ằ 41C8  Ẳ 41DA  Ẵ 41DC  Ặ 41CB
            Â 41C2  Ấ 41C1  Ầ 41C0  Ẩ 41C5  Ẫ 41C3  Ậ 41C4
            É 45D9  È 45D8  Ẻ 45DB  Ẽ 45D5  Ẹ 45CF
            Ê 45C2  Ế 45C1  Ề 45C0  Ể 45C5  Ễ 45C3  Ệ 45C4
            Í CD  Ì CC  Ỉ C6  Ĩ D3  Ị D2
            Ó 4FD9  Ò 4FD8  Ỏ 4FDB  Õ 4FD5  Ọ 4FCF
            Ô 4FC2  Ố 4FC1  Ồ 4FC0  Ổ 4FC5  Ỗ 4FC3  Ộ 4FC4
            Ơ D4  Ớ D4D9  Ờ D4D8  Ở D4DB  Ỡ D4D5  Ợ D4CF
            Ú 55D9  Ù 55D8  Ủ 55DB  Ũ 55D5  Ụ 55CF
            Ư D6  Ứ D6D9  Ừ D6D8  Ử D6DB  Ữ D6D5  Ự D6CF
            Ý 59D9  Ỳ 59D8  Ỷ 59DB  Ỹ 59D5  Ỵ CE
            Đ D1
            """)
        precondition(table.codes.count == 134 && table.pairs.count == 116)
        return table
    }()

    static func table(for charset: VietCharset) -> CodeTable? {
        switch charset {
        case .tcvn3: tcvn3
        case .vniWindows: vniWindows
        case .unicode, .unicodeCombining: nil
        }
    }
}
