import AppKit
import SwiftUI

/// The app itself: how it looks, when it opens, how it updates, and what it is built with.
/// Every change applies at once.
struct SettingsPage: View {
    @AppStorage(ThemePreference.key) private var themeRaw = ThemePreference.system.rawValue
    @AppStorage(AppLocale.key) private var languageRaw = AppLocale.systemDefault.rawValue
    @State private var loginItemEnabled = LoginItemManager.shared.isEnabled
    @State private var loginItemNeedsApproval = LoginItemManager.shared.requiresApproval
    @State private var loginItemError: String?
    /// Mirrors Sparkle's own preference for display only; read again when the page opens,
    /// because Sparkle's first question can change it.
    @State private var automaticUpdateChecks = AppUpdater.automaticallyChecksForUpdates
    @State private var isShowingLicenses = false

    private let info = AboutInfo(info: Bundle.main.infoDictionary ?? [:])

    var body: some View {
        Page {
            SettingsCard(title: "Appearance") {
                SettingRow(title: "Theme") {
                    Picker("Theme", selection: $themeRaw) {
                        ForEach(ThemePreference.allCases) { theme in
                            Text(theme.label).tag(theme.rawValue)
                        }
                    }
                    .segmentedChoice()
                    .fixedSize()
                }
                RowDivider()
                SettingRow(title: "Language", detail: "Of this app and its menu bar panel.") {
                    Picker("Language", selection: $languageRaw) {
                        Text(verbatim: "Tiếng Việt").tag(AppLocale.vi.rawValue)
                        Text(verbatim: "English").tag(AppLocale.en.rawValue)
                    }
                    .segmentedChoice()
                    .fixedSize()
                }
            }
            generalCard
            updatesCard
            aboutCard
        }
        .onAppear {
            automaticUpdateChecks = AppUpdater.automaticallyChecksForUpdates
            loginItemEnabled = LoginItemManager.shared.isEnabled
            loginItemNeedsApproval = LoginItemManager.shared.requiresApproval
        }
        .onChange(of: themeRaw) { _, _ in ThemePreference.apply() }
        .sheet(isPresented: $isShowingLicenses) {
            LicensesSheet().environment(\.locale, AppLocale.selected.locale)
        }
    }

    private var generalCard: some View {
        SettingsCard(title: "General") {
            SettingRow(title: "Open at login",
                       detail: "VieTyper waits in the menu bar. Typing works whether or not this app is open.") {
                Toggle("Open at login", isOn: Binding(get: { loginItemEnabled }, set: { setLoginItem($0) }))
                    .toggleStyle(AccentSwitchStyle())
            }
            if loginItemNeedsApproval {
                Notice(text: String(localized: "Waiting for your approval in System Settings › General › Login Items.", bundle: AppLocale.bundle))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 10)
            }
            if let loginItemError {
                Notice(text: loginItemError, tone: .bad)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 10)
            }
        }
    }

    @ViewBuilder
    private var updatesCard: some View {
        SettingsCard(title: "Updates") {
            if AppUpdater.isConfigured {
                SettingRow(title: "Check for updates automatically",
                           detail: "Once a day. Off: updates happen only when you ask for them.") {
                    Toggle("Check for updates automatically", isOn: Binding(
                        get: { automaticUpdateChecks },
                        set: {
                            automaticUpdateChecks = $0
                            AppUpdater.automaticallyChecksForUpdates = $0
                        }))
                        .toggleStyle(AccentSwitchStyle())
                        .disabled(!AppUpdater.canCheck)
                }
                RowDivider()
                SettingRow(title: "Version \(info.versionText)") {
                    Button("Check Now") { AppUpdater.checkForUpdates() }
                        .quietButton()
                        .disabled(!AppUpdater.canCheck)
                }
            } else {
                SettingRow(title: "Version \(info.versionText)",
                           detail: "This build has no update address, so it cannot check for updates. New versions are on GitHub.") {
                    Link(destination: AboutWindow.source.appendingPathComponent("releases")) {
                        Text("Open Releases")
                    }
                    .quietButton()
                }
            }
        }
    }

    private var aboutCard: some View {
        SettingsCard(title: "About") {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 40, height: 40)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: AboutWindow.name).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.text)
                    Text(AboutWindow.summary).font(.system(size: 12)).foregroundStyle(Theme.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("Licenses…") { isShowingLicenses = true }.quietButton()
                Button("About VieTyper") { AboutWindow.show() }.quietButton()
            }
            .padding(.vertical, 12)
        }
    }

    private func setLoginItem(_ enabled: Bool) {
        do {
            if enabled {
                loginItemNeedsApproval = try LoginItemManager.shared.enable()
            } else {
                try LoginItemManager.shared.disable()
                loginItemNeedsApproval = false
            }
            loginItemError = nil
        } catch {
            loginItemError = error.localizedDescription
        }
        loginItemEnabled = LoginItemManager.shared.isEnabled
    }
}

/// The licenses of what VieTyper is built with, which ask for their notices to travel with the
/// app. Shown as written, in English.
private struct LicensesSheet: View {
    @Environment(\.dismiss) private var dismiss

    private static let notices: String = Bundle.main.url(forResource: "ThirdPartyNotices", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                Text(verbatim: Self.notices)
                    .font(.caption.monospaced())
                    .foregroundStyle(Theme.text)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
            Theme.line.frame(height: 1)
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .quietButton()
                    .keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 620, height: 480)
        .background(Theme.window)
    }
}
