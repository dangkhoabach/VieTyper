import AppKit
import SwiftUI
import UniformTypeIdentifiers
import VieTyperCore

/// Rules for single apps: Vietnamese or English, and how the word being typed reaches the app.
struct AppsPage: View {
    @Bindable private var store = SettingsStore.shared
    @State private var catalog = AppCatalog()
    private let keyPermission = KeyPermission.shared

    private var bundleIDs: [String] {
        store.settings.apps.keys.sorted {
            catalog.name(of: $0).localizedCaseInsensitiveCompare(catalog.name(of: $1)) == .orderedAscending
        }
    }

    var body: some View {
        Page {
            SettingsCard {
                SwitchRow(title: "Remember Vietnamese or English for each app",
                          detail: "Off: one choice for every app. On: each app comes back the way you left it.",
                          isOn: $store.settings.remembersLanguagePerApp)
            }
            rulesCard
            modesCard
            windowsCard
        }
    }

    /// Typing in place in a Windows program: the switch, and whether macOS allows what it needs.
    private var windowsCard: some View {
        SettingsCard(title: "Windows programs") {
            SwitchRow(title: "Type in place in Windows programs",
                      detail: "A Windows program run by Wine or CrossOver can only be given a finished word, and many show nothing of it until then. With this on, VieTyper corrects the word in the program as you type, with Backspace keys it sends itself.",
                      isOn: $store.settings.typesWithKeys)
            if store.settings.typesWithKeys {
                RowDivider()
                SettingRow(title: "Permission to send keys", detail: permissionDetail) {
                    if keyPermission.isAllowed != true {
                        Button("Open System Settings…") {
                            keyPermission.request()
                            // From macOS 27.3 the page offers the input method only when it had
                            // asked before the page loaded.
                            Task {
                                try? await Task.sleep(for: .milliseconds(400))
                                openPermissionSettings()
                            }
                        }
                        .quietButton()
                    }
                }
            }
        }
        .task(id: store.settings.typesWithKeys) {
            if store.settings.typesWithKeys { keyPermission.startObserving() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Back from System Settings: the answer may have changed.
            if store.settings.typesWithKeys { keyPermission.ask() }
        }
    }

    private var permissionDetail: LocalizedStringKey {
        switch keyPermission.isAllowed {
        case true?:
            return "Allowed. VieTyper can send keys."
        case false?:
            // macOS 27.3 moved the permission to a page of its own, stopped asking for it, and
            // has the user add the program by hand. The names are the ones System Settings shows.
            if #available(macOS 27.3, *) {
                return "Not allowed yet, and macOS does not ask. Press the button, then in System & App Protection Override press +, choose VieTyperIM under Recently Requested, and then Override System Protections."
            }
            return "Not allowed yet. macOS lets a program send keys only with this permission: turn VieTyper on under Privacy & Security › Accessibility."
        case nil:
            return "VieTyper answers when it is the input source in use."
        }
    }

