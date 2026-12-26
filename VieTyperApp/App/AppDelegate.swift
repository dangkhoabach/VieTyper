import AppKit

/// What SwiftUI scenes leave to AppKit: the menu bar item, the updater, an older input method
/// replaced at launch, staying open with no window, and the window back from the Dock icon.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // As the tests' host nothing starts, and the window SwiftUI makes a turn later opens
        // hidden: a test run shows nothing on screen.
        guard !LaunchOptions.isTestHost else { return NSApp.hide(nil) }
        // Looked at in a made-up state, the app shows its window behind the others and nothing
        // else: no menu bar item, no Dock icon.
        guard !LaunchOptions.staysBehind else {
            ThemePreference.apply()
            LanguageStatus.shared.ask()
            NSApp.hide(nil)
            if LaunchOptions.opensPanel {
                DispatchQueue.main.async { StatusBarController.shared.openPanelAsWindow() }
            }
            if LaunchOptions.sheet == "about" {
                DispatchQueue.main.async {
                    NSApp.unhideWithoutActivation()
                    AboutWindow.show()
                }
            }
            return
        }
        StatusBarController.shared.start()
        ThemePreference.apply()
        NSApp.servicesProvider = ConvertServiceProvider.shared

        let inputMethod = InputMethodStatus.shared
        let language = LanguageStatus.shared
        inputMethod.onSelected = { language.ask() }
        if LaunchOptions.isIsolated {
            language.ask()
        } else {
            inputMethod.startObserving()
            language.startObserving()
        }
        if LaunchOptions.updatesAtLaunch { inputMethod.updateIfOlder() }
        // A newly installed app is in the Services menu at once, not after the next login.
        if !LaunchOptions.isIsolated { NSUpdateDynamicServices() }

        AppUpdater.start()
        // Opened at login or for the Services menu, VieTyper stays in the menu bar: the window
        // SwiftUI makes a turn later opens hidden. Otherwise `LSUIElement` keeps the app out of the Dock until that window
        // brings the icon back.
        if LoginItemManager.wasOpenedAtLogin() || LoginItemManager.wasOpenedForAService() {
            NSApp.hide(nil)
        } else {
            DispatchQueue.main.async { WindowPresenter.showMainWindow() }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        WindowPresenter.showMainWindow()
        // Already handled: AppKit's own reopen would bring the window back without the Dock icon.
        return false
    }
}
