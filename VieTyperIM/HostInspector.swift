import Cocoa
import VieTyperCore

/// Finds out what kind of application a bundle identifier is, once for each application.
enum HostInspector {
    nonisolated(unsafe) private static var known: [String: Hosts.Kind] = [:]

    static func kind(of bundleID: String) -> Hosts.Kind {
        if let kind = known[bundleID] { return kind }
        var kind = Hosts.kind(of: bundleID)
        if kind == .other, !bundleID.isEmpty,
           let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            kind = Hosts.kind(of: bundleID, carriesChromium: carriesChromium(app))
        }
        known[bundleID] = kind
        return kind
    }

    /// Electron applications carry the Electron framework; Chromium browsers keep their renderer
    /// helper inside a framework named after the browser.
    static func carriesChromium(_ app: URL) -> Bool {
        let files = FileManager.default
        let frameworks = app.appendingPathComponent("Contents/Frameworks")
        guard let names = try? files.contentsOfDirectory(atPath: frameworks.path) else { return false }
        if names.contains("Electron Framework.framework") || names.contains("Chromium Embedded Framework.framework") {
            return true
        }
        for name in names where name.hasSuffix(" Framework.framework") {
            let versions = frameworks.appendingPathComponent(name).appendingPathComponent("Versions")
            for version in (try? files.contentsOfDirectory(atPath: versions.path)) ?? [] {
                let helpers = versions.appendingPathComponent(version).appendingPathComponent("Helpers")
                let found = (try? files.contentsOfDirectory(atPath: helpers.path)) ?? []
                if found.contains(where: { $0.hasSuffix("Helper (Renderer).app") }) { return true }
            }
        }
        return false
    }
}
