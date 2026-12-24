import Cocoa
import InputMethodKit
import VieTyperCore
import os

/// One of these exists for each text field that uses the input method.
@objc(VieTyperInputController)
final class InputController: IMKInputController {
    private var composer = Composer()
    private var host = ""
    private var appliedGeneration = -1
    private(set) var isVietnamese = true
    /// Shortcuts made of modifier keys alone.
    private var watcher = ModifierWatcher()
    private var reportedFailure = false

    private static let log = Logger(subsystem: "com.dangkhoabach.inputmethod.vietyper", category: "host")
    private static let modifierKeys: NSEvent.ModifierFlags = [.command, .control, .option, .shift]

    override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask([.keyDown, .flagsChanged]).rawValue)
    }

    override func activateServer(_ sender: Any!) {
        let session = Session.shared
        session.active = self
        session.reload()
        host = (sender as? IMKTextInput)?.bundleIdentifier() ?? ""
        configure()
        session.announce(isVietnamese)
        // A field with a language of its own changes it without a key being pressed.
        let changed = session.languageInEffect.map { $0 != isVietnamese } ?? false
        session.languageInEffect = isVietnamese
        if changed { showLanguage(sender as? IMKTextInput) }
    }

    override func deactivateServer(_ sender: Any!) {
        commit(sender)
        watcher.reset()
        #if DEBUG
        KeyTimer.shared.report()
        #endif
    }

    override func commitComposition(_ sender: Any!) {
        commit(sender)
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event, let client = sender as? IMKTextInput else { return false }
        let session = Session.shared
        if session.generation != appliedGeneration { configure() }

        let shortcut = session.settings.toggleShortcutEnabled ? session.settings.toggleShortcut : nil
        let modifiers = event.modifierFlags.intersection(InputController.modifierKeys)

        if event.type == .flagsChanged {
            switch watcher.modifiersChanged(to: ModifierKeys(modifiers), at: event.timestamp) {
            case .toggleLanguage:
                toggle(client)
            case .leaveWordPlain:
                if isVietnamese {
                    composer.leaveWordPlain(client: IMKClient(client: client))
                    MainActor.assumeIsolated { LanguageIndicator.shared.hide() }
                }
            case nil:
                break
            }
            return false
        }
        guard event.type == .keyDown else { return false }
        watcher.keyPressed()
        // InputMethodKit calls in on the main thread.
        MainActor.assumeIsolated { LanguageIndicator.shared.hide() }

        if let shortcut, shortcut.isUsable, let code = shortcut.keyCode, event.keyCode == code, modifiers == shortcut.flags {
            toggle(client)
            return true
        }
        guard isVietnamese else { return false }

        #if DEBUG
        let started = DispatchTime.now().uptimeNanoseconds
        defer { KeyTimer.shared.record(since: started) }
        #endif
        let handled = composer.handle(Key(event), client: IMKClient(client: client), at: event.timestamp)
        if composer.gaveUpDirectMode, !reportedFailure {
            reportedFailure = true
            session.rememberDirectModeFailed(in: host)
            // Never the text: only which application cannot be edited in place.
            InputController.log.notice("direct mode not usable in \(self.host, privacy: .public)")
        }
        showWord(client)
        return handled
    }

    /// Shows the word being typed in VieTyper's own label for an application that does not say
    /// where its caret is. That is a Windows program run by Wine: the word can only be handed
    /// over when it ends, and a program built on Chromium, Steam for one, shows nothing of it
    /// until then.
    private func showWord(_ client: IMKTextInput) {
        let word = composer.composed
        guard !word.isEmpty, client.selectedRange().location == NSNotFound else { return }
        MainActor.assumeIsolated { LanguageIndicator.shared.show(word: word) }
    }

    // MARK: Menu

    override func menu() -> NSMenu! {
        let menu = NSMenu()
        let language = NSMenuItem(
            title: String(localized: "Vietnamese", comment: "Input menu: typing Vietnamese is on"),
            action: #selector(toggleFromMenu(_:)), keyEquivalent: "")
        language.target = self
        language.state = isVietnamese ? .on : .off
        menu.addItem(language)
        menu.addItem(.separator())
        let open = NSMenuItem(
            title: String(localized: "Open VieTyper…", comment: "Input menu: opens the app"),
            action: #selector(openApp(_:)), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        return menu
    }

    @objc private func toggleFromMenu(_ sender: Any?) {
        setVietnamese(!isVietnamese)
        showLanguage(client())
    }

    @objc private func openApp(_ sender: Any?) {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Settings.directoryName) else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: Vietnamese or English

    func setVietnamese(_ vietnamese: Bool) {
        commit(client())
        isVietnamese = vietnamese
        Session.shared.setVietnamese(vietnamese, in: host)
    }

    private func toggle(_ client: IMKTextInput) {
        commit(client)
        isVietnamese.toggle()
        Session.shared.setVietnamese(isVietnamese, in: host)
        showLanguage(client)
    }

    /// Says the language on the screen, by the caret when the application tells where it is.
    /// Not for a change made in the VieTyper app, which shows it itself.
    private func showLanguage(_ client: IMKTextInput?) {
        guard Session.shared.settings.showsLanguageIndicator else { return }
        var caret: CGRect?
        if let client {
            let selection = client.selectedRange()
            if selection.location != NSNotFound {
                caret = client.firstRect(forCharacterRange: selection, actualRange: nil)
            }
        }
        let vietnamese = isVietnamese
        MainActor.assumeIsolated { LanguageIndicator.shared.show(vietnamese: vietnamese, caret: caret) }
    }

    // MARK: Settings

    private func configure() {
        let session = Session.shared
        let settings = session.settings
        appliedGeneration = session.generation
        if composer.engine.config != settings.engineConfig {
            composer.reset()
            composer.engine.config = settings.engineConfig
        }
        composer.editsExistingWords = settings.editsExistingWords
        composer.macros = settings.macroTable
        if settings.consultsDictionary {
            composer.isForeignWord = { ForeignWords.isEnglish($0) }
        } else {
            composer.isForeignWord = nil
        }
        let kind = HostInspector.kind(of: host)
        composer.fallbackMode = Hosts.fallbackMode(for: kind)
        composer.trustsSurroundingText = Hosts.reportsLiveText(kind)
        composer.allowsFallback = !settings.hasFixedOutput(for: host) && Hosts.fallsBackByItself(kind)
        composer.setMode(session.outputMode(for: host))
        if !composer.gaveUpDirectMode { reportedFailure = false }
        isVietnamese = session.isVietnamese(in: host)
        let toggle = settings.toggleShortcutEnabled ? settings.toggleShortcut : nil
        watcher.toggleKeys = toggle.flatMap { $0.keyCode == nil && $0.isUsable ? $0.modifiers : nil }
        watcher.plainWordKeys = settings.plainWordKey.modifiers
    }

    /// Ends the word being typed, and takes away the label that may be showing it.
    private func commit(_ sender: Any!) {
        guard let client = sender as? IMKTextInput else { return }
        composer.commit(client: IMKClient(client: client))
        MainActor.assumeIsolated { LanguageIndicator.shared.hide() }
    }
}
