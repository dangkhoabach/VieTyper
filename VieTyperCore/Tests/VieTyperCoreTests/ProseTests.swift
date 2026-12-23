import Testing
@testable import VieTyperCore

/// Ordinary Vietnamese prose, with numbers, punctuation and English words in it, typed key by key.
@Suite struct ProseTests {
    static let prose = """
        Sáng thứ Hai, Sài Gòn thức dậy trong tiếng xe máy và mùi cà phê rang. Chị Lan mở cửa quán lúc 6 giờ 15, lau từng chiếc bàn gỗ, rồi bật chiếc radio cũ của ba để nghe bản tin đầu ngày. Khách quen của quán phần lớn là dân văn phòng ở mấy toà nhà gần đó; họ ghé qua, gọi một ly sữa đá hoặc bạc xỉu, rồi vội vã đi làm.

        Anh Minh thì khác. Anh làm lập trình viên cho một công ty ở Singapore nên hầu như ngày nào cũng ngồi ở góc trong cùng, cắm sạc laptop, đeo tai nghe và họp online với cả team. Có hôm anh ngồi đến tận trưa, vừa gõ code vừa lẩm bẩm chuyện deadline, bug với server. Chị Lan không hiểu mấy từ đó, nhưng chị biết khi nào anh cần thêm một ly cà phê đen không đường.

        “Hôm nay Wi-Fi yếu quá chị ơi,” Minh nói, mắt vẫn không rời màn hình. “Em gửi cái email mà mãi chưa xong.”

        “Để chị khởi động lại cục phát. Mà em ăn sáng chưa? Chị mới nấu nồi xôi đậu xanh, còn nóng hổi.”

        Minh cười, gật đầu. Ở thành phố hơn 9 triệu dân này, tìm được một chỗ ngồi yên tĩnh đã khó, tìm được người hỏi mình ăn sáng chưa lại càng khó hơn. Quê anh ở Quảng Ngãi, cách đây gần 800 km; mỗi năm anh chỉ về được hai lần, vào dịp Tết và giỗ ông nội. Mẹ anh vẫn hay gọi video qua Zalo, dặn đi dặn lại chuyện ngủ sớm, uống đủ nước, đừng thức khuya quá.

        Gần 9 giờ, quán đông dần. Một nhóm sinh viên kéo ghế ngồi sát cửa sổ, bàn nhau về bài thuyết trình môn Marketing. Bác Tư bán vé số ghé vào xin ly trà đá, kể chuyện con hẻm sắp được mở rộng, nghe đâu sang năm 2027 sẽ có tuyến xe buýt chạy ngang. Cô bé Nguyễn Thị Quỳnh Như, con gái chị Lan, vừa nghỉ hè nên ra phụ mẹ bưng nước; thỉnh thoảng nó lại lén lấy iPhone của mẹ ra chụp ảnh mấy chậu sen đá rồi đăng lên Facebook.

        Buổi chiều trời đổ mưa. Mưa Sài Gòn đến nhanh và đi cũng nhanh, nhưng đủ để mặt đường loang loáng nước, đủ để người ta nép vào mái hiên, đứng cạnh nhau mà không cần quen biết. Minh gập máy, nhìn ra ngoài. Anh nghĩ đến những dòng chữ mình gõ mỗi ngày: tiếng Việt có dấu, có thanh, có những chữ như “khuỷu tay”, “ngoằn ngoèo”, “quýt”, “rượu”, “thuở”, “nghiêng” mà bàn phím nào cũng phải học cách viết cho đúng. Gõ sai một dấu, nghĩa đã khác đi nhiều lắm.

        Chị Lan mang ra một đĩa chuối chiên. “Ăn đi em, mưa thế này còn lâu mới tạnh.”

        “Dạ, em cảm ơn chị. Mai em lại ghé.”

        Ngoài kia, đèn đường bắt đầu sáng. Thành phố lại ồn ào như chưa từng có cơn mưa nào đi qua. Cả xóm chỉ còn nghe tiếng xoong nồi sau bếp.
        """

