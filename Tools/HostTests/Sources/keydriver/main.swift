// keydriver: types into one application as a keyboard would, for the host tests.
//
//   keydriver type --pid <pid> --keys "vieejt<bs> " [--delay 14]   post the keys to that process only
//   keydriver front --pid <pid> [--bring 1]                         is the process the active application
//   keydriver axvalue --pid <pid>                                   text of the field that has the keyboard
//   keydriver axset --pid <pid> --text "…"                          put text into that field, caret at its end
//   keydriver source [<input source id>]                            show, or select, the input source
//   keydriver forget                                                make VieTyper try every application in place again
//   keydriver run <cases.json> --pid <hostlab pid> [--kinds a,b] [--out results.json]
//   keydriver ax --pid <pid> --find "<title>" [--press 1]             value of the element with that title or label, or press it
//   keydriver service "<menu title>" --file <text file> [--rtf <file>] run an entry of the Services menu on a text
//
// Keys: plain characters, and <bs> <ret> <tab> <esc> <left> <right> <up> <down> <fdel> <wait 200>, with
// cmd- opt- ctrl- shift- in front; <tap ctrl-shift> is modifier keys pressed and let go on their own. The key codes are those of the U.S. layout. Typing stops as soon as the
// target is no longer the active application, so a run never types into another window.
//
// It needs the Accessibility permission for the terminal it is run from. VieTyper itself needs none.
import Cocoa
import Carbon

// Key codes of the U.S. layout.
let plain: [Character: CGKeyCode] = [
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13,
    "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25,
    "7": 26, "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "l": 37, "j": 38,
    "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47, " ": 49, "`": 50,
]
let shifted: [Character: Character] = [
    "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0",
    "_": "-", "+": "=", "{": "[", "}": "]", "|": "\\", ":": ";", "\"": "'", "<": ",", ">": ".", "?": "/", "~": "`",
]
let named: [String: CGKeyCode] = [
    "bs": 51, "ret": 36, "tab": 48, "esc": 53, "left": 123, "right": 124, "down": 125, "up": 126, "space": 49, "fdel": 117,
]

struct Stroke { var code: CGKeyCode; var flags: CGEventFlags; var wait: Double = 0 }

/// Marks a stroke that is a pause, and one that is modifier keys pressed and let go on their own.
let pauseCode: CGKeyCode = 0xFFFF, tapCode: CGKeyCode = 0xFFFE
let modifierKeys: [(String, CGEventFlags, CGKeyCode)] = [
    ("ctrl", .maskControl, 59), ("shift", .maskShift, 56), ("opt", .maskAlternate, 58), ("cmd", .maskCommand, 55),
]

/// "vieejt<bs><cmd-a><wait 200>" → key strokes.
func strokes(_ spec: String) -> [Stroke] {
    var out: [Stroke] = []
    var rest = Substring(spec)
    while let ch = rest.first {
        rest = rest.dropFirst()
        if ch == "<", let end = rest.firstIndex(of: ">") {
            let name = String(rest[..<end])
            if name.hasPrefix("wait ") {
                out.append(Stroke(code: pauseCode, flags: [], wait: Double(name.dropFirst(5))! / 1000))
                rest = rest[rest.index(after: end)...]
                continue
            }
            if name.hasPrefix("tap ") {
                // <tap ctrl-shift>: the modifier keys alone, pressed in order and let go.
                var flags: CGEventFlags = []
                for part in name.dropFirst(4).split(separator: "-") {
                    if let key = modifierKeys.first(where: { $0.0 == part }) { flags.insert(key.1) }
                }
                out.append(Stroke(code: tapCode, flags: flags))
                rest = rest[rest.index(after: end)...]
                continue
            }
            var flags: CGEventFlags = []
            var key = name
            while let dash = key.firstIndex(of: "-"), key.count > 1 {
                switch key[..<dash] {
                case "cmd": flags.insert(.maskCommand)
                case "opt": flags.insert(.maskAlternate)
                case "ctrl": flags.insert(.maskControl)
                case "shift": flags.insert(.maskShift)
                default: break
                }
                key = String(key[key.index(after: dash)...])
            }
            if let code = named[key] ?? (key.count == 1 ? plain[key.first!] : nil) {
                out.append(Stroke(code: code, flags: flags))
                rest = rest[rest.index(after: end)...]
                continue
            }
        }
        if let code = plain[ch] { out.append(Stroke(code: code, flags: [])) }
        else if ch.isUppercase, let code = plain[Character(ch.lowercased())] { out.append(Stroke(code: code, flags: .maskShift)) }
        else if let base = shifted[ch], let code = plain[base] { out.append(Stroke(code: code, flags: .maskShift)) }
        else if ch == "\n" { out.append(Stroke(code: 36, flags: [])) }
        else { FileHandle.standardError.write("no key for \(ch)\n".data(using: .utf8)!) }
    }
    return out
}

