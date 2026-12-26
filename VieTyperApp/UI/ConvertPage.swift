import AppKit
import SwiftUI
import VieTyperCore

/// Text in an old Vietnamese encoding on one side, the same text in Unicode on the other, and
/// the other way round. The text comes from the clipboard, the keyboard or a file.
struct ConvertPage: View {
    @Bindable private var session = ConvertSession.shared
    @Bindable private var store = SettingsStore.shared
    private let clipboard = LaunchOptions.makeClipboard()
    @State private var width: CGFloat = 700
    /// While the cursor is in the text field, ⌘V is the field's own.
    @State private var isTyping = false
    @State private var isRecordingShortcut = false

    var body: some View {
        Page {
            introduction
            texts
            optionsCard
            anyAppCard
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .toolbar {
            ToolbarGap()
            ToolbarItemGroup(placement: .primaryAction) {
                Button { session.paste(from: clipboard) } label: { toolbarLabel("Paste", systemImage: "doc.on.clipboard") }
                    .help("Paste the text on the clipboard")
                Button { openFile() } label: { toolbarLabel("Open…", systemImage: "folder") }
                    .keyboardShortcut(shortcut("o", .command))
                Button { saveFile() } label: { toolbarLabel("Save…", systemImage: "square.and.arrow.down") }
                    .keyboardShortcut(shortcut("s", .command))
                    .disabled(!session.canUseResult)
            }
            // Without it the main button, while it cannot be pressed, is drawn inside the glass of the group.
            ToolbarBreak()
            ToolbarItem(placement: .primaryAction) {
                MainButton("Copy the result", systemImage: "doc.on.doc") { session.copyResult(to: clipboard) }
                    .keyboardShortcut(shortcut("c", [.command, .shift]))
                    .disabled(!session.canUseResult)
            }
        }
        // ⌘V anywhere on the page but in the text field pastes the clipboard as the whole text.
        // A long text is not typed into, so its field does not take ⌘V itself.
        .background {
            Button("Paste") { session.paste(from: clipboard) }
                .keyboardShortcut(shortcut("v", .command))
                .disabled(isTyping && !session.isLong)
                .opacity(0)
                .focusable(false)
                .accessibilityHidden(true)
        }
        .onAppear { LaunchOptions.prepare(session) }
        // Said once for a text that was pasted or opened, not at every key of one being typed.
        .onChange(of: session.arrivals) { _, _ in
            if let words = statusWords { AccessibilityNotification.Announcement(words).post() }
        }
        // What could not be done, and "Copied" and "Saved", are said too: they are only shown otherwise.
        .onChange(of: session.message) { _, message in
            if let message { AccessibilityNotification.Announcement(text(of: message)).post() }
        }
    }

    /// The page's own shortcuts step aside while a shortcut is being recorded on it: the keys
    /// pressed then are meant for the recorder.
    private func shortcut(_ key: KeyEquivalent, _ modifiers: EventModifiers) -> KeyboardShortcut? {
        isRecordingShortcut ? nil : KeyboardShortcut(key, modifiers: modifiers)
    }

    private func toolbarLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
        Label(title, systemImage: systemImage).labelStyle(.titleAndIcon).padding(.horizontal, 6)
    }

    // MARK: Samples

