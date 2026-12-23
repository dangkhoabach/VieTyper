import Foundation

/// A folder of its own for one test, removed when the test is over.
final class ScratchFolder {
    let url: URL

    init() {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("VieTyperTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    /// Writes a bundle that has nothing but a version and one more file, and returns where it is.
    @discardableResult
    func makeBundle(named name: String = "Source/VieTyperIM.app", version: String, marker: String = "new") -> URL {
        let bundle = url.appendingPathComponent(name)
        let contents = bundle.appendingPathComponent("Contents")
        try? FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleShortVersionString": version, "CFBundleVersion": version]
        let data = try? PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try? data?.write(to: contents.appendingPathComponent("Info.plist"))
        try? Data(marker.utf8).write(to: contents.appendingPathComponent("marker.txt"))
        return bundle
    }
}
