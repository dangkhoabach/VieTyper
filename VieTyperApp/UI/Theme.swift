import AppKit
import SwiftUI

/// VieTyper's colours, each a light and a dark value, taken from the flag red of its icon
/// (#F4574B to #B3151B). Backgrounds and lines lean slightly towards that hue. Text on each
/// surface it is used on has a contrast of 4.5:1 or more; controls and icons 3:1 or more.
enum Theme {
    static let windowColor = nsColor(light: 0xFBF8F7, dark: 0x171312)
    static let window = Color(nsColor: windowColor)
    static let sidebar = color(light: 0xF5EEEC, dark: 0x1F1817)
    static let card = color(light: 0xFFFFFF, dark: 0x241C1B)
    /// A tile, a tag or a key cap on a card.
    static let well = color(light: 0xF5EEEC, dark: 0x302625)
    static let line = color(light: 0xE9DFDC, dark: 0x362C2A)

    static let text = color(light: 0x221715, dark: 0xF6F3F2)
    static let secondary = color(light: 0x4D3E3B, dark: 0xD0C8C6)
    static let muted = color(light: 0x6C5B58, dark: 0xAB9D9A)

    /// Fills only: the main button, the tile of the language in use. Deeper than the icon's
    /// red, so that white can be read on it.
    static let accent = color(light: 0xD8342C, dark: 0xD8342C)
    /// Text on `accent`.
    static let onAccent = color(light: 0xFFFFFF, dark: 0xFFFFFF)
    /// The accent as text, icons and outlines.
    static let accentText = color(light: 0xB3151B, dark: 0xFF8F85)
    /// Switches and checkboxes, which macOS draws with white on them. The asset catalog's
    /// AccentColor has the same values.
    static let control = color(light: 0xD8342C, dark: 0xE04238)
    /// The chosen part of a segmented control: macOS writes on it in black or white by its
    /// lightness.
    static let segment = color(light: 0xFBD3CF, dark: 0x6E3531)
    /// Behind a selected row.
    static let selection = accent.opacity(0.16)

    static let warning = color(light: 0x9A4708, dark: 0xFDBA4D)
    /// A failure. A raspberry red, since the accent is a red too; a failure also always has its
    /// own symbol.
    static let bad = color(light: 0xB3134B, dark: 0xFF8FAE)

    static let cardRadius: CGFloat = 16

    static func color(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: nsColor(light: light, dark: dark))
    }

    /// Follows the appearance of the view it is drawn in, so the app's own light or dark setting
    /// works too.
    private static func nsColor(light: UInt32, dark: UInt32) -> NSColor {
        func make(_ hex: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        let lightColor = make(light), darkColor = make(dark)
        return NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? darkColor : lightColor }
    }
}