let source = CGEventSource(stateID: .privateState)

/// Whether the process is the active application, asked from the application itself.
func isFront(_ pid: pid_t) -> Bool {
    // A busy application does not answer now and then; that is not the same as "no".
    for _ in 0..<4 {
        var value: CFTypeRef?
        if AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXFrontmostAttribute as CFString, &value) == .success {
            return (value as? Bool) ?? false
        }
        Thread.sleep(forTimeInterval: 0.15)
    }
    return false
}

/// Brings the process to the front and says whether it got there.
func bringToFront(_ pid: pid_t) -> Bool {
    for attempt in 0..<5 {
        if isFront(pid) { return true }
        // By process first: `open -a` would pick any instance of the same application.
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        NSRunningApplication(processIdentifier: pid)?.activate(options: [.activateAllWindows])
        Thread.sleep(forTimeInterval: 0.6)
        if isFront(pid) { return true }
        let same = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier.map { NSRunningApplication.runningApplications(withBundleIdentifier: $0).count } ?? 0
        if attempt >= 1, same <= 1, let url = NSRunningApplication(processIdentifier: pid)?.bundleURL {
            let open = Process()
            open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            open.arguments = ["-a", url.path]
            try? open.run()
            open.waitUntilExit()
            Thread.sleep(forTimeInterval: 0.6)
        }
    }
    return isFront(pid)
}

/// Posts the strokes to one process only, and stops when that process is no longer in front.
@discardableResult
func type(_ spec: String, pid: pid_t, delay: Double) -> Bool {
    for stroke in strokes(spec) {
        if stroke.code == pauseCode { Thread.sleep(forTimeInterval: stroke.wait); continue }
        guard isFront(pid) else {
            FileHandle.standardError.write("target is not in front; stopped\n".data(using: .utf8)!)
            return false
        }
        // The modifier keys of a stroke go down before its key and up after it, as on a keyboard:
        // an application hears of each of them on its own.
        let keys = modifierKeys.filter { stroke.flags.contains($0.1) }
        var held: CGEventFlags = []
        func press(_ key: (String, CGEventFlags, CGKeyCode), down: Bool) {
            if down { held.insert(key.1) } else { held.remove(key.1) }
            let event = CGEvent(keyboardEventSource: source, virtualKey: key.2, keyDown: down)!
            event.flags = held
            event.postToPid(pid)
            Thread.sleep(forTimeInterval: delay / 2)
        }
        for key in keys { press(key, down: true) }
        if stroke.code != tapCode {
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: source, virtualKey: stroke.code, keyDown: down)!
                event.flags = stroke.flags
                event.postToPid(pid)
                Thread.sleep(forTimeInterval: delay / 2)
            }
        }
        for key in keys.reversed() { press(key, down: false) }
    }
    return true
}

func axValue(pid: pid_t) -> String? {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    var focused: CFTypeRef?
    guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused) == .success else { return nil }
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(focused as! AXUIElement, kAXValueAttribute as CFString, &value) == .success else { return nil }
    return value as? String
}

func currentSource() -> String {
    let current = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
    return Unmanaged<CFString>.fromOpaque(TISGetInputSourceProperty(current, kTISPropertyInputSourceID)!).takeUnretainedValue() as String
}

