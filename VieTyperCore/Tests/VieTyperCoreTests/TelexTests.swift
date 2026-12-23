import Testing
@testable import VieTyperCore

@Suite struct TelexTests {
    @Test(arguments: [
        ("vieetj", "việt"), ("nam", "nam"), ("tieengs", "tiếng"), ("ddaats", "đất"),
        ("nuwowcs", "nước"), ("nguwowif", "người"), ("nguoiwf", "người"), ("thuowng", "thương"),
        ("thuwowng", "thương"), ("thuwong", "thương"), ("thuongw", "thương"), ("ruwowuj", "rượu"),
        ("ruouwj", "rượu"), ("dduwowcj", "được"), ("ddang", "đang"), ("anhs", "ánh"),
        ("uoongs", "uống"), ("yeeu", "yêu"), ("oi", "oi"), ("ooi", "ôi"), ("uwf", "ừ"),
        ("tooi", "tôi"), ("muoons", "muốn"), ("nhieeuf", "nhiều"), ("thees", "thế"),
        ("khoong", "không"), ("truwowngf", "trường"), ("nghieeng", "nghiêng"), ("quoocs", "quốc"),
        ("giups", "giúp"), ("ngoeof", "ngoèo"), ("quyeets", "quyết"), ("huyeenf", "huyền"),
        ("thuees", "thuế"), ("loaij", "loại"), ("ddooir", "đổi"), ("muwa", "mưa"), ("muaw", "mưa"),
        ("chuaw", "chưa"), ("hoawcj", "hoặc"), ("quawn", "quăn"), ("ddawks", "đắk"),
        ("laapj", "lập"), ("trinhf", "trình"), ("chuowng", "chương"), ("dduowngf", "đường"),
    ])
    func words(keys: String, expected: String) {
        #expect(typed(keys) == expected)
    }

    @Test(arguments: [
        // one vowel
        ("mas", "má"), ("tuwj", "tự"),
        // a marked vowel takes the tone
        ("cuwus", "cứu"), ("muwaf", "mừa"), ("guwir", "gửi"), ("ddaauf", "đầu"), ("tuyeets", "tuyết"),
        ("muoiwf", "mười"), ("huwowu", "hươu"), ("khuyeens", "khuyến"),
        // two vowels, no coda: the first
        ("hoir", "hỏi"), ("muaf", "mùa"), ("cuar", "của"), ("mias", "mía"), ("nghiax", "nghĩa"),
        ("taij", "tại"), ("saus", "sáu"), ("keos", "kéo"), ("diuj", "dịu"), ("tuis", "túi"),
        // two vowels with a coda: the second
        ("toans", "toán"), ("hoangf", "hoàng"), ("huyts", "huýt"), ("khoets", "khoét"),
        // three vowels: the middle one
        ("ngoaif", "ngoài"), ("khuyur", "khuỷu"), ("xoays", "xoáy"), ("khoeof", "khoèo"),
        // qu and gi keep their vowel out of it
        ("quas", "quá"), ("quar", "quả"), ("quys", "quý"), ("quyeenf", "quyền"), ("queof", "quèo"),
        ("giaf", "già"), ("gif", "gì"), ("ginf", "gìn"), ("gieengs", "giếng"), ("giuwx", "giữ"),
        ("gieets", "giết"),
        // y as the only vowel
        ("kyx", "kỹ"), ("lys", "lý"), ("ys", "ý"),
    ])
    func tonePlacement(keys: String, expected: String) {
        #expect(typed(keys) == expected)
    }

    @Test(arguments: [("hoaf", "hoà", "hòa"), ("khoer", "khoẻ", "khỏe"), ("thuys", "thuý", "thúy")])
    func toneStyle(keys: String, modern: String, classic: String) {
        #expect(typed(keys) == modern)
        #expect(typed(keys, .classicTones) == classic)
    }

    @Test func toneMovesAsTheWordGrows() {
        #expect(composing("hoaf", .classicTones) == "hòa")
        #expect(composing("hoafn", .classicTones) == "hoàn")
        #expect(composing("hoafn\u{8}", .classicTones) == "hòa")
        #expect(composing("tois") == "tói")
        #expect(composing("toiso") == "tối")
    }

    @Test(arguments: [("thuowr", "thuở"), ("huow", "huơ"), ("quow", "quơ"), ("quowr", "quở")])
    func openHornedPair(keys: String, expected: String) {
        #expect(typed(keys) == expected)
    }

    @Test(arguments: [
        ("ass", "as"), ("aaa", "aa"), ("ddd", "dd"), ("aww", "aw"), ("oww", "ow"), ("uww", "uw"),
        ("ww", "w"), ("eee", "ee"), ("xooong", "xoong"), ("sooocs", "soóc"), ("booong", "boong"),
        ("asss", "ass"), ("aass", "aass"), ("uoww", "uow"),
    ])
    func typingAKeyTwiceTakesTheMarkBack(keys: String, expected: String) {
        #expect(typed(keys) == expected)
    }

