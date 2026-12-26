/// A font made for a font encoding, told by its name.
public struct LegacyFont: Equatable, Sendable {
    public var charset: VietCharset
    /// The font draws every letter as a capital, as the ABC fonts whose name ends in H do.
    public var drawsCapitals: Bool
    /// The Unicode font that takes its place once the text is converted.
    public var replacement: String

    /// The families of old fonts, by the start of their name, and the words in a name that say the
    /// font has no serifs. Any other font of a family is replaced by the font with serifs.
    static let families: [(prefix: String, charset: VietCharset)] = [
        (".vn", .tcvn3),
        ("vni-", .vniWindows),
        ("vni ", .vniWindows),
    ]
    static let sansSerifWords = ["arial", "helve", "avant", "univer", "swiss"]
    static let serifReplacement = "Times New Roman"
    static let sansSerifReplacement = "Arial"

    public static func named(_ name: String) -> LegacyFont? {
        let lowered = name.lowercased()
        guard let family = families.first(where: { lowered.hasPrefix($0.prefix) }) else { return nil }
        let sansSerif = sansSerifWords.contains { lowered.contains($0) }
        return LegacyFont(
            charset: family.charset,
            drawsCapitals: family.charset == .tcvn3 && name.hasSuffix("H"),
            replacement: sansSerif ? sansSerifReplacement : serifReplacement
        )
    }
}
