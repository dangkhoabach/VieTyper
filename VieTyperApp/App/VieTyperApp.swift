import SwiftUI

struct VieTyperApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @AppStorage(AppLocale.key) private var languageRaw = AppLocale.systemDefault.rawValue
    private let windowDelegate = HideInsteadOfCloseDelegate()

    private var appLocale: AppLocale {
        AppLocale(rawValue: languageRaw) ?? .systemDefault
    }

    var body: some Scene {
        // One window: a Dock-icon reopen or a menu item brings it back rather than making another.
        Window(Text(verbatim: AboutWindow.name), id: WindowPresenter.mainWindowID) {
            ContentView()
                .background(WindowAccessor(delegate: windowDelegate))
                .environment(\.locale, appLocale.locale)
        }
        .defaultSize(width: 940, height: 680)
        // The menu is outside the window's `\.locale`: its titles come from the in-app language's
        // table, read again when the language changes.
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(menuTitle("About VieTyper")) { AboutWindow.show() }
            }
            CommandGroup(after: .appInfo) {
                Button(menuTitle("Check for Updates…")) { AppUpdater.checkForUpdates() }
                    .disabled(!AppUpdater.canCheck)
            }
            // Settings is a page of the main window, not a separate scene. Deferred a run-loop
            // turn: changing the sidebar selection while the menu is still tracking can leave the
            // sidebar unresponsive.
            CommandGroup(replacing: .appSettings) {
                Button(menuTitle("Settings…")) {
                    DispatchQueue.main.async { WindowPresenter.showSettings() }
                }
                .keyboardShortcut(",", modifiers: .command)
            }
            // One main window: no File › New Window.
            CommandGroup(replacing: .newItem) {}
        }
    }

    private func menuTitle(_ key: String.LocalizationValue) -> String {
        _ = languageRaw
        return String(localized: key, bundle: AppLocale.bundle)
    }
}
