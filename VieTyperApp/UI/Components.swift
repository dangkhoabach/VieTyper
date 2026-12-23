import AppKit
import SwiftUI

// MARK: - Cards and settings

extension View {
    func cardSurface(radius: CGFloat = Theme.cardRadius) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(Theme.card, in: shape).clipShape(shape).overlay(shape.strokeBorder(Theme.line))
    }

    /// Behind a list or a scrolling page instead of the system's grey.
    func themedPage() -> some View { scrollContentBackground(.hidden).background(Theme.window) }
}

/// A heading above a card.
struct CardTitle: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.secondary)
            .padding(.leading, 4).accessibilityAddTraits(.isHeader)
    }
}

/// A card of rows with an optional heading above it.
struct SettingsCard<Content: View>: View {
    var title: LocalizedStringKey?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title { CardTitle(title: title) }
            VStack(spacing: 0) { content }
                .padding(.horizontal, 18).frame(maxWidth: .infinity).cardSurface()
                // One card after the other for VoiceOver, not row by row across two side by side.
                .accessibilityElement(children: .contain)
        }
    }
}

/// One setting: its name, a line about it, the control. Give the control the same name: VoiceOver
/// reads that one, and the visible one is skipped.
struct SettingRow<Control: View>: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @ViewBuilder var control: Control

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.text).accessibilityHidden(true)
                if let detail { Text(detail).font(.system(size: 12)).foregroundStyle(Theme.muted) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            control.labelsHidden()
        }
        .padding(.vertical, 8).frame(minHeight: 50)
    }
}

/// A switch with its name and a line about it.
struct SwitchRow: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @Binding var isOn: Bool

    var body: some View {
        SettingRow(title: title, detail: detail) {
            Toggle(title, isOn: $isOn).toggleStyle(AccentSwitchStyle())
        }
    }
}

struct RowDivider: View {
    var body: some View { Theme.line.frame(height: 1) }
}

// MARK: - Buttons and choices

/// The one main button of a screen: Liquid Glass from macOS 26, the prominent button before it.
/// Written dark on the accent, where macOS would write in white.
struct MainButton: View {
    let title: LocalizedStringKey
    var systemImage: String?
    /// As wide as it can be, in the menu bar panel.
    var fillsWidth = false
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled
    /// Of the window: in one that is behind, macOS takes the accent away and white text would be
    /// lost on the grey.
    @Environment(\.controlActiveState) private var windowState

    init(_ title: LocalizedStringKey, systemImage: String? = nil, fillsWidth: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.fillsWidth = fillsWidth
        self.action = action
    }

    var body: some View {
        if #available(macOS 26, *) {
            button.buttonStyle(.glassProminent).buttonBorderShape(.capsule)
        } else {
            button.buttonStyle(.borderedProminent)
        }
    }

    private var button: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
                Text(title)
            }
            .fontWeight(.semibold)
            // On the label: a prominent style replaces a colour set on the button with white.
            .foregroundStyle(isEnabled && windowState != .inactive ? Theme.onAccent : Theme.secondary)
            .frame(maxWidth: fillsWidth ? .infinity : nil)
        }
        .tint(Theme.accent)
    }
}

extension View {
    /// Every button but the main one.
    @ViewBuilder
    func quietButton() -> some View {
        if #available(macOS 26, *) {
            // An inherited tint would turn the glass into a filled button.
            buttonStyle(.glass).buttonBorderShape(.capsule).tint(nil as Color?)
        } else {
            buttonStyle(.bordered).tint(nil as Color?)
        }
    }

    /// A `Picker` of a few short choices.
    func segmentedChoice() -> some View { pickerStyle(.segmented).tint(Theme.segment) }

    /// A button that reads as a link.
    func linkButton() -> some View { buttonStyle(LinkButtonStyle()) }
}

/// The system's switch in the control colour. Set on switches alone: as the tint of a whole
/// window it would colour the text of menus too.
struct AccentSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration).toggleStyle(.switch).tint(Theme.control)
    }
}

/// A link in the accent: macOS writes its own in blue.
private struct LinkButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Theme.accentText)
            .underline(isHovered)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
    }
}

// MARK: - Small facts

/// Keys drawn as key caps, one string for each.
struct KeyCaps: View {
    let keys: [String]
    var size: CGFloat = 24

    var body: some View {
        HStack(spacing: size / 5) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(verbatim: key).font(.system(size: size / 2, weight: .semibold)).foregroundStyle(Theme.text)
                    .padding(.horizontal, size / 4).frame(minWidth: size, minHeight: size)
                    .background(Theme.well, in: RoundedRectangle(cornerRadius: size * 0.29, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: size * 0.29, style: .continuous).strokeBorder(Theme.line))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: keys.joined(separator: " ")))
    }
}

/// A warning or a failure: always a colour, a symbol and words together.
struct Notice: View {
    enum Tone { case warning, bad }
    let text: String
    var tone = Tone.warning

    var body: some View {
        Label {
            Text(verbatim: text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: tone == .bad ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
        }
        .font(.system(size: 12))
        .foregroundStyle(tone == .bad ? Theme.bad : Theme.warning)
    }
}

/// Lays its children out in rows, starting a new row when the next one does not fit.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: rows.map(\.width).max() ?? 0, height: rows.last.map { $0.y + $0.height } ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(
                    at: CGPoint(x: x, y: bounds.minY + row.y + (row.height - size.height) / 2),
                    proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
        var y: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            if needed > width, !row.indices.isEmpty {
                rows.append(row)
                row = Row(y: row.y + row.height + lineSpacing)
                row.indices = [index]
                row.width = size.width
                row.height = size.height
            } else {
                row.indices.append(index)
                row.width = needed
                row.height = max(row.height, size.height)
            }
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}

// MARK: - Around AppKit

extension View {
    /// The selection of a `List` row in the app's pale accent. The system's own is the full accent
    /// with white text, which hides the row's colours.
    func softSelection(_ isSelected: Bool) -> some View {
        background(ListHighlightRemover())
            .listRowBackground(
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(isSelected ? Theme.selection : .clear)
                    .padding(.horizontal, 10))
            .listRowSeparator(.hidden)
    }
}

/// Mouse, keyboard and VoiceOver still select; only the system's drawing goes.
private struct ListHighlightRemover: NSViewRepresentable {
    final class Finder: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // Later: changing it while the table lays out its rows logs a reentrant operation.
            DispatchQueue.main.async { [weak self] in
                var view = self?.superview
                while let current = view, !(current is NSTableView) { view = current.superview }
                (view as? NSTableView)?.selectionHighlightStyle = .none
            }
        }
    }

    func makeNSView(context: Context) -> Finder { Finder() }
    func updateNSView(_ view: Finder, context: Context) {}
}

/// Something in the title bar without the glass macOS 26 puts behind buttons.
struct PlainToolbarItem<Content: View>: ToolbarContent {
    let placement: ToolbarItemPlacement
    @ViewBuilder let content: Content

    var body: some ToolbarContent {
        if #available(macOS 26, *) {
            ToolbarItem(placement: placement) { content }.sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: placement) { content }
        }
    }
}

/// A page that scrolls: cards one under the other, the same margins on every page.
struct Page<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content }
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .frame(maxWidth: 880, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
        .themedPage()
    }
}
