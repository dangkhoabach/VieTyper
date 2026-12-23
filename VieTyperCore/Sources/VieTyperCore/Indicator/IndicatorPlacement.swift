import CoreGraphics

/// Where on the screen the label goes that says Vietnamese or English.
public enum IndicatorPlacement {
    /// Between the line being typed and the label.
    static let gap: CGFloat = 6
    /// Between the label and the edge of a screen.
    static let margin: CGFloat = 8
    /// Without a caret the label sits one part in this many up the screen.
    static let restingPart: CGFloat = 6

    /// The label's lower left corner, with y pointing up as on the Mac's screens, or nil when
    /// there is no screen.
    ///
    /// The label goes right under the line being typed, starting at the caret, and above the
    /// line when there is no room below. `caret` is that line as the application reports it;
    /// an application that reports nothing, an empty rectangle or a place on no screen gets the
    /// label in the middle near the bottom of the screen the pointer is on. `screens` are the
    /// parts of the screens that windows may use.
    public static func origin(size: CGSize, caret: CGRect?, screens: [CGRect], pointer: CGPoint) -> CGPoint? {
        if let caret, caret.height > 0, caret.origin.x.isFinite, caret.origin.y.isFinite,
           let screen = screens.first(where: { $0.contains(CGPoint(x: caret.minX, y: caret.midY)) }) {
            var y = caret.minY - gap - size.height
            if y < screen.minY + margin { y = caret.maxY + gap }
            return CGPoint(x: clamp(caret.minX, size.width, screen.minX, screen.maxX),
                           y: clamp(y, size.height, screen.minY, screen.maxY))
        }
        guard let screen = screens.first(where: { $0.contains(pointer) }) ?? screens.first else { return nil }
        return CGPoint(x: clamp(screen.midX - size.width / 2, size.width, screen.minX, screen.maxX),
                       y: clamp(screen.minY + screen.height / restingPart, size.height, screen.minY, screen.maxY))
    }

    /// Moves a stretch of `length` that starts at `start` so that it stays `margin` inside
    /// `low`...`high`.
    private static func clamp(_ start: CGFloat, _ length: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
        max(low + margin, min(start, high - margin - length))
    }
}
