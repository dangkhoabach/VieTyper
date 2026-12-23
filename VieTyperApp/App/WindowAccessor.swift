import AppKit
import SwiftUI

/// The red close button hides the app instead of destroying the window, and drops the Dock icon:
/// VieTyper stays in the menu bar.
final class HideInsteadOfCloseDelegate: NSObject, NSWindowDelegate {
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        // `orderOut` alone leaves a window macOS still counts as open, and Stage Manager keeps a
        // blank tile for it; hiding the app (as ⌘H does) takes it out of Stage Manager, Mission
        // Control and ⌘Tab. The window is still ordered out first: a hidden app puts back every
        // window it hid as soon as it shows any window, so opening the menu bar panel would bring
        // the main window back with it.
        sender.orderOut(nil)
        NSApp.hide(nil)
        NSApp.setActivationPolicy(.accessory)
        return false
    }
}

/// Reaches the main window's `NSWindow` once to set the delegate above and let the content run
/// under a transparent title bar.
struct WindowAccessor: NSViewRepresentable {
    let delegate: HideInsteadOfCloseDelegate

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.delegate = delegate
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.backgroundColor = Theme.windowColor
            window.styleMask.insert(.fullSizeContentView)
            if let size = LaunchOptions.windowSize {
                window.setFrame(NSRect(origin: window.frame.origin, size: size), display: true)
            }
            // Opened at login the app hides before this window exists; left in, it would come
            // back with the menu bar panel too.
            if NSApp.isHidden { window.orderOut(nil) }
            if LaunchOptions.staysBehind {
                // The app was hidden at launch, so the window has not been on screen yet. It goes
                // straight to the back, and nothing comes forward.
                NSApp.unhideWithoutActivation()
                window.orderBack(nil)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
