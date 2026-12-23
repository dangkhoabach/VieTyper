@testable import VieTyperCore

/// Types `keys` the way an application would: word keys go to the engine, anything else ends the
/// word and passes through unchanged.
func typed(
    _ keys: String,
    _ config: EngineConfig = EngineConfig(),
    isForeignWord: ((String) -> Bool)? = nil
) -> String {
    var engine = Engine(config: config)
    var output = ""
    for key in keys {
        if key == "\u{8}" {
            if !engine.deleteBackward(), !output.isEmpty { output.removeLast() }
        } else if !engine.type(key) {
            output += engine.finish(isForeignWord: isForeignWord)
            output.append(key)
        }
    }
    return output + engine.finish(isForeignWord: isForeignWord)
}

/// The word as displayed before it ends.
func composing(_ keys: String, _ config: EngineConfig = EngineConfig()) -> String {
    var engine = Engine(config: config)
    for key in keys {
        if key == "\u{8}" { engine.deleteBackward() } else { engine.type(key) }
    }
    return engine.text
}

extension EngineConfig {
    static let vni = EngineConfig(method: .vni)
    static let simpleTelex = EngineConfig(method: .simpleTelex)
    static let classicTones = EngineConfig(modernTonePlacement: false)
    static let noSpelling = EngineConfig(checksSpelling: false, restoresNonVietnamese: false)
}
