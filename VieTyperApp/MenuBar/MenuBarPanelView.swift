import SwiftUI
import VieTyperCore

/// The menu bar panel: whether Vietnamese is on, the typing method, the two switches reached for
/// most, and a foot with the app-level actions. As tall as what it shows.
struct MenuBarPanelView: View {
    static let width: CGFloat = 360

    @AppStorage(AppLocale.key) private var languageRaw = AppLocale.systemDefault.rawValue

    var body: some View {
        // The panel is not part of a SwiftUI scene, so the in-app language is applied here rather
        // than inherited.
        MenuBarPanelContent()
            .environment(\.locale, (AppLocale(rawValue: languageRaw) ?? .systemDefault).locale)
            .frame(width: Self.width)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                StatusBarController.shared.fitPanel(height: height)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Theme.sidebar.opacity(0.9))
    }
}

private struct MenuBarPanelContent: View {
    @Bindable private var store = SettingsStore.shared
    private let inputMethod = InputMethodStatus.shared
    private let language = LanguageStatus.shared
    private let converter = ClipboardConverter.shared
    private let clipboard = LaunchOptions.makeClipboard()

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: AboutWindow.name).font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.text)
                Spacer()
                Text(state).font(.system(size: 13)).foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 12)

            VStack(spacing: 12) {
                languageControl
                VStack(spacing: 0) {
                    Picker("Typing method", selection: $store.settings.method) {
                        Text(verbatim: "Telex").tag(TypingMethod.telex)
                        Text("Simple Telex").tag(TypingMethod.simpleTelex)
                        Text(verbatim: "VNI").tag(TypingMethod.vni)
                    }
                    .labelsHidden()
                    .segmentedChoice()
                    .frame(maxWidth: .infinity, minHeight: 46)
                    RowDivider()
                    row("Check spelling") {
                        Toggle("Check spelling", isOn: $store.settings.checksSpelling)
                            .toggleStyle(AccentSwitchStyle()).labelsHidden().controlSize(.small)
                    }
                    RowDivider()
                    row("Text shortcuts") {
                        Toggle("Text shortcuts", isOn: $store.settings.macrosEnabled)
                            .toggleStyle(AccentSwitchStyle()).labelsHidden().controlSize(.small)
                    }
                }
                .padding(.horizontal, 14)
                .cardSurface(radius: 12)
                clipboardCard
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)

            Theme.line.frame(height: 1)
            footer
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var state: LocalizedStringKey {
        switch inputMethod.stage {
        case .notInstalled: "Not installed"
        case .installed, .enabled: "Not in use"
        case .selected:
            switch language.language {
            case .vietnamese: "Vietnamese"
            case .english: "English"
            case .unknown: "In use"
            }
        }
    }

    /// Vietnamese or English while VieTyper is in use; before that, the one step that is missing.
    @ViewBuilder
    private var languageControl: some View {
        switch inputMethod.stage {
        case .notInstalled:
            MainButton("Install Input Method", systemImage: "arrow.down.to.line", fillsWidth: true) { inputMethod.install() }
                .controlSize(.large)
        case .installed, .enabled:
            MainButton("Switch to VieTyper", fillsWidth: true) { inputMethod.select() }
                .controlSize(.large)
        case .selected:
            Picker("Language", selection: Binding(
                get: { language.language == .english ? LanguageStatus.Language.english : .vietnamese },
                set: { language.set($0) }
            )) {
                Text("Vietnamese").tag(LanguageStatus.Language.vietnamese)
                Text("English").tag(LanguageStatus.Language.english)
            }
            .labelsHidden()
            .segmentedChoice()
            .controlSize(.large)
            .frame(maxWidth: .infinity)
            .disabled(language.language == .unknown)
        }
        if let failure = inputMethod.failure {
            Notice(text: failure, tone: .bad).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Converts what is on the clipboard to Unicode. The clipboard is read when the button is
    /// pressed, not when the panel opens.
    private var clipboardCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    Task { await converter.convert(clipboard, shortSource: store.settings.convertShortSelectionSource) }
                } label: {
                    Label("Convert the clipboard", systemImage: "arrow.left.arrow.right").frame(maxWidth: .infinity)
                }
                .quietButton()
                .disabled(converter.isWorking)
                Button("Open Convert…") {
                    StatusBarController.shared.closePanel()
                    WindowPresenter.show(.convert)
                }
                .linkButton()
                .font(.system(size: 12))
            }
            if let report = converter.report {
                Group {
                    switch report {
                    case .converted:
                        Label { Text(verbatim: clipboardText(of: report)) } icon: { Image(systemName: "checkmark") }
                            .font(.system(size: 12)).foregroundStyle(Theme.accentText)
                    case .nothingToConvert, .unsure:
                        Text(verbatim: clipboardText(of: report)).font(.system(size: 12)).foregroundStyle(Theme.muted)
                    case .empty, .markedPrivate, .denied, .tooLong, .changedMeanwhile:
                        Notice(text: clipboardText(of: report))
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .cardSurface(radius: 12)
    }

    private func clipboardText(of report: ClipboardConverter.Report) -> String {
        let bundle = AppLocale.bundle
        let locale = AppLocale.selected.locale
        return switch report {
        case .converted(let source?, let letters):
            String(localized: "\(ConvertPage.name(of: source)) → Unicode, \(letters) letters", bundle: bundle, locale: locale)
        case .converted(nil, let letters): String(localized: "Old fonts → Unicode, \(letters) letters", bundle: bundle, locale: locale)
        case .nothingToConvert: String(localized: "Nothing to convert: the clipboard holds no text in an old encoding.", bundle: bundle)
        case .unsure: String(localized: "Too little text to tell its encoding. Open Convert to choose.", bundle: bundle)
        case .tooLong: String(localized: "This is longer than VieTyper converts at once (20 MB).", bundle: bundle)
        case .empty: String(localized: "The clipboard holds no text.", bundle: bundle)
        case .markedPrivate: String(localized: "The clipboard holds something marked private. VieTyper did not read it.", bundle: bundle)
        case .denied: String(localized: "macOS is set not to let VieTyper read the clipboard. Open Convert, click in the text field and press ⌘V.", bundle: bundle)
        case .changedMeanwhile: String(localized: "Something else was copied meanwhile. The clipboard is left as it is.", bundle: bundle)
        }
    }

    private func row<Control: View>(_ title: LocalizedStringKey, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.system(size: 13)).foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            control()
        }
        .frame(minHeight: 38)
    }

    private var footer: some View {
        HStack(spacing: 2) {
            footerButton("Show VieTyper", systemImage: "macwindow") { WindowPresenter.showMainWindow() }
            ForEach([SidebarSection.shortcuts, .apps], id: \.self) { page in
                footerButton(page.title, systemImage: page.systemImage) { WindowPresenter.show(page) }
            }
            footerButton("Settings…", systemImage: "gearshape") { WindowPresenter.showSettings() }
            if AppUpdater.canCheck {
                footerButton("Check for Updates…", systemImage: "arrow.triangle.2.circlepath") { AppUpdater.checkForUpdates() }
            }
            Spacer()
            footerButton("Quit VieTyper", systemImage: "power") { NSApp.terminate(nil) }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private func footerButton(_ title: LocalizedStringKey, systemImage: String, action: @escaping () -> Void) -> some View {
        Button {
            StatusBarController.shared.closePanel()
            action()
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 13))
                .frame(width: 28, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.secondary)
        .help(title)
        .accessibilityLabel(title)
    }
}