    /// The pieces between spaces: a word with the punctuation that touches it.
    static let chunks = prose.split(whereSeparator: \.isWhitespace).map(String.init)

    enum TonePosition: CaseIterable {
        case wordEnd, afterItsVowel
    }

    /// The keys that type `chunk`: each mark right after its letter, the tone where `position` says.
    /// Anything that is not a Vietnamese letter is its own key.
    static func keys(for chunk: String, _ method: TypingMethod, _ position: TonePosition) -> String {
        let telex = method != .vni
        let toneKeys = Array(telex ? "sfrxj" : "12345")
        var keys = ""
        var pendingTone = ""
        var previous: Character?
        let isVietnamese = SyllableTable.standard.syllables.contains(PropertyTests.read(chunk.filter(\.isLetter)).letters)
        for character in chunk {
            let lower = Character(character.lowercased())
            guard let parts = Letter.decomposed[lower] else {
                if !character.isLetter {
                    keys += pendingTone
                    pendingTone = ""
                }
                keys.append(character)
                previous = lower
                continue
            }
            keys += character == lower ? String(parts.base) : parts.base.uppercased()
            switch parts.mark {
            case .none:
                // A plain "oo" in a Vietnamese word (xoong) takes a third o in Telex: the second
                // one would make "ô". An English word is given up before its second o.
                if telex, isVietnamese, lower == "o", previous == "o" { keys.append("o") }
            case .circumflex: keys += telex ? String(parts.base) : "6"
            case .breve: keys += telex ? "w" : "8"
            case .horn: keys += telex ? "w" : "7"
            case .stroke: keys += telex ? "d" : "9"
            }
            if parts.tone != .none {
                let key = String(toneKeys[Int(parts.tone.rawValue) - 1])
                if position == .afterItsVowel { keys += key } else { pendingTone = key }
            }
            previous = Letter(base: parts.base, upper: false, mark: parts.mark).marked
        }
        return keys + pendingTone
    }

    /// The chunks that do not come out as written.
    static func failures(_ config: EngineConfig) -> [String: String] {
        var failures: [String: String] = [:]
        for chunk in chunks {
            for position in TonePosition.allCases {
                let output = typed(keys(for: chunk, config.method, position), config)
                if output != chunk { failures[chunk] = output }
            }
        }
        return failures
    }

    @Test func theProseIsLongEnoughToMeanSomething() {
        #expect(Self.chunks.count > 400)
        #expect(Set(Self.chunks).count > 250)
    }

    /// A capital W before a vowel is the one thing full Telex gets wrong here: a lone w types "ư".
    /// The user types "WWi" for it, or uses simple Telex.
    @Test func telex() {
        #expect(Self.failures(EngineConfig()) == ["Wi-Fi": "Ưi-Fi"])
        #expect(typed("WWi-Fi") == "Wi-Fi")
    }

    @Test func simpleTelex() {
        #expect(Self.failures(.simpleTelex) == [:])
    }

    @Test func vni() {
        #expect(Self.failures(.vni) == [:])
    }

    @Test func classicToneStyleDiffersOnlyWhereItShould() {
        let failures = Self.failures(.classicTones)
        #expect(failures == ["Wi-Fi": "Ưi-Fi", "toà": "tòa"])
    }

    /// The whole text as one stream of keys, spaces and line breaks included.
    @Test(arguments: [TypingMethod.simpleTelex, .vni])
    func asOneStream(method: TypingMethod) {
        var keys = ""
        var chunk = ""
        for character in Self.prose {
            if character.isWhitespace {
                keys += Self.keys(for: chunk, method, .wordEnd)
                keys.append(character)
                chunk = ""
            } else {
                chunk.append(character)
            }
        }
        keys += Self.keys(for: chunk, method, .wordEnd)
        #expect(typed(keys, EngineConfig(method: method)) == Self.prose)
    }
}
