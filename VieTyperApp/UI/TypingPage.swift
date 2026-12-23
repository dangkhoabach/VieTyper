import SwiftUI
import VieTyperCore

/// The first page: whether VieTyper is typing right now, a field to try it in, and how it types.
struct TypingPage: View {
    @Bindable private var store = SettingsStore.shared
    @State private var bench = BenchSession()

    var body: some View {
        Page {
            TypingStatusCard()
            TryItBench(session: bench, method: store.settings.method)
            methodCard
            optionsCard
        }
        .onAppear {
            bench.apply(store.settings)
            if bench.isEmpty, let keys = LaunchOptions.benchKeys { bench.type(keys) }
        }
        .onChange(of: store.settings) { _, settings in bench.apply(settings) }
    }

    private var methodCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(title: "Typing method")
            VStack(alignment: .leading, spacing: 14) {
                Picker("Typing method", selection: $store.settings.method) {
                    Text(verbatim: "Telex").tag(TypingMethod.telex)
                    Text("Simple Telex").tag(TypingMethod.simpleTelex)
                    Text(verbatim: "VNI").tag(TypingMethod.vni)
                }
                .labelsHidden()
                .segmentedChoice()
                .fixedSize()
                MethodKeyTable(method: store.settings.method)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
        }
    }

    private var optionsCard: some View {
        SettingsCard(title: "Options") {
            SettingRow(title: "Tone mark position", detail: "The new style writes hoà and thuý. The old style writes hòa and thúy.") {
                Picker("Tone mark position", selection: $store.settings.modernTonePlacement) {
                    Text(verbatim: "hoà").tag(true)
                    Text(verbatim: "hòa").tag(false)
                }
                .segmentedChoice()
                .fixedSize()
            }
            RowDivider()
            SwitchRow(title: "Check spelling",
                      detail: "Marks and tones go only where Vietnamese spelling allows them.",
                      isOn: $store.settings.checksSpelling)
            RowDivider()
            SwitchRow(title: "Restore words that are not Vietnamese",
                      detail: "A finished word that is not Vietnamese goes back to the keys you typed.",
                      isOn: $store.settings.restoresNonVietnamese)
            RowDivider()
            SwitchRow(title: "Ask the dictionary about doubled keys",
                      detail: "Tells “issue” from “isue” with the English dictionary of your Mac.",
                      isOn: $store.settings.consultsDictionary)
            RowDivider()
            SwitchRow(title: "Edit a word already typed",
                      detail: "A tone or mark key typed right after a word changes that word.",
                      isOn: $store.settings.editsExistingWords)
            RowDivider()
            SwitchRow(title: "Let f, j, w and z start a word",
                      detail: "Words that start with these letters take marks and tones too.",
                      isOn: $store.settings.allowsExtraOnsets)
        }
    }
}

