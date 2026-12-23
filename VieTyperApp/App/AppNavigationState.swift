import Observation

/// The sidebar's selection, shared between `ContentView` and whatever opens a page from outside
/// the window: the menu items and the menu bar panel.
@MainActor
@Observable
final class AppNavigationState {
    static let shared = AppNavigationState()

    var sidebarSelection = LaunchOptions.page ?? SidebarSection.typing

    private init() {}
}
