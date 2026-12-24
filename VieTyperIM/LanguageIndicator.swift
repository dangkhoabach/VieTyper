import Cocoa
import VieTyperCore

/// The small label that says Vietnamese or English for a moment, under the line being typed.
/// It never takes the keyboard or the mouse, and it goes away with the next key. The same label
/// shows the word being typed for an application that does not draw that word itself.
@MainActor
final class LanguageIndicator {
    static let shared = LanguageIndicator()

    /// How long the label stays when nothing is typed, in seconds.
    private static let stay = 1.0
    private static let fade = 0.2

    private let label = LabelView()
    private lazy var panel = makePanel()
    private var leaving: DispatchWorkItem?
    private var isShown = false

    /// `caret` is the line being typed, in screen coordinates, when the application tells.
    func show(vietnamese: Bool, caret: CGRect?) {
        guard present(.language(vietnamese: vietnamese), caret: caret) else { return }
        let leaving = DispatchWorkItem { [weak self] in self?.hide() }
        self.leaving = leaving
        DispatchQueue.main.asyncAfter(deadline: .now() + LanguageIndicator.stay, execute: leaving)
    }

    /// Shows the word being typed until `hide()`. It is for an application that does not say
    /// where its text is, so the label rests where it does without a caret.
    func show(word: String) {
        present(.word(word), caret: nil)
    }

    @discardableResult
    private func present(_ content: LabelView.Content, caret: CGRect?) -> Bool {
        label.content = content
        let size = label.fittingSize
        guard let origin = IndicatorPlacement.origin(
            size: size, caret: caret, screens: NSScreen.screens.map(\.visibleFrame), pointer: NSEvent.mouseLocation)
        else { return false }
        leaving?.cancel()
        panel.setFrame(CGRect(origin: origin, size: size), display: true)
        panel.invalidateShadow()
        // Also ends a fade that `hide()` began a moment ago.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            panel.animator().alphaValue = 1
        }
        panel.orderFrontRegardless()
        isShown = true
        return true
    }

    func hide() {
        guard isShown else { return }
        isShown = false
        leaving?.cancel()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = LanguageIndicator.fade
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                // Shown again while it faded: it stays.
                guard let self, !self.isShown else { return }
                self.panel.orderOut(nil)
            }
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = label
        return panel
    }
}

/// The label itself: the menu's picture and the name of the language. Filled with VieTyper's red
/// for Vietnamese and plain for English, the same pair as the full and the faded picture in the
/// menu bar. A word being typed is plain too, and underlined as an application would show it.
private final class LabelView: NSView {
    enum Content: Equatable {
        case language(vietnamese: Bool)
        case word(String)
    }

    var content = Content.language(vietnamese: true) {
        didSet {
            picture.image = Bundle.main.image(forResource: content == .language(vietnamese: false) ? "MenuIconOff" : "MenuIcon")
            picture.image?.isTemplate = true
            switch content {
            case .language(let vietnamese):
                // Each language is named in itself: it reads the same whatever language macOS is in.
                name.stringValue = vietnamese ? "Tiếng Việt" : "English"
            case .word(let word):
                name.attributedStringValue = NSAttributedString(string: word, attributes: [
                    .font: NSFont.systemFont(ofSize: 15, weight: .medium),
                    .underlineStyle: NSUnderlineStyle.single.rawValue,
                ])
            }
            needsDisplay = true
        }
    }

    private let picture = NSImageView()
    private let name = NSTextField(labelWithString: "")

    private static let red = NSColor(srgbRed: 0xD8 / 255, green: 0x34 / 255, blue: 0x2C / 255, alpha: 1)
    private static let surface = dynamic(light: 0xFFFFFF, dark: 0x241C1B)
    private static let line = dynamic(light: 0xE9DFDC, dark: 0x362C2A)
    private static let text = dynamic(light: 0x221715, dark: 0xF6F3F2)

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        name.font = .systemFont(ofSize: 13, weight: .semibold)
        let row = NSStackView(views: [picture, name])
        row.spacing = 6
        row.edgeInsets = NSEdgeInsets(top: 6, left: 10, bottom: 6, right: 12)
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor), row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor), row.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var wantsUpdateLayer: Bool { true }

    /// Called again when the Mac goes from light to dark, so the colours follow.
    override func updateLayer() {
        guard let layer else { return }
        layer.cornerRadius = bounds.height / 2
        layer.cornerCurve = .continuous
        let filled = content == .language(vietnamese: true)
        layer.backgroundColor = (filled ? LabelView.red : LabelView.surface).cgColor
        layer.borderWidth = filled ? 0 : 1
        layer.borderColor = LabelView.line.cgColor
        let ink = filled ? NSColor.white : LabelView.text
        picture.contentTintColor = ink
        name.textColor = ink
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> NSColor {
        func make(_ hex: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        let lightColor = make(light), darkColor = make(dark)
        return NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? darkColor : lightColor }
    }
}