    /// Opens the page of the permission: Accessibility, which macOS 27.3 shows as System & App
    /// Protection Override under the same address.
    private func openPermissionSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }

    private var rulesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(title: "App rules")
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Text("An app without a rule follows the switch above and gets the Automatic typing mode.")
                        .font(.system(size: 12)).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    addMenu
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                Theme.line.frame(height: 1)
                if bundleIDs.isEmpty {
                    Text("No rules yet").font(.system(size: 13)).foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 26)
                } else {
                    ForEach(Array(bundleIDs.enumerated()), id: \.element) { index, bundleID in
                        if index > 0 { RowDivider().padding(.leading, 18) }
                        AppRuleRow(
                            name: catalog.name(of: bundleID), icon: catalog.icon(of: bundleID),
                            rule: Binding(
                                get: { store.settings.rule(for: bundleID) },
                                set: { store.settings.apps[bundleID] = $0 }),
                            remove: { store.settings.apps[bundleID] = nil })
                    }
                }
            }
            .cardSurface()
        }
    }

    private var addMenu: some View {
        Menu {
            let running = catalog.runningApps(excluding: Set(store.settings.apps.keys))
            ForEach(running, id: \.bundleID) { app in
                Button(app.name) { store.settings.apps[app.bundleID] = AppRule() }
            }
            if !running.isEmpty { Divider() }
            Button("Choose an App…") { chooseApp() }
        } label: {
            Label("Add App", systemImage: "plus")
        }
        .menuStyle(.button)
        .quietButton()
        .fixedSize()
    }

    private var modesCard: some View {
        SettingsCard(title: "Typing modes") {
            mode("Automatic", "In place everywhere but in terminals. VieTyper changes to Underlined by itself in an app where In place does not work.")
            RowDivider()
            mode("In place", "Each key changes the word right in the text. Nothing is underlined.")
            RowDivider()
            mode("Underlined", "The word stays underlined until it ends. For apps that do not let their text be read back.")
            RowDivider()
            mode("Terminal", "As Underlined, and Return, Tab, Esc and Control keys still reach the program in the terminal.")
        }
    }

    private func mode(_ name: LocalizedStringKey, _ explanation: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(name).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.text)
                .frame(width: 96, alignment: .leading)
            Text(explanation).font(.system(size: 12)).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url,
              let bundleID = Bundle(url: url)?.bundleIdentifier, bundleID != Bundle.main.bundleIdentifier
        else { return }
        if store.settings.apps[bundleID] == nil { store.settings.apps[bundleID] = AppRule() }
    }
}

private struct AppRuleRow: View {
    let name: String
    let icon: NSImage
    @Binding var rule: AppRule
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: icon).resizable().frame(width: 28, height: 28).accessibilityHidden(true)
            Text(verbatim: name).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.text)
                .lineLimit(1)
                .frame(minWidth: 70, maxWidth: .infinity, alignment: .leading)
            Picker("Language", selection: $rule.language) {
                Text("As last used").tag(AppRule.Language.remember)
                Text("Vietnamese").tag(AppRule.Language.vietnamese)
                Text("English").tag(AppRule.Language.english)
            }
            .labelsHidden()
            .fixedSize()
            .help("Language")
            Picker("Typing mode", selection: $rule.output) {
                Text("Automatic").tag(AppRule.Output.automatic)
                Text("In place").tag(AppRule.Output.direct)
                Text("Underlined").tag(AppRule.Output.composition)
                Text("Terminal").tag(AppRule.Output.terminal)
            }
            .labelsHidden()
            .fixedSize()
            .help("Typing mode")
            Button(action: remove) {
                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold))
                    .frame(width: 24, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.muted)
            .help("Remove the rule for \(name)")
            .accessibilityLabel(Text("Remove the rule for \(name)"))
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 48)
        .accessibilityElement(children: .contain)
    }
}

/// The names and icons of apps by bundle identifier, looked up once each.
@MainActor
@Observable
final class AppCatalog {
    @ObservationIgnored private var names: [String: String] = [:]
    @ObservationIgnored private var icons: [String: NSImage] = [:]

    func name(of bundleID: String) -> String {
        if let name = names[bundleID] { return name }
        let name = url(of: bundleID).map { FileManager.default.displayName(atPath: $0.path) }
            .map { $0.hasSuffix(".app") ? String($0.dropLast(4)) : $0 } ?? bundleID
        names[bundleID] = name
        return name
    }

    func icon(of bundleID: String) -> NSImage {
        if let icon = icons[bundleID] { return icon }
        let icon = url(of: bundleID).map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? NSWorkspace.shared.icon(for: .application)
        icons[bundleID] = icon
        return icon
    }

    /// The apps open now that have a window of their own and no rule yet.
    func runningApps(excluding taken: Set<String>) -> [(bundleID: String, name: String)] {
        var seen = taken
        seen.insert(Bundle.main.bundleIdentifier ?? "")
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> (bundleID: String, name: String)? in
                guard let bundleID = app.bundleIdentifier, seen.insert(bundleID).inserted else { return nil }
                return (bundleID, app.localizedName ?? name(of: bundleID))
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func url(of bundleID: String) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
    }
}
