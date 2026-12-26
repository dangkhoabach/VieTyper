import SwiftUI

/// The sidebar and the page beside it. Focus goes back to the sidebar after every switch, so its
/// selection keeps the accent instead of the inactive grey.
struct ContentView: View {
    @Bindable private var navigationState = AppNavigationState.shared
    @FocusState private var sidebarFocused: Bool

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(
                get: { navigationState.sidebarSelection },
                set: { if let newValue = $0 { navigationState.sidebarSelection = newValue } }
            )) {
                ForEach(SidebarSection.groups, id: \.sections) { group in
                    if let title = group.title {
                        Section { rows(group.sections) } header: { Text(title).foregroundStyle(Theme.muted) }
                    } else {
                        Section { rows(group.sections) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                SidebarSettingsRow(isSelected: navigationState.sidebarSelection == .settings) {
                    navigationState.sidebarSelection = .settings
                }
                .background(Theme.sidebar)
            }
            .background(Theme.sidebar)
            .navigationSplitViewColumnWidth(min: 200, ideal: 210, max: 220)
            .focused($sidebarFocused)
        } detail: {
            Group {
                switch navigationState.sidebarSelection {
                case .typing: TypingPage()
                case .shortcuts: ShortcutsPage()
                case .apps: AppsPage()
                case .convert: ConvertPage()
                case .setup: SetupPage()
                case .settings: SettingsPage()
                }
            }
            // The title bar is clear: without this, what scrolls under it runs through the title.
            .overlay(alignment: .top) {
                Color.clear.frame(height: 0).background(Theme.window, ignoresSafeAreaEdges: .top)
            }
            .background(Theme.window)
            .toolbar {
                PlainToolbarItem(placement: .navigation) {
                    Text(navigationState.sidebarSelection.title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.text)
                        .fixedSize()
                        .padding(.leading, 8)
                        .accessibilityAddTraits(.isHeader)
                }
            }
        }
        .frame(minWidth: 760, minHeight: 480)
        .onAppear { sidebarFocused = true }
        .onChange(of: navigationState.sidebarSelection) { _, _ in sidebarFocused = true }
    }

    private func rows(_ sections: [SidebarSection]) -> some View {
        ForEach(sections) { section in
            let isSelected = section == navigationState.sidebarSelection
            Label {
                Text(section.title).fontWeight(isSelected ? .semibold : .regular)
            } icon: {
                Image(systemName: section.systemImage)
                    .foregroundStyle(isSelected ? Theme.accentText : Theme.muted)
            }
            .foregroundStyle(Theme.text)
            .tag(section)
            .softSelection(isSelected)
        }
    }
}
