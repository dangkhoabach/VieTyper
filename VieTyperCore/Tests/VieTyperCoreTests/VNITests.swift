import Testing
@testable import VieTyperCore

@Suite struct VNITests {
    @Test(arguments: [
        ("vie6t5", "việt"), ("viet65", "việt"), ("tie6ng1", "tiếng"), ("d9a6t1", "đất"), ("da6t19", "đất"),
        ("nu7o7c1", "nước"), ("nuoc71", "nước"), ("ngu7o7i2", "người"), ("thuong7", "thương"),
        ("ru7o7u5", "rượu"), ("d9u7o7c5", "được"), ("a1", "á"), ("a2", "à"), ("a3", "ả"), ("a4", "ã"),
        ("a5", "ạ"), ("a6", "â"), ("a8", "ă"), ("o7", "ơ"), ("u7", "ư"), ("e6", "ê"), ("o6", "ô"),
        ("d9", "đ"), ("hoa2", "hoà"), ("toan1", "toán"), ("qua3", "quả"), ("gi2", "gì"),
        ("mu7a", "mưa"), ("mua7", "mưa"), ("hoa8c5", "hoặc"), ("thuo73", "thuở"), ("D9ai5", "Đại"),
        ("VIE65T", "VIỆT"), ("khong6", "không"), ("uo61ng", "uống"),
    ])
    func words(keys: String, expected: String) {
        #expect(typed(keys, .vni) == expected)
    }

    @Test(arguments: [("a11", "a1"), ("a66", "a6"), ("o77", "o7"), ("a88", "a8"), ("d99", "d9"), ("a10", "a"), ("a12", "à")])
    func repeatingADigitTakesItBack(keys: String, expected: String) {
        #expect(typed(keys, .vni) == expected)
    }

    @Test(arguments: ["2024", "h2o", "mp3", "b4", "ipv6", "x86", "1a", "abc123", "tr5"])
    func digitsWithNothingToMarkStayDigits(keys: String) {
        #expect(typed(keys, .vni) == keys)
    }

    @Test func aDigitThatCannotApplyEndsTheWord() {
        #expect(typed("cat2", .vni) == "cat2")
        #expect(typed("viet65 nam", .vni) == "việt nam")
        #expect(typed("a1b2", .vni) == "a1b2")
    }

    @Test func lettersAreNeverTelexKeys() {
        #expect(typed("as", .vni) == "as")
        #expect(typed("aa", .vni) == "aa")
        #expect(typed("dd", .vni) == "dd")
        #expect(typed("w", .vni) == "w")
    }
}
