import Foundation
import VieTyperCore

// Types keys through the engine and prints what comes out, one line of output for each line of
// input. For trying a rule, and for a fault report that anyone can reproduce:
//
//     echo "tieesng vieejt" | swift run vietyper-keys
//     swift run vietyper-keys --method vni "tie61ng vie65t"
//
// "<" in the keys is Backspace.

var config = EngineConfig()
var lines: [String] = []
var arguments = Array(CommandLine.arguments.dropFirst())

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(2)
}

while !arguments.isEmpty {
    let argument = arguments.removeFirst()
    switch argument {
    case "--method":
        guard !arguments.isEmpty else { fail("--method needs telex, simple-telex or vni") }
        switch arguments.removeFirst() {
        case "telex": config.method = .telex
        case "simple-telex": config.method = .simpleTelex
        case "vni": config.method = .vni
        default: fail("--method needs telex, simple-telex or vni")
        }
    case "--old-tones": config.modernTonePlacement = false
    case "--no-spelling": config.checksSpelling = false
    case "--no-restore": config.restoresNonVietnamese = false
    case "--extra-initials": config.allowsExtraOnsets = true
    case "--help", "-h":
        print("usage: vietyper-keys [--method telex|simple-telex|vni] [--old-tones] [--no-spelling] [--no-restore] [--extra-initials] [keys …]")
        print("Without keys, reads lines from standard input. \"<\" is Backspace.")
        exit(0)
    default:
        if argument.hasPrefix("--") { fail("unknown option \(argument); try --help") }
        lines.append(argument)
    }
}

/// The text a line of keys leaves behind.
func typed(_ keys: String, _ config: EngineConfig) -> String {
    var engine = Engine(config: config)
    var output = ""
    for key in keys {
        if key == "<" {
            if engine.isEmpty {
                if !output.isEmpty { output.removeLast() }
            } else {
                _ = engine.deleteBackward()
            }
        } else if engine.accepts(key), engine.type(key) {
            continue
        } else {
            output += engine.finish()
            output.append(key)
        }
    }
    return output + engine.finish()
}

if lines.isEmpty {
    while let line = readLine() { print(typed(line, config)) }
} else {
    for line in lines { print(typed(line, config)) }
}
