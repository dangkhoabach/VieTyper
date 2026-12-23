import Foundation
import Testing
import VieTyperCore
@testable import VieTyper

@MainActor
struct SettingsStoreTests {
    private let scratch = ScratchFolder()
    private var file: URL { scratch.url.appendingPathComponent("nested/settings.json") }

    @Test func aMissingFileGivesTheDefaults() {
        let store = SettingsStore(fileURL: file, announce: {})
        #expect(store.settings == Settings())
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func aChangeIsWrittenAndAnnouncedOnce() {
        var announcements = 0
        let store = SettingsStore(fileURL: file, announce: { announcements += 1 })
        store.settings.method = .vni
        #expect(announcements == 1)
        #expect(Settings.load(from: file).method == .vni)
        #expect(store.saveFailure == nil)
    }

    @Test func settingTheSameValueWritesNothing() {
        var announcements = 0
        let store = SettingsStore(fileURL: file, announce: { announcements += 1 })
        store.settings.method = .telex
        #expect(announcements == 0)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func aSecondStoreReadsWhatTheFirstWrote() {
        let first = SettingsStore(fileURL: file, announce: {})
        first.settings.macros = [Macro(shortcut: "vn", text: "Việt Nam")]
        first.settings.apps["com.example.editor"] = AppRule(output: .composition, language: .english)
        first.settings.plainWordKey = .option
        let second = SettingsStore(fileURL: file, announce: {})
        #expect(second.settings == first.settings)
    }

    @Test func aFailedWriteIsReportedAndNotAnnounced() throws {
        // A file where the settings folder should be: nothing can be written under it.
        let blocker = scratch.url.appendingPathComponent("blocker")
        try Data().write(to: blocker)
        var announcements = 0
        let store = SettingsStore(fileURL: blocker.appendingPathComponent("settings.json"), announce: { announcements += 1 })
        store.settings.checksSpelling = false
        #expect(store.saveFailure != nil)
        #expect(announcements == 0)
    }
}
