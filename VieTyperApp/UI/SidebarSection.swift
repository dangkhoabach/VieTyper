import SwiftUI

/// The sidebar: typing on top, what can be customised, the input method itself, and Settings
/// pinned at the bottom, which the app menu (⌘,) and the menu bar also open.
enum SidebarSection: String, CaseIterable, Identifiable, Hashable {
    case typing, shortcuts, apps, setup, settings

    var id: Self { self }

    /// The sidebar's groups, in order, the first without a title; Settings is pinned under them.
    static var groups: [(title: LocalizedStringKey?, sections: [SidebarSection])] { [
        (nil, [.typing]),
        ("Customize", [.shortcuts, .apps]),
        ("Input Method", [.setup]),
    ] }

    /// `LocalizedStringKey`, not `String`: only that overload of `Text` reads the String Catalog.
    var title: LocalizedStringKey {
        switch self {
        case .typing: "Typing"
        case .shortcuts: "Text Shortcuts"
        case .apps: "Apps"
        case .setup: "Setup"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .typing: "keyboard"
        case .shortcuts: "text.append"
        case .apps: "square.grid.2x2"
        case .setup: "checklist"
        case .settings: "gearshape"
        }
    }
}