/// Whether VieTyper is typing right now, and the one thing to do about it.
struct TypingStatusCard: View {
    private let inputMethod = InputMethodStatus.shared
    private let language = LanguageStatus.shared
    private let store = SettingsStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) {
                    tile
                    // The ideal width is what `ViewThatFits` measures: without it the row would
                    // need room for the whole text on one line.
                    words.frame(minWidth: 170, idealWidth: inputMethod.stage == .selected ? 170 : 300, maxWidth: .infinity, alignment: .leading)
                    action
                }
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 14) {
                        tile
                        words
                    }
                    action
                }
            }
            if let failure = inputMethod.failure {
                Notice(text: failure, tone: .bad)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private var isVietnamese: Bool { inputMethod.stage == .selected && language.language == .vietnamese }

    private var tile: some View {
        Group {
            switch inputMethod.stage {
            case .notInstalled:
                Image(systemName: "arrow.down.to.line").font(.system(size: 19, weight: .semibold))
            case .installed, .enabled:
                Image(systemName: "keyboard").font(.system(size: 19, weight: .medium))
            case .selected:
                Text(verbatim: language.language == .english ? "En" : "Vi")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
            }
        }
        .foregroundStyle(isVietnamese ? Theme.onAccent : Theme.secondary)
        .frame(width: 48, height: 48)
        .background(isVietnamese ? Theme.accent : Theme.well, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .accessibilityHidden(true)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.text)
            detail.font(.system(size: 12)).foregroundStyle(Theme.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var title: LocalizedStringKey {
        switch inputMethod.stage {
        case .notInstalled: "VieTyper is not installed yet"
        case .installed, .enabled: "Another input source is in use"
        case .selected:
            switch language.language {
            case .vietnamese: "Typing Vietnamese"
            case .english: "Typing English"
            case .unknown: "VieTyper is in use"
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch inputMethod.stage {
        case .notInstalled:
            Text("Install the input method to type Vietnamese in every app. It needs no permission.")
        case .installed, .enabled:
            Text("Switch to VieTyper here, or choose it from the input menu in the menu bar.")
        case .selected:
            if language.language == .unknown {
                Text("Waiting for the input method to answer.")
            } else if store.settings.toggleShortcutEnabled {
                HStack(spacing: 6) {
                    Text("Switch with")
                    KeyCaps(keys: store.settings.toggleShortcut.keyCaps, size: 19)
                }
            } else {
                Text("Switch here or from the menu bar.")
            }
        }
    }

    @ViewBuilder
    private var action: some View {
        switch inputMethod.stage {
        case .notInstalled:
            MainButton("Install Input Method", systemImage: "arrow.down.to.line") { inputMethod.install() }
                .controlSize(.large)
        case .installed, .enabled:
            MainButton("Switch to VieTyper") { inputMethod.select() }
                .controlSize(.large)
        case .selected:
            switch language.language {
            case .vietnamese:
                Button("Switch to English") { language.set(.english) }.quietButton().controlSize(.large)
            case .english:
                Button("Switch to Vietnamese") { language.set(.vietnamese) }.quietButton().controlSize(.large)
            case .unknown:
                EmptyView()
            }
        }
    }
}

/// The keys of a typing method, as small pairs: the keys, then what they make.
struct MethodKeyTable: View {
    let method: TypingMethod

    private var letters: [(keys: String, result: String)] {
        switch method {
        case .telex, .simpleTelex:
            [("aa", "â"), ("aw", "ă"), ("ee", "ê"), ("oo", "ô"), ("ow", "ơ"), ("uw", "ư"), ("dd", "đ")]
        case .vni:
            [("a6", "â"), ("a8", "ă"), ("e6", "ê"), ("o6", "ô"), ("o7", "ơ"), ("u7", "ư"), ("d9", "đ")]
        }
    }

    private var tones: [(keys: String, result: String)] {
        switch method {
        case .telex, .simpleTelex: [("s", "á"), ("f", "à"), ("r", "ả"), ("x", "ã"), ("j", "ạ")]
        case .vni: [("1", "á"), ("2", "à"), ("3", "ả"), ("4", "ã"), ("5", "ạ")]
        }
    }

    private var note: LocalizedStringKey {
        switch method {
        case .telex: "A w on its own types ư. Type a key twice to get the plain letters back."
        case .simpleTelex: "A w on its own stays w. Type a key twice to get the plain letters back."
        case .vni: "Type the digit after the letters. Type it twice to get the digit itself."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 10) {
                GridRow {
                    label("Letters")
                    FlowLayout(spacing: 14, lineSpacing: 8) {
                        ForEach(letters, id: \.keys) { pair($0.keys, Text(verbatim: $0.result)) }
                    }
                }
                GridRow {
                    label("Tones")
                    FlowLayout(spacing: 14, lineSpacing: 8) {
                        ForEach(tones, id: \.keys) { pair($0.keys, Text(verbatim: $0.result)) }
                        HStack(spacing: 6) {
                            KeyCaps(keys: [method == .vni ? "0" : "z"], size: 22)
                            Text("no tone").font(.system(size: 13)).foregroundStyle(Theme.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Text(note).font(.system(size: 12)).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func label(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.muted)
            .gridColumnAlignment(.leading)
    }

    private func pair(_ keys: String, _ result: Text) -> some View {
        HStack(spacing: 6) {
            KeyCaps(keys: keys.map(String.init), size: 22)
            result.font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.text)
        }
        .accessibilityElement(children: .combine)
    }
}