    private var introduction: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                samples
                Spacer(minLength: 8)
                promise
            }
            VStack(alignment: .leading, spacing: 8) {
                samples
                promise
            }
        }
    }

    private var samples: some View {
        HStack(spacing: 8) {
            Text("Try with").font(.system(size: 12)).foregroundStyle(Theme.muted)
            Button("A letter in TCVN3") { session.load(.letterInTCVN3) }
            Button("An order in VNI") { session.load(.orderInVNI) }
            Button("Plain Unicode") { session.load(.plainUnicode) }
        }
        .quietButton()
        .controlSize(.small)
        .fixedSize()
    }

    private var promise: some View {
        Text("Nothing you put here is kept or sent anywhere.")
            .font(.system(size: 12)).foregroundStyle(Theme.muted)
            .fixedSize()
    }

    // MARK: The two texts

    @ViewBuilder
    private var texts: some View {
        if width >= 640 {
            // As tall as the taller of the two.
            HStack(alignment: .top, spacing: 16) {
                inputCard
                resultCard
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            inputCard
            resultCard
        }
    }

    private var fieldHeight: CGFloat { width >= 640 ? 190 : 120 }
    /// Room for the title of a card and, beside it, two lines of small words.
    private static let headerHeight: CGFloat = 32

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                cardTitle("What you have")
                Spacer(minLength: 4)
                if !session.isEmpty {
                    Button { session.clear() } label: { Image(systemName: "xmark") }
                        .quietButton().controlSize(.small)
                        .help("Clear").accessibilityLabel(Text("Clear"))
                }
            }
            .frame(height: Self.headerHeight)
            ZStack(alignment: .topLeading) {
                PlainTextView(
                    text: session.isLong ? .constant(session.shownText) : $session.text,
                    revision: session.revision, isEditable: !session.isLong,
                    label: String(localized: "What you have", bundle: AppLocale.bundle)
                ) { focused in
                    DispatchQueue.main.async { isTyping = focused }
                }
                if session.isEmpty {
                    Text("Paste or type text here, or open a file.")
                        .font(.system(size: 13)).foregroundStyle(Theme.muted)
                        .padding(.horizontal, 11).padding(.vertical, 8)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(height: fieldHeight)
            .background(Theme.well, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            readingMenu
            if session.showsOnlyTheBeginning {
                footnote("Showing only the beginning of a long text. All of it is converted.")
            }
            if let message = session.message, message.isFailure {
                Notice(text: text(of: message), tone: message == .clipboardPrivate ? .warning : .bad)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface()
    }

    private var resultCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                cardTitle("What you get")
                Spacer(minLength: 4)
                status.font(.system(size: 12)).foregroundStyle(Theme.muted)
                    .lineLimit(2).multilineTextAlignment(.trailing)
            }
            .frame(height: Self.headerHeight)
            Group {
                if session.isWorking {
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityLabel(Text("Converting…"))
                } else if case .unsure(let choices)? = session.report?.reading {
                    ScrollView { choiceList(choices).padding(10) }
                } else {
                    PlainTextView(
                        text: .constant(session.shownResult), revision: session.revision, isEditable: false,
                        markedLines: session.report?.keptLines ?? [], startsOverAt: session.arrivals,
                        label: String(localized: "What you get", bundle: AppLocale.bundle))
                }
            }
            .frame(height: fieldHeight)
            .background(Theme.selection, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.accentText.opacity(0.25)))
            ForEach(Array(notes.enumerated()), id: \.offset) { _, note in note }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface()
    }

    private func cardTitle(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
            .lineLimit(1).accessibilityAddTraits(.isHeader)
    }

    private func footnote(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: How the text is read

    /// Says how the text was read; pressed, it lets the user say it instead.
    private var readingMenu: some View {
        Menu {
            Picker("Read the text as", selection: $session.request.source) {
                Text("Automatic").tag(VietCharset?.none)
                Text(verbatim: "TCVN3 (ABC)").tag(VietCharset?.some(.tcvn3))
                Text(verbatim: "VNI Windows").tag(VietCharset?.some(.vniWindows))
                Text("Unicode, leave as it is").tag(VietCharset?.some(.unicode))
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Divider()
            Toggle("The text was in a capital font (.VnTimeH)", isOn: $session.request.capitalFont)
                .disabled(session.request.source != .tcvn3 && readCharset != .tcvn3)
        } label: {
            Label { Text(readingTitle).lineLimit(1) } icon: { Image(systemName: "text.magnifyingglass") }
        }
        .menuStyle(.button)
        .quietButton()
        .controlSize(.small)
        .fixedSize()
        .accessibilityLabel(Text("How the text is read"))
        .accessibilityValue(Text(readingTitle))
    }

    /// The font encoding the text was read in, by hand or by the detector.
    private var readCharset: VietCharset? {
        switch session.report?.reading {
        case .encoded(let charset), .chosen(let charset): charset
        default: nil
        }
    }

    private var readingTitle: LocalizedStringKey {
        guard let report = session.report else {
            return session.request.source.map { "Read as \(Self.name(of: $0))" } ?? "Automatic"
        }
        switch report.reading {
        case .unicode: return "Already Unicode"
        case .encoded(let charset): return "Reads as \(Self.name(of: charset))"
        case .chosen(.unicode), .chosen(.unicodeCombining): return "Read as Unicode"
        case .chosen(let charset): return "Read as \(Self.name(of: charset))"
        case .fonts: return "Read by its fonts"
        case .unsure: return "Not sure"
        }
    }

    static func name(of charset: VietCharset) -> String {
        switch charset {
        case .unicode, .unicodeCombining: "Unicode"
        case .tcvn3: "TCVN3 (ABC)"
        case .vniWindows: "VNI Windows"
        }
    }

    private func choiceList(_ choices: [ConvertReport.Choice]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Not sure which encoding this is").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
            Text("There is too little text to tell. Choose how to read it.")
                .font(.system(size: 12)).foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(choices) { choice in
                Button {
                    session.request.source = choice.charset
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Group {
                            if choice.charset == .unicode {
                                Text("Unicode, leave as it is")
                            } else {
                                Text(verbatim: Self.name(of: choice.charset))
                            }
                        }
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accentText)
                        Text(verbatim: choice.preview).font(.system(size: 13)).foregroundStyle(Theme.text).lineLimit(1)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.line))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: What was done

    @ViewBuilder
    private var status: some View {
        if session.isWorking {
            Text("Converting…")
        } else if let message = session.message, !message.isFailure {
            Label { Text(verbatim: text(of: message)) } icon: { Image(systemName: "checkmark") }
                .foregroundStyle(Theme.accentText)
        } else if let words = statusWords, !isUnsure {
            // When unsure, the list of readings below says so itself.
            Text(verbatim: words)
        }
    }

    private var isUnsure: Bool {
        if case .unsure? = session.report?.reading { return true }
        return false
    }

    /// What was done to the text, in a few words.
    private var statusWords: String? {
        guard let report = session.report else { return nil }
        let bundle = AppLocale.bundle
        if case .unsure = report.reading {
            return String(localized: "Not sure which encoding this is", bundle: bundle)
        } else if !report.keptLines.isEmpty, report.convertedLines > 0 {
            return String(localized: "Lines: \(report.convertedLines) converted, \(report.keptLines.count) kept", bundle: bundle)
        } else if report.changed > 0 {
            return String(localized: "\(report.changed) letters converted", bundle: bundle, locale: AppLocale.selected.locale)
        } else if session.request == ConvertRequest() || session.request == ConvertRequest(source: .unicode) {
            return String(localized: "Nothing to convert", bundle: bundle)
        }
        return nil
    }

    /// What the user should know about the result, under it.
    private var notes: [AnyView] {
        guard let report = session.report, !session.isWorking else { return [] }
        var notes: [AnyView] = []
        if !report.keptLines.isEmpty, report.convertedLines > 0 {
            notes.append(AnyView(footnote("Lines with a bar beside them do not read as Vietnamese in the old encoding. They are left as they are.")))
        }
        if report.signsReadAsLetters > 0 {
            notes.append(AnyView(Notice(text: String(
                localized: "\(report.signsReadAsLetters) characters that are not Vietnamese letters, such as × or ï, have the code of a Vietnamese letter in this encoding. They will show as that letter.",
                bundle: AppLocale.bundle, locale: AppLocale.selected.locale))))
        }
        if report.capitalsWithoutCode > 0 {
            notes.append(AnyView(Notice(text: String(
                localized: "\(report.capitalsWithoutCode) capital letters need a capital font (.VnTimeH). They are written as small letters here.",
                bundle: AppLocale.bundle, locale: AppLocale.selected.locale))))
        }
        switch report.formatting {
        case .none: break
        case .kept:
            notes.append(AnyView(footnote(report.changed > 0
                ? "Formatting is kept. Old fonts become Times New Roman or Arial."
                : "Formatting is kept.")))
        case .dropped:
            notes.append(AnyView(footnote("Formatting is not kept with these choices. Only a conversion to Unicode keeps it.")))
        }
        return notes
    }

    private func text(of message: ConvertSession.Message) -> String {
        let bundle = AppLocale.bundle
        return switch message {
        case .clipboardEmpty: String(localized: "The clipboard holds no text.", bundle: bundle)
        case .clipboardPrivate: String(localized: "The clipboard holds something marked private. VieTyper did not read it.", bundle: bundle)
        case .clipboardDenied: String(localized: "macOS is set not to let VieTyper read the clipboard. Click in the text field and press ⌘V instead.", bundle: bundle)
        case .tooLong: String(localized: "This is longer than VieTyper converts at once (20 MB).", bundle: bundle)
        case .unreadableFile(let name): String(localized: "“\(name)” could not be read as text.", bundle: bundle)
        case .unsupportedFile(let kind): String(localized: "VieTyper does not read .\(kind) files. Open the file in its own app, copy the text and paste it here.", bundle: bundle)
        case .wouldOverwrite: String(localized: "VieTyper does not write over the file it read. Choose another name.", bundle: bundle)
        case .saveFailed(let reason): String(localized: "The file could not be saved. \(reason)", bundle: bundle)
        case .copied: String(localized: "Copied", bundle: bundle)
        case .saved(let name): String(localized: "Saved as “\(name)”", bundle: bundle)
        }
    }

    // MARK: Choices

    private var optionsCard: some View {
        VStack(spacing: 0) {
            targetRow
            RowDivider()
            choiceRow("Marks") {
                Picker("Marks", selection: $session.request.removesMarks) {
                    Text("Keep").tag(false)
                    Text("No marks").tag(true)
                }
            }
            RowDivider()
            choiceRow("Tone placement") {
                Picker("Tone placement", selection: $session.request.tonePlacement) {
                    Text("As written").tag(TonePlacement.asWritten)
                    Text(verbatim: "hoà, thuỷ").tag(TonePlacement.modern)
                    Text(verbatim: "hòa, thủy").tag(TonePlacement.classic)
                }
            }
            RowDivider()
            choiceRow("Letter case") {
                Picker("Letter case", selection: $session.request.letterCase) {
                    Text("As written").tag(LetterCase.asWritten)
                    Text("CAPITALS").tag(LetterCase.capitals)
                    Text("small").tag(LetterCase.small)
                    Text("First Letters").tag(LetterCase.words)
                    Text("Sentence").tag(LetterCase.sentences)
                }
            }
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity)
        .cardSurface()
        .accessibilityElement(children: .contain)
    }

    /// The main choice of the page: its choices fill the line under its name.
    private var targetRow: some View {
        let picker = Picker("Turn it into", selection: $session.request.target) {
            Text("Unicode").tag(VietCharset.unicode)
            Text("Unicode, combining").tag(VietCharset.unicodeCombining)
            Text(verbatim: "TCVN3 (ABC)").tag(VietCharset.tcvn3)
            Text(verbatim: "VNI Windows").tag(VietCharset.vniWindows)
        }
        .labelsHidden()
        return ViewThatFits(in: .horizontal) {
            VStack(alignment: .leading, spacing: 8) {
                rowName("Turn it into")
                // Measured at its own width, laid out across the card.
                picker.segmentedChoice().frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 12) {
                rowName("Turn it into")
                Spacer(minLength: 12)
                picker.pickerStyle(.menu).fixedSize()
            }
        }
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
    }

    private func rowName(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.text)
            .lineLimit(1).accessibilityHidden(true)
    }

    /// A name and its choices on one line. Where the line is too short for them, as it is for
    /// five choices in Vietnamese in the smallest window, the choices become a menu.
    private func choiceRow<Choices: View>(_ title: LocalizedStringKey, @ViewBuilder choices: () -> Choices) -> some View {
        let picker = choices().labelsHidden()
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                rowName(title)
                Spacer(minLength: 12)
                picker.segmentedChoice().fixedSize()
            }
            HStack(spacing: 12) {
                rowName(title)
                Spacer(minLength: 12)
                picker.pickerStyle(.menu).fixedSize()
            }
        }
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
    }

    // MARK: In other applications

    private var anyAppCard: some View {
        SettingsCard(title: "In any app") {
            SwitchRow(title: "Convert the selected text with a shortcut",
                      detail: "Works while VieTyper is the input method in use. The text is replaced where it stands; its font is not changed.",
                      isOn: $store.settings.convertShortcutEnabled)
            if store.settings.convertShortcutEnabled {
                RowDivider()
                ShortcutRecorderRow(
                    shortcut: $store.settings.convertShortcut, requiresKey: true,
                    taken: store.settings.toggleShortcut.isUsable ? store.settings.toggleShortcut : nil,
                    recordingChanged: { isRecordingShortcut = $0 })
            }
            RowDivider()
            SettingRow(title: "A few words on their own",
                       detail: "Too little text does not tell its encoding. Without a choice here it is left as it is.") {
                Picker("A few words on their own", selection: $store.settings.convertShortSelectionSource) {
                    Text("Leave as they are").tag(VietCharset?.none)
                    Text(verbatim: "TCVN3 (ABC)").tag(VietCharset?.some(.tcvn3))
                    Text(verbatim: "VNI Windows").tag(VietCharset?.some(.vniWindows))
                }
                .pickerStyle(.menu)
            }
            RowDivider()
            VStack(alignment: .leading, spacing: 3) {
                Text("Without a shortcut").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.text)
                Text("Select the text, then choose Services › Convert to Unicode with VieTyper in the app's menu or with a right click. While VieTyper is the input method in use, its menu in the menu bar has Convert Selection to Unicode too.")
                    .font(.system(size: 12)).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10)
        }
    }

    // MARK: Files

    private func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText, .text, .rtf, .commaSeparatedText, .tabSeparatedText, .data]
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "Choose a text file: .txt, .csv, .srt or .rtf. The file itself is not changed.", bundle: AppLocale.bundle)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        session.open(url)
    }

    private func saveFile() {
        guard session.canUseResult else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = session.suggestedFileName(untitled: String(localized: "Converted text", bundle: AppLocale.bundle))
        panel.directoryURL = session.file?.deletingLastPathComponent()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        session.save(to: url)
    }
}

/// Pushes the buttons after it to the right end of the title bar.
struct ToolbarGap: ToolbarContent {
    var body: some ToolbarContent {
        if #available(macOS 26, *) {
            ToolbarSpacer(.flexible, placement: .primaryAction)
        } else {
            ToolbarItem(placement: .primaryAction) { Spacer() }
        }
    }
}

/// Keeps groups of toolbar buttons apart.
struct ToolbarBreak: ToolbarContent {
    var body: some ToolbarContent {
        if #available(macOS 26, *) { ToolbarSpacer(.fixed, placement: .primaryAction) }
    }
}