    /// A mark or a tone can come anywhere after its letter, also before the word is complete.
    @Test(arguments: [
        ("duocwjd", "được"), ("duowcjd", "được"), ("duwowcjd", "được"), ("duocdwj", "được"), ("dujdocw", "được"),
        ("dudwocj", "được"), ("dduocjw", "được"), ("ddujowc", "được"), ("duongwfd", "đường"), ("duofngdw", "đường"),
        ("did", "đi"), ("dad", "đa"), ("dadx", "đã"), ("daxd", "đã"), ("depjd", "đẹp"), ("deemd", "đêm"), ("dayad", "đây"),
        ("Duocwjd", "Được"), ("DUOCWJD", "ĐƯỢC"), ("dangd", "đang"),
    ])
    func marksCanComeAnywhereAfterTheirLetter(keys: String, expected: String) {
        #expect(typed(keys) == expected)
    }

    /// The "o" of "ưo" takes its horn by itself when the next letter comes; a `w` typed for it
    /// after that is its own key and does not take the horns back.
    @Test(arguments: [
        ("dduwocwj", "được"), ("dduwocjw", "được"), ("nguwoiwf", "người"), ("nguwoifw", "người"),
        ("thuwongw", "thương"), ("truwongfw", "trường"), ("ruwouwj", "rượu"), ("uwocws", "ước"),
    ])
    func theSecondHornOfAPairCanComeLater(keys: String, expected: String) {
        #expect(typed(keys) == expected)
        #expect(typed("thu7ong7", .vni) == "thương")
    }

    @Test func aStrokeTypedLateIsTakenBackByOneMoreKey() {
        #expect(typed("didd") == "did")
        #expect(typed("dadd") == "dad")
        #expect(typed("ddid") == "did")
        // Once both horns have their keys, one more `w` takes them back as before.
        #expect(typed("thuwongww") == "thuongw")
    }

    @Test(arguments: [("asz", "a"), ("vieejtz", "viêt"), ("asf", "à"), ("asfr", "ả"), ("z", "z")])
    func tonesCanBeRemovedAndReplaced(keys: String, expected: String) {
        #expect(composing(keys) == expected)
    }

    @Test(arguments: [("w", "ư"), ("tw", "tư"), ("nhw", "như"), ("W", "Ư"), ("twf", "từ"), ("mw", "mư")])
    func aLoneWTypesHornedU(keys: String, expected: String) {
        #expect(typed(keys) == expected)
        #expect(typed(keys, .simpleTelex) == keys)
    }

    @Test func simpleTelexStillMarksVowels() {
        #expect(typed("tuw", .simpleTelex) == "tư")
        #expect(typed("nuwowcs", .simpleTelex) == "nước")
    }

    @Test(arguments: [
        ("Vieetj", "Việt"), ("VIEETJ", "VIỆT"), ("DDaij", "Đại"), ("DDAIJ", "ĐẠI"), ("Dduwowcj", "Được"),
        ("dDang", "đang"), ("AS", "Á"), ("As", "Á"), ("aS", "á"), ("UWowng", "Ương"),
    ])
    func capitals(keys: String, expected: String) {
        #expect(typed(keys) == expected)
    }

    @Test(arguments: [("ddc", "đc"), ("ddk", "đk"), ("ddt", "đt"), ("DDH", "ĐH"), ("ddhqg", "đhqg")])
    func abbreviationsKeepTheirStroke(keys: String, expected: String) {
        #expect(typed(keys) == expected)
    }

    @Test func backspaceRemovesOneDisplayedLetter() {
        #expect(composing("vieetj\u{8}") == "việ")
        #expect(composing("vieetj\u{8}\u{8}") == "vi")
        #expect(composing("nguwowif\u{8}") == "ngườ")
        #expect(composing("ddi\u{8}\u{8}") == "")
        #expect(composing("toans\u{8}") == "toá")
        #expect(composing("toans\u{8}\u{8}") == "to")
    }

    @Test func aWordCanBeFixedAfterBackspace() {
        #expect(typed("tex\u{8}es") == "té")
        #expect(typed("text\u{8}\u{8}s") == "té")
        #expect(typed("ass\u{8}s") == "á")
    }

    @Test func withoutSpellingEveryKeyApplies() {
        #expect(typed("clasf", .noSpelling) == "clà")
        #expect(typed("texts", .noSpelling) == "tét")
    }

    @Test func extraOnsets() {
        let relaxed = EngineConfig(allowsExtraOnsets: true)
        #expect(typed("zaayj", relaxed) == "zậy")
        #expect(typed("fair", relaxed) == "fải")
        #expect(typed("jif", relaxed) == "jì")
        #expect(typed("fair") == "fair")
    }

    @Test func textAlreadyInTheDocumentCanBeEdited() {
        var engine = Engine()
        var loaded = engine.load("toi")
        engine.type("s")
        #expect(loaded && engine.text == "tói")
        loaded = engine.load("Việt")
        engine.type("z")
        #expect(loaded && engine.text == "Viêt")
        loaded = engine.load("tiếng")
        engine.type("f")
        #expect(loaded && engine.finish() == "tiềng")
        loaded = engine.load("a b")
        #expect(!loaded)
        loaded = engine.load("áà")
        #expect(!loaded)
    }
}
