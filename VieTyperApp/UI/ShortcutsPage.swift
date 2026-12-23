import AppKit
import SwiftUI
import UniformTypeIdentifiers
import VieTyperCore

/// Text shortcuts: a few letters that write a longer text when their word ends.
struct ShortcutsPage: View {
    @Bindable private var store = SettingsStore.shared
    @State private var query = ""
    @State private var draft: MacroDraft?
    @State private var deleting: Macro?
    /// What the last import did, or why it or an export failed.
    @State private var report: String?
    @State private var reportIsFailure = false

    static let examples = [Macro(shortcut: "vn", text: "Việt Nam"), Macro(shortcut: "kg", text: "Kính gửi")]

    private var shown: [Macro] { MacroList.filter(store.settings.macros, by: query) }

    var body: some View {
        Page {
            SettingsCard {
                SwitchRow(title: "Use text shortcuts",
                          detail: "Type a shortcut, then Space, Return or a punctuation mark, and its text is written instead.",
                          isOn: $store.settings.macrosEnabled)
                RowDivider()
                SwitchRow(title: "Match capitals exactly",
                          detail: "Off: “vn”, “Vn” and “VN” all work, and the text follows their capitals.",
                          isOn: $store.settings.macrosMatchCase)
            }
            listCard
        }
        .sheet(item: $draft) { draft in
            MacroEditor(draft: draft, macros: store.settings.macros, matchesCase: store.settings.macrosMatchCase) { macro in
                store.settings.macros = MacroList.saving(macro, replacing: draft.original, in: store.settings.macros)
            }
            .environment(\.locale, AppLocale.selected.locale)
        }
        .confirmationDialog(
            Text("Delete the shortcut “\(deleting?.shortcut ?? "")”?"),
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { macro in
            Button("Delete", role: .destructive) {
                store.settings.macros.removeAll { $0.shortcut == macro.shortcut }
            }
            Button("Cancel", role: .cancel) {}
        } message: { macro in
            Text("Its text “\(macro.text)” is deleted with it.")
        }
        .onAppear {
            if LaunchOptions.sheet == "shortcut", draft == nil { draft = MacroDraft() }
        }
    }

    private var listCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if let report {
                Group {
                    if reportIsFailure {
                        Notice(text: report, tone: .bad)
                    } else {
                        Text(verbatim: report).font(.system(size: 12)).foregroundStyle(Theme.muted)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 10)
            }
            Theme.line.frame(height: 1)
            if store.settings.macros.isEmpty {
                emptyState
            } else if shown.isEmpty {
                Text("No shortcut matches “\(query)”.")
                    .font(.system(size: 13)).foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, macro in
                        if index > 0 { RowDivider().padding(.leading, 18) }
                        MacroRow(macro: macro, edit: { draft = MacroDraft(macro) }, delete: { deleting = macro })
                    }
                }
            }
        }
        .cardSurface()
        .opacity(store.settings.macrosEnabled ? 1 : 0.6)
    }

    private var header: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted).accessibilityHidden(true)
                TextField("Search", text: $query).textFieldStyle(.plain).foregroundStyle(Theme.text)
            }
            .font(.system(size: 13))
            .padding(.horizontal, 9)
            .frame(height: 28)
            .frame(minWidth: 90, maxWidth: 220)
            .background(Theme.well, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Spacer(minLength: 4)
            Button("Import…") { importFile() }.quietButton()
            Button("Export…") { exportFile() }.quietButton().disabled(store.settings.macros.isEmpty)
            MainButton("Add Shortcut", systemImage: "plus") { draft = MacroDraft() }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Text("No text shortcuts yet").font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.text)
            Text("Two to start with:").font(.system(size: 12)).foregroundStyle(Theme.muted)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Self.examples) { macro in
                    HStack(spacing: 8) {
                        ShortcutChip(text: macro.shortcut)
                        Image(systemName: "arrow.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                            .accessibilityHidden(true)
                        Text(verbatim: macro.text).font(.system(size: 13)).foregroundStyle(Theme.secondary)
                    }
                }
            }
            Button("Add These Two") {
                store.settings.macros = MacroList.sorted(Self.examples)
            }
            .quietButton()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
    }

    // MARK: Files

    private func importFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.tabSeparatedText, .plainText, .text]
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "Choose a list of shortcuts: one a line, a tab between the shortcut and its text.", bundle: AppLocale.bundle)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = try? Data(contentsOf: url),
              let contents = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16)
        else {
            reportIsFailure = true
            report = String(localized: "That file could not be read as text.", bundle: AppLocale.bundle)
            return
        }
        let parsed = MacroList.parse(contents)
        let merged = MacroList.merging(parsed.macros, into: store.settings.macros, matchesCase: store.settings.macrosMatchCase)
        store.settings.macros = merged.macros
        reportIsFailure = parsed.macros.isEmpty
        report = parsed.macros.isEmpty
            ? String(localized: "No shortcut was found in that file.", bundle: AppLocale.bundle)
            : String(localized: "Added \(merged.added), updated \(merged.updated), skipped \(parsed.skipped) lines.", bundle: AppLocale.bundle)
    }

    private func exportFile() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.tabSeparatedText]
        panel.nameFieldStringValue = "VieTyper shortcuts.tsv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try MacroList.tabSeparated(store.settings.macros).write(to: url, atomically: true, encoding: .utf8)
            report = nil
        } catch {
            reportIsFailure = true
            report = error.localizedDescription
        }
    }
}

