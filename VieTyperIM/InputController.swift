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
    /// The next look at words that were left as typed because the application was behind.
    private var settling: DispatchWorkItem?

    /// How long after a key the application is asked again, in seconds, and how many times.
    private static let settleDelay = 0.3
    private static let settleTries = 10
    /// The composition that shows nothing is opened once more this long after a key, in seconds.
    private static let holdDelay = 0.05
    private var holdingAgain: DispatchWorkItem?
    /// What a terminal sends to its program for the arrow keys, by key code.
    private static let arrows: [UInt16: String] = [123: "\u{1B}[D", 124: "\u{1B}[C", 125: "\u{1B}[B", 126: "\u{1B}[A"]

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
        // Wine asks for this after each key it takes itself; a word typed with keys goes on.
        guard !composer.keyed else { return }
        commit(sender)
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event, let client = sender as? IMKTextInput else { return false }
        let session = Session.shared
        if session.generation != appliedGeneration { configure() }

        let shortcut = session.settings.toggleShortcutEnabled ? session.settings.toggleShortcut : nil
        let modifiers = event.modifierFlags.intersection(InputController.modifierKeys)

        if event.type == .flagsChanged {
            if Hosts.keepsModifiedKeys(host), !composer.engine.isEmpty,
               !modifiers.isDisjoint(with: [.command, .control, .option]),
               ModifierKeys(modifiers) != watcher.plainWordKeys {
                // The key that comes next is not shown to the input method. The word ends here,
                // or it would come out in front of whatever is typed after that key.
                composer.commit(client: IMKClient(client: client))
            }
            switch watcher.modifiersChanged(to: ModifierKeys(modifiers), at: event.timestamp) {
            case .toggleLanguage:
                toggle(client)
            case .leaveWordPlain:
                if isVietnamese { composer.leaveWordPlain(client: IMKClient(client: client)) }
            case nil:
                break
            }
            return false
        }
        guard event.type == .keyDown else { return false }
        switch KeyWriter.shared.receive(event) {
        case .typed:
            break
        case .passes:
            return false
        case .writes(let text):
            client.insertText(text, replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
            return true
        case .sendAgain:
            // A shortcut is let through as it is: Wine reports its modifier keys by other names,
            // and sent again it could be another shortcut.
            guard modifiers.isDisjoint(with: [.command, .option]) else { return false }
            KeyWriter.shared.send(again: event)
            return true
        }
        watcher.keyPressed()
        // InputMethodKit calls in on the main thread.
        MainActor.assumeIsolated { LanguageIndicator.shared.hide() }

        if let shortcut, shortcut.isUsable, let code = shortcut.keyCode, event.keyCode == code, modifiers == shortcut.flags {
            toggle(client)
            return true
        }
        // Works in English too: converting old text has nothing to do with what is being typed.
        let convert = session.settings.convertShortcut
        if session.settings.convertShortcutEnabled, convert.isUsable, let code = convert.keyCode,
           event.keyCode == code, modifiers == convert.flags {
            // Held down, the key converts once: a second reading of text that is Unicode by then helps nobody.
            if !event.isARepeat { convertSelection(client) }
            return true
        }
        guard isVietnamese else { return false }

        #if DEBUG
        let started = DispatchTime.now().uptimeNanoseconds
        defer { KeyTimer.shared.record(since: started) }
        #endif
        let held = composer.holdsComposition
        let composing = composer.mode == .terminal && !composer.engine.isEmpty
        // What a key inserts to end a word in a terminal goes out in one piece once the key is
        // done with, together with an arrow that the input method types itself.
        let kept = composing ? KeyText() : nil
        var handled = composer.handle(Key(event), client: IMKClient(client: client, key: event, kept: kept), at: event.timestamp)
        if composer.gaveUpDirectMode, !reportedFailure {
            reportedFailure = true
            session.rememberDirectModeFailed(in: host)
            // Never the text: only which application cannot be edited in place.
            InputController.log.notice("direct mode not usable in \(self.host, privacy: .public)")
        }
        settleLater()
        holdAgainLater()
        let nowhere = NSRange(location: NSNotFound, length: NSNotFound)
        if !handled, modifiers.isEmpty, let arrow = InputController.arrows[event.keyCode] {
            // The terminal drops a key that came while a composition was open, or the word
            // would not arrive ahead of the key. An arrow right after a word is common, so it
            // is typed the way the terminal would send it.
            if held {
                client.insertText(arrow, replacementRange: nowhere)
                handled = true
            } else if composing, let kept {
                switch Hosts.arrow(event.keyCode, after: kept.text, in: host) {
                case .typed:
                    kept.text += arrow
                    handled = true
                case .sentAgain:
                    handled = true
                case .passedOn:
                    break
                }
            }
        }
        if let text = kept?.text, !text.isEmpty {
            if Hosts.isReadAsControlKey(text, in: host) {
                // kitty would send the key and drop the word. Text that arrives when no key is
                // being handled is sent whole, so it goes in once this key is done with.
                let later = DispatchWorkItem { [weak self] in self?.client()?.insertText(text, replacementRange: nowhere) }
                DispatchQueue.main.async(execute: later)
                return true
            }
            client.insertText(text, replacementRange: nowhere)
        }
        return handled
    }

    /// A terminal typed in place: the program's echo of what was typed over a word arrives after
    /// the composition was opened, and can leave the caret drawn one cell from the word (zsh,
    /// after two or more letters were replaced). Opened again once the echo is there, it is right.
    private func holdAgainLater() {
        holdingAgain?.cancel()
        holdingAgain = nil
        guard composer.holdsComposition else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.composer.holdsComposition, let client = self.client() else { return }
            IMKClient(client: client).holdComposition(true)
        }
        holdingAgain = work
        DispatchQueue.main.asyncAfter(deadline: .now() + InputController.holdDelay, execute: work)
    }

    /// A page that is busy shows a word only after its keys have all come, and such a word stays
    /// as it was typed. It is put right once the application has caught up: a moment after the
    /// last key, and again while the application is still behind.
    private func settleLater(tries: Int = InputController.settleTries) {
        settling?.cancel()
        settling = nil
        guard composer.hasUnsettledWords, tries > 0 else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, let client = self.client() else { return }
            if self.composer.settle(client: IMKClient(client: client)) { self.settleLater(tries: tries - 1) }
        }
        settling = work
        DispatchQueue.main.asyncAfter(deadline: .now() + InputController.settleDelay, execute: work)
    }

    /// The pointer was pressed while this field had the keyboard.
    func pointerPressed() {
        composer.pointerPressed()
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
        let convert = NSMenuItem(
            title: String(localized: "Convert Selection to Unicode", comment: "Input menu: converts the selected text from an old encoding"),
            action: #selector(convertFromMenu(_:)), keyEquivalent: "")
        convert.target = self
        menu.addItem(convert)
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

    @objc private func convertFromMenu(_ sender: Any?) {
        if let client = client() { convertSelection(client) }
    }

    /// Replaces the selected text, when it is in an old encoding, with the same text in Unicode.
    /// Nothing is shown: when there is nothing to convert or no telling, the selection stays as
    /// it is and the system's alert sound says that the key was heard.
    private func convertSelection(_ client: IMKTextInput) {
        let target = IMKClient(client: client)
        composer.commit(client: target)
        let outcome = SelectionConverter.convertSelection(
            in: target, shortSource: Session.shared.settings.convertShortSelectionSource)
        if case .converted = outcome { return }
        NSSound.beep()
    }

    @objc private func openApp(_ sender: Any?) {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Settings.directoryName) else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: Vietnamese or English

    func setVietnamese(_ vietnamese: Bool) {
        if let client = client() { composer.commit(client: IMKClient(client: client)) }
        isVietnamese = vietnamese
        Session.shared.setVietnamese(vietnamese, in: host)
    }

    private func toggle(_ client: IMKTextInput) {
        composer.commit(client: IMKClient(client: client))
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
        composer.seesEveryKey = Hosts.tellsEveryKey(kind)
        composer.allowsFallback = !settings.hasFixedOutput(for: host) && Hosts.fallsBackByItself(kind)
        let mode = session.outputMode(for: host)
        composer.setMode(mode)
        // The way the user chose for an application is kept, whatever it reports.
        let keys = KeyWriter.shared
        if settings.typesWithKeys, mode == .direct || !settings.hasFixedOutput(for: host) {
            composer.rewritesWithKeys = keys.isAllowed(in: host)
            if composer.rewritesWithKeys { keys.watchPointer() }
        } else {
            composer.rewritesWithKeys = false
        }
        if !composer.gaveUpDirectMode { reportedFailure = false }
        isVietnamese = session.isVietnamese(in: host)
        let toggle = settings.toggleShortcutEnabled ? settings.toggleShortcut : nil
        watcher.toggleKeys = toggle.flatMap { $0.keyCode == nil && $0.isUsable ? $0.modifiers : nil }
        watcher.plainWordKeys = settings.plainWordKey.modifiers
    }

    private func commit(_ sender: Any!) {
        guard let client = sender as? IMKTextInput else { return }
        composer.commit(client: IMKClient(client: client))
    }
}
