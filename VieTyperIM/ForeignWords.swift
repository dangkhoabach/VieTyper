import Cocoa

/// Asks the system's spelling checker whether a word is English. It is asked only about a word
/// in which a doubled key took a mark back, to tell "issue" from "isue".
enum ForeignWords {
    static func isEnglish(_ word: String) -> Bool {
        guard word.count > 1 else { return false }
        let misspelled = NSSpellChecker.shared.checkSpelling(
            of: word, startingAt: 0, language: "en", wrap: false, inSpellDocumentWithTag: 0, wordCount: nil)
        return misspelled.location == NSNotFound
    }

    /// The checker starts a helper on its first question; asking once at launch keeps that wait
    /// away from the first word typed.
    static func warmUp() {
        DispatchQueue.main.async { _ = isEnglish("warm") }
    }
}