/// A shortcut drawn as what is typed.
struct ShortcutChip: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 13, weight: .semibold, design: .monospaced))
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(minWidth: 28, minHeight: 24)
            .background(Theme.well, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.line))
    }
}

private struct MacroRow: View {
    let macro: Macro
    let edit: () -> Void
    let delete: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ShortcutChip(text: macro.shortcut)
                .frame(minWidth: 72, alignment: .leading)
            Text(verbatim: macro.text.replacingOccurrences(of: "\n", with: " ⏎ "))
                .font(.system(size: 13))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            iconButton("Edit", systemImage: "pencil", action: edit)
            iconButton("Delete…", systemImage: "trash", action: delete)
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: edit)
        .accessibilityElement(children: .contain)
    }

    private func iconButton(_ title: LocalizedStringKey, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 13))
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.muted)
        .help(title)
        .accessibilityLabel(title)
    }
}

/// A shortcut being added or changed.
struct MacroDraft: Identifiable {
    let id = UUID()
    /// The shortcut being changed, or nil for a new one.
    var original: String?
    var shortcut = ""
    var text = ""

    init() {}

    init(_ macro: Macro) {
        original = macro.shortcut
        shortcut = macro.shortcut
        text = macro.text
    }
}

private struct MacroEditor: View {
    @State var draft: MacroDraft
    let macros: [Macro]
    let matchesCase: Bool
    let save: (Macro) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var hasTyped = false

    private var problem: MacroProblem? {
        MacroList.problem(shortcut: draft.shortcut, text: draft.text, in: macros, replacing: draft.original, matchesCase: matchesCase)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(draft.original == nil ? "New Text Shortcut" : "Edit Text Shortcut")
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text)
            VStack(alignment: .leading, spacing: 5) {
                Text("Shortcut").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.secondary)
                TextField("Shortcut", text: $draft.shortcut, prompt: Text(verbatim: "vn"))
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .autocorrectionDisabled()
                    .frame(width: 180)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("Text").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.secondary)
                TextField("Text", text: $draft.text, prompt: Text(verbatim: "Việt Nam"), axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .lineLimit(3...6)
            }
            Group {
                if hasTyped, let problem {
                    Notice(text: problem.message, tone: .bad)
                } else {
                    Text("One word of letters. It is replaced when the word ends.")
                        .font(.system(size: 12)).foregroundStyle(Theme.muted)
                }
            }
            .frame(minHeight: 32, alignment: .topLeading)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .quietButton()
                    .keyboardShortcut(.cancelAction)
                MainButton("Save") {
                    save(Macro(shortcut: draft.shortcut, text: draft.text))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(problem != nil)
            }
        }
        .padding(20)
        .frame(width: 420)
        .background(Theme.window)
        .onChange(of: draft.shortcut) { _, _ in hasTyped = true }
        .onChange(of: draft.text) { _, _ in hasTyped = true }
    }
}