@discardableResult
func select(_ id: String) -> Bool {
    let list = TISCreateInputSourceList([kTISPropertyInputSourceID as String: id] as CFDictionary, false)?.takeRetainedValue() as? [TISInputSource]
    guard let item = list?.first else { return false }
    return TISSelectInputSource(item) == noErr
}

func command(_ name: String, _ argument: String = "") {
    DistributedNotificationCenter.default().postNotificationName(
        .init("vietyper.lab.command"), object: name + "\u{1F}" + argument, userInfo: nil, deliverImmediately: true)
}

func option(_ name: String) -> String? {
    guard let i = CommandLine.arguments.firstIndex(of: name), i + 1 < CommandLine.arguments.count else { return nil }
    return CommandLine.arguments[i + 1]
}

let args = CommandLine.arguments
let delay = Double(option("--delay") ?? "14")! / 1000

switch args.count > 1 ? args[1] : "" {
case "type":
    exit(type(option("--keys")!, pid: pid_t(option("--pid")!)!, delay: delay) ? 0 : 3)
case "axset":
    // Puts text into the field that has the keyboard and leaves the caret at its end.
    let app = AXUIElementCreateApplication(pid_t(option("--pid")!)!)
    var focused: CFTypeRef?
    guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused) == .success else { print("no field"); exit(2) }
    let field = focused as! AXUIElement
    let text = option("--text") ?? ""
    let set = AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString, text as CFString)
    var range = CFRange(location: (text as NSString).length, length: 0)
    if let value = AXValueCreate(.cfRange, &range) { AXUIElementSetAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, value) }
    print(set == .success)
case "front":
    print(option("--bring") != nil ? bringToFront(pid_t(option("--pid")!)!) : isFront(pid_t(option("--pid")!)!))
case "axvalue":
    print(axValue(pid: pid_t(option("--pid")!)!) ?? "<nil>")
case "ax":
    // Finds an element of the application by its title or its label: in its windows, its menus
    // and its menu bar item. Prints the element's text, or presses it.
    func text(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }
    func find(_ element: AXUIElement, _ wanted: String, depth: Int) -> AXUIElement? {
        if depth > 0, text(element, kAXTitleAttribute) == wanted || text(element, kAXDescriptionAttribute) == wanted { return element }
        var value: CFTypeRef?
        guard depth < 14, AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success,
              let children = value as? [AXUIElement] else { return nil }
        for child in children { if let found = find(child, wanted, depth: depth + 1) { return found } }
        return nil
    }
    let app = AXUIElementCreateApplication(pid_t(option("--pid")!)!)
    AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    var found = find(app, option("--find")!, depth: 0)
    if found == nil {
        var extras: CFTypeRef?
        if AXUIElementCopyAttributeValue(app, "AXExtrasMenuBar" as CFString, &extras) == .success {
            found = find(extras as! AXUIElement, option("--find")!, depth: 0)
        }
    }
    guard let found else { print("<not found>"); exit(2) }
    if option("--press") != nil {
        print(AXUIElementPerformAction(found, kAXPressAction as CFString) == .success)
    } else {
        print(text(found, kAXValueAttribute) ?? "<no value>")
    }
case "service":
    // Hands a text to an entry of the Services menu, as an application does with its selection,
    // on a pasteboard of its own, and prints what comes back.
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    board.clearContents()
    if let rtf = option("--rtf"), let data = FileManager.default.contents(atPath: rtf) { board.setData(data, forType: .rtf) }
    board.setString((try? String(contentsOfFile: option("--file")!, encoding: .utf8)) ?? "", forType: .string)
    guard NSPerformService(args[2], board) else { print("<the service did not run>"); exit(2) }
    if let out = option("--rtf-out"), let data = board.data(forType: .rtf) { try? data.write(to: URL(fileURLWithPath: out)) }
    print(board.string(forType: .string) ?? "<nothing came back>")
case "forget":
    DistributedNotificationCenter.default().postNotificationName(
        .init("com.dangkhoabach.vietyper.forget-applications"), object: nil, userInfo: nil, deliverImmediately: true)
    Thread.sleep(forTimeInterval: 0.3)
