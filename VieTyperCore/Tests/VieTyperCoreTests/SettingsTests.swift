import Foundation
import Testing
@testable import VieTyperCore

@Suite struct SettingsTests {
    @Test func aSavedFileLoadsBackTheSame() throws {
        var settings = Settings()
        settings.method = .vni
        settings.modernTonePlacement = false
        settings.toggleShortcut = Shortcut(keyCode: 6, option: true)
        settings.macros = [Macro(shortcut: "vn", text: "Việt Nam")]
        settings.apps["com.example.editor"] = AppRule(output: .composition, language: .english)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("vietyper-\(UUID().uuidString)/settings.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try settings.save(to: url)
        #expect(Settings.load(from: url) == settings)
    }

    @Test func missingKeysKeepTheirDefaults() throws {
        let old = Data(#"{"method":"vni","somethingFromTheFuture":3}"#.utf8)
        let settings = try JSONDecoder().decode(Settings.self, from: old)
        #expect(settings.method == .vni)
        #expect(settings.toggleShortcut == .controlShift)
        #expect(settings.checksSpelling)
        #expect(settings.showsLanguageIndicator)
    }

    @Test func theConvertShortcutIsOffAndUnsetUntilTheUserSetsIt() throws {
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"method":"telex"}"#.utf8))
        #expect(!old.convertShortcutEnabled)
        #expect(!old.convertShortcut.isUsable)
        #expect(old.convertShortSelectionSource == nil)

        var settings = Settings()
        settings.convertShortcutEnabled = true
        settings.convertShortcut = Shortcut(keyCode: 8, control: true, option: true)
        settings.convertShortSelectionSource = .tcvn3
        let read = try JSONDecoder().decode(Settings.self, from: try JSONEncoder().encode(settings))
        #expect(read == settings)
        // Only a font encoding can be the reading of a short selection.
        let odd = try JSONDecoder().decode(Settings.self, from: Data(#"{"convertShortSelectionSource":"unicode"}"#.utf8))
        #expect(odd.convertShortSelectionSource == nil)
    }

    @Test func aLanguageLabelThatWasTurnedOffStaysOff() throws {
        var settings = Settings()
        settings.showsLanguageIndicator = false
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(Settings.self, from: data).showsLanguageIndicator == false)
    }

    @Test func aShortcutThatWasTurnedOffStaysOff() throws {
        var settings = Settings()
        settings.toggleShortcutEnabled = false
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(Settings.self, from: data).toggleShortcutEnabled == false)
    }

    @Test func aMissingOrBrokenFileGivesTheDefaults() {
        let nowhere = FileManager.default.temporaryDirectory.appendingPathComponent("vietyper-\(UUID().uuidString).json")
        #expect(Settings.load(from: nowhere) == Settings())
    }

    @Test func theOutputModeFollowsTheRuleThenTheKindOfApplication() {
        var settings = Settings()
        #expect(settings.outputMode(for: "com.apple.TextEdit", kind: .other) == .direct)
        // Terminal is typed in place under a composition that shows nothing; a terminal in which
        // that was not measured keeps the underlined way, and so does Terminal when it is told to.
        #expect(settings.outputMode(for: "com.apple.Terminal", kind: Hosts.kind(of: "com.apple.Terminal")) == .terminalInPlace)
        #expect(settings.outputMode(for: "com.googlecode.iterm2", kind: Hosts.kind(of: "com.googlecode.iterm2")) == .terminal)
        #expect(Hosts.defaultMode(for: .terminal) == .terminal)
        settings.apps["com.apple.Terminal"] = AppRule(output: .terminal)
        #expect(settings.outputMode(for: "com.apple.Terminal", kind: .terminal) == .terminal)
        settings.apps["com.apple.Terminal"] = nil
        #expect(settings.outputMode(for: "com.google.Chrome.canary", kind: Hosts.kind(of: "com.google.Chrome.canary")) == .direct)
        #expect(Hosts.fallbackMode(for: Hosts.kind(of: "com.google.Chrome.canary")) == .composition)
        #expect(Hosts.fallbackMode(for: .terminal) == .terminal)
        #expect(Hosts.kind(of: "org.example.app", carriesChromium: true) == .chromium)
        // A code editor is recognised before the framework it is built on.
        #expect(Hosts.kind(of: "com.microsoft.VSCodeInsiders", carriesChromium: true) == .codeEditor)
        // It is typed in place and stays so: its terminal must not put the underline back in its editor.
        #expect(settings.outputMode(for: "com.microsoft.VSCode", kind: .codeEditor) == .direct)
        #expect(!Hosts.fallsBackByItself(.codeEditor))
        #expect(Hosts.fallsBackByItself(.chromium) && Hosts.fallsBackByItself(.other))
        #expect(Hosts.remembersFailure(.other) && !Hosts.remembersFailure(.chromium) && !Hosts.remembersFailure(.codeEditor))
        #expect(!Hosts.tellsEveryKey(.terminal) && Hosts.tellsEveryKey(.chromium) && Hosts.tellsEveryKey(.other))
        settings.apps["com.apple.Terminal"] = AppRule(output: .composition)
        #expect(settings.outputMode(for: "com.apple.Terminal", kind: .terminal) == .composition)
        settings.forcedOutput = .direct
        #expect(settings.outputMode(for: "com.apple.Terminal", kind: .terminal) == .direct)
    }

    @Test func aShortcutNeedsMoreThanOneBareKey() {
        #expect(Shortcut.controlShift.isUsable)
        #expect(Shortcut(keyCode: 6, option: true).isUsable)
        #expect(!Shortcut(shift: true).isUsable)
        #expect(!Shortcut(keyCode: 6).isUsable)
        #expect(!Shortcut(keyCode: 6, shift: true).isUsable)
        // Select all, copy, paste, cut, undo and redo stay with the applications.
        for key: UInt16 in [0, 8, 9, 7, 6] {
            #expect(Shortcut(keyCode: key, command: true).isEditingKey)
            #expect(!Shortcut(keyCode: key, command: true).isUsable)
            #expect(Shortcut(keyCode: key, command: true, option: true).isUsable)
            #expect(Shortcut(keyCode: key, control: true).isUsable)
        }
        #expect(!Shortcut(keyCode: 6, command: true, shift: true).isUsable)
        #expect(Shortcut(keyCode: 9, command: true, shift: true).isUsable)
        #expect(Shortcut(keyCode: 40, command: true).isUsable)
    }
}
