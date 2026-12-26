// hostlab: a window with the kinds of text field that applications are built from, for the host tests:
// an NSTextView, an NSTextField, and a web view with an input, a textarea and an editable element.
// keydriver tells it which field takes the keyboard, what to put in it and where to write what it holds,
// through distributed notifications, so that nothing but real key events reaches the field under test.
import Cocoa
import WebKit

/// Records the attributes a composition arrives with, to see what the system does to them.
final class LoggingTextView: NSTextView {
    nonisolated(unsafe) static var seen: [String] = []
    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        if let text = string as? NSAttributedString {
            var parts: [String] = []
            text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { attributes, range, _ in
                parts.append("\(range.location)+\(range.length) " + attributes.map { "\($0.key.rawValue)=\($0.value)" }.sorted().joined(separator: "; "))
            }
            LoggingTextView.seen.append("attributed[\(text.string)] " + parts.joined(separator: " | "))
        } else {
            LoggingTextView.seen.append("plain[\(string)]")
        }
        super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
    }
}

final class Lab: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var textView: NSTextView!
    var textField: NSTextField!
    var web: WKWebView!
    var kind = "textview"

    func applicationDidFinishLaunching(_ note: Notification) {
        window = NSWindow(contentRect: NSRect(x: 160, y: 160, width: 720, height: 560),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "VieTyper host lab"
        let scroll = NSTextView.scrollableTextView()
        let logging = LoggingTextView(frame: NSRect(x: 0, y: 0, width: 680, height: 140))
        logging.allowsUndo = true
        logging.autoresizingMask = [.width]
        logging.isVerticallyResizable = true
        scroll.documentView = logging
        textView = logging
        textView.isRichText = false
        textView.font = .systemFont(ofSize: 16)
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticTextCompletionEnabled = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textField = NSTextField(string: "")
        textField.font = .systemFont(ofSize: 16)
        web = WKWebView(frame: .zero)
        web.loadHTMLString("""
        <body style="font:16px -apple-system">
        <input id="input" style="width:95%;font:inherit" autocomplete="off" autocorrect="off" spellcheck="false"><br><br>
        <textarea id="textarea" rows="3" style="width:95%;font:inherit" spellcheck="false"></textarea><br><br>
        <div id="editable" contenteditable spellcheck="false" style="border:1px solid #888;min-height:60px;padding:4px"></div>
        <script>
        window.events = [];
        for (const id of ["input", "textarea", "editable"]) {
          const el = document.getElementById(id);
          for (const type of ["keydown", "compositionstart", "compositionupdate", "compositionend", "beforeinput"]) {
            el.addEventListener(type, e => {
              if (type === "keydown") window.events.push("kd:" + (e.isComposing ? "c" : "") + e.keyCode);
              else if (type === "beforeinput") window.events.push("bi:" + e.inputType);
              else window.events.push(type.replace("composition", "c-"));
            });
          }
        }
        function value(id) { const el = document.getElementById(id); return id === "editable" ? el.innerText : el.value; }
        function setValue(id, text) { const el = document.getElementById(id); if (id === "editable") { el.style.whiteSpace = "pre-wrap"; el.textContent = text; const r = document.createRange(); r.selectNodeContents(el); r.collapse(false); const s = getSelection(); s.removeAllRanges(); s.addRange(r); } else { el.value = text; el.setSelectionRange(text.length, text.length); } window.events = []; }
        </script></body>
        """, baseURL: nil)
        let stack = NSStackView(views: [scroll, textField, web])
        stack.orientation = .vertical
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        scroll.heightAnchor.constraint(equalToConstant: 140).isActive = true
        web.heightAnchor.constraint(greaterThanOrEqualToConstant: 280).isActive = true
        window.contentView = stack
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        DistributedNotificationCenter.default().addObserver(
            forName: .init("vietyper.lab.command"), object: nil, queue: .main
        ) { [weak self] note in
            let command = note.object as? String ?? ""
            MainActor.assumeIsolated { self?.run(command) }
        }
    }

    func run(_ command: String) {
        let parts = command.split(separator: "\u{1F}", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let argument = parts.count > 1 ? parts[1] : ""
        switch parts[0] {
        case "focus":
            kind = argument
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            switch kind {
            case "textview": window.makeFirstResponder(textView)
            case "textfield": window.makeFirstResponder(textField)
            default:
                window.makeFirstResponder(web)
                web.evaluateJavaScript("document.getElementById('\(kind.dropFirst(4))').focus()")
            }
        case "set":
            switch kind {
            case "textview":
                textView.string = argument
                textView.setSelectedRange(NSRange(location: (argument as NSString).length, length: 0))
            case "textfield":
                textField.stringValue = argument
                textField.currentEditor()?.selectedRange = NSRange(location: (argument as NSString).length, length: 0)
            default:
                let data = try! JSONSerialization.data(withJSONObject: [argument])
                let json = String(data: data, encoding: .utf8)!
                web.evaluateJavaScript("setValue('\(kind.dropFirst(4))', \(json)[0])")
            }
        case "dump":
            let url = URL(fileURLWithPath: argument)
            switch kind {
            case "textview":
                write(["text": textView.string, "marked": textView.hasMarkedText(), "active": NSApp.isActive && window.isKeyWindow, "seen": LoggingTextView.seen.suffix(3).joined(separator: "\n")], to: url)
            case "textfield":
                let editor = textField.currentEditor() as? NSTextView
                write(["text": textField.stringValue, "marked": editor?.hasMarkedText() ?? false, "active": NSApp.isActive && window.isKeyWindow], to: url)
            default:
                let active = NSApp.isActive && window.isKeyWindow
                web.evaluateJavaScript("JSON.stringify({text: value('\(kind.dropFirst(4))'), events: window.events.join(' '), active: \(active)})") { result, _ in
                    try? ((result as? String) ?? "{}").write(to: url, atomically: true, encoding: .utf8)
                }
            }
        case "quit":
            NSApp.terminate(nil)
        default:
            break
        }
    }

    func write(_ object: [String: Any], to url: URL) {
        try? JSONSerialization.data(withJSONObject: object).write(to: url, options: .atomic)
    }
}

let app = NSApplication.shared
let lab = Lab()
app.delegate = lab
app.setActivationPolicy(.regular)
// Command-A and Command-Z reach a field only as the key equivalents of a menu.
let menuBar = NSMenu()
let editItem = NSMenuItem()
let editMenu = NSMenu(title: "Edit")
editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
editItem.submenu = editMenu
menuBar.addItem(NSMenuItem())
menuBar.addItem(editItem)
app.mainMenu = menuBar
app.run()