case "source":
    if args.count > 2 { print(select(args[2])) }
    print(currentSource())
case "run":
    // Runs every case in every kind of field of the hostlab window.
    struct Case: Decodable { var name: String?; var pre: String?; var keys: String; var expect: String; var multiline: Bool? }
    let cases = try! JSONDecoder().decode([Case].self, from: Data(contentsOf: URL(fileURLWithPath: args[2])))
    let pid = pid_t(option("--pid")!)!
    let kinds = (option("--kinds") ?? "textview,textfield,web-input,web-textarea,web-editable").split(separator: ",").map(String.init)
    let dump = NSTemporaryDirectory() + "vietyper-lab-dump.json"
    let before = currentSource()
    select(option("--source") ?? "com.dangkhoabach.inputmethod.vietyper")
    defer { select(before) }
    var results: [[String: Any]] = []
    var stopped = false
    outer: for kind in kinds {
        command("focus", kind)
        Thread.sleep(forTimeInterval: 0.5)
        guard bringToFront(pid) else { print("the lab did not come to the front"); stopped = true; break }
        command("focus", kind)
        Thread.sleep(forTimeInterval: 0.4)
        // A source switched by a program is not always taken up by the field that already has the
        // keyboard, so the run waits until the input method answers, moving the focus away and back.
        var engaged = option("--no-canary") != nil
        for attempt in 0..<5 where !engaged {
            command("set", "")
            Thread.sleep(forTimeInterval: 0.12)
            guard type("aa", pid: pid, delay: delay) else { stopped = true; break outer }
            Thread.sleep(forTimeInterval: 0.25)
            try? FileManager.default.removeItem(atPath: dump)
            command("dump", dump)
            Thread.sleep(forTimeInterval: 0.25)
            if let data = FileManager.default.contents(atPath: dump),
               let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               (parsed["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) == "â" {
                engaged = true
            } else {
                command("focus", kind == "textfield" ? "textview" : "textfield")
                Thread.sleep(forTimeInterval: 0.4)
                command("focus", kind)
                Thread.sleep(forTimeInterval: 0.4)
                if attempt == 4 { print("\(kind): the input method never answered") }
            }
        }
        guard engaged else { continue }
        var failed = 0
        let started = Date()
        // A field of one line has no use for the cases with Return in the middle.
        let oneLine = kind == "textfield" || kind == "web-input"
        let cases = cases.filter { !(oneLine && $0.multiline == true) }
        for item in cases {
            command("set", item.pre ?? "")
            Thread.sleep(forTimeInterval: 0.12)
            guard type(item.keys, pid: pid, delay: delay) else { stopped = true; break outer }
            Thread.sleep(forTimeInterval: 0.25)
            try? FileManager.default.removeItem(atPath: dump)
            command("dump", dump)
            var object: [String: Any] = [:]
            for _ in 0..<40 {
                Thread.sleep(forTimeInterval: 0.025)
                if let data = FileManager.default.contents(atPath: dump),
                   let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { object = parsed; break }
            }
            let got = (object["text"] as? String ?? "<no answer>").replacingOccurrences(of: "\u{00A0}", with: " ")
            if object["active"] as? Bool == false { print("the lab lost the keyboard"); stopped = true; break outer }
            let ok = got.trimmingCharacters(in: .newlines) == item.expect
            if !ok { failed += 1 }
            var row: [String: Any] = ["kind": kind, "keys": item.keys, "expect": item.expect, "got": got, "ok": ok]
            if let pre = item.pre { row["pre"] = pre }
            if let marked = object["marked"] { row["marked"] = marked }
            if let events = object["events"] { row["events"] = events }
            results.append(row)
        }
        print("\(kind): \(cases.count - failed)/\(cases.count) ok in \(String(format: "%.1f", Date().timeIntervalSince(started))) s")
    }
    if stopped { print("stopped early: the lab lost the keyboard") }
    if let out = option("--out") {
        try! JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]).write(to: URL(fileURLWithPath: out))
    }
default:
    print("usage: keydriver type|front|axvalue|axset|ax|service|source|run …  (see the top of main.swift)")
}
