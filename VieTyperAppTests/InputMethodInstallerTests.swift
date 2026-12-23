import Foundation
import Testing
@testable import VieTyper

@MainActor
struct InputMethodInstallerTests {
    private let scratch = ScratchFolder()
    private let control = PretendInputSources()
    private var installer: InputMethodInstaller {
        InputMethodInstaller(folder: scratch.url.appendingPathComponent("Input Methods"), control: control)
    }

    private func marker(in bundle: URL) -> String? {
        try? String(contentsOf: bundle.appendingPathComponent("Contents/marker.txt"), encoding: .utf8)
    }

    @Test func aFirstInstallCopiesRegistersTurnsOnAndStarts() throws {
        let source = scratch.makeBundle(version: "1.2.0")
        #expect(installer.installedVersion == nil)
        try installer.install(from: source, enabling: true)
        #expect(installer.installedVersion == BundleVersion(version: "1.2.0"))
        #expect(marker(in: installer.installedBundle) == "new")
        #expect(control.calls == ["stop", "register", "enable", "start"])
        #expect(control.isEnabled)
        // Nothing of the staging copy is left beside it.
        let left = try FileManager.default.contentsOfDirectory(atPath: installer.folder.path)
        #expect(left == [InputMethodInstaller.bundleName])
    }

    @Test func theInstalledCopyCarriesNoDownloadMark() throws {
        let source = scratch.makeBundle(version: "1.2.0")
        let name = InputMethodInstaller.downloadMark
        let value = Array("0083;00000000;Browser;".utf8)
        let marked = [source.path, source.appendingPathComponent("Contents").path,
                      source.appendingPathComponent("Contents/marker.txt").path]
        for path in marked { #expect(setxattr(path, name, value, value.count, 0, XATTR_NOFOLLOW) == 0) }
        try installer.install(from: source, enabling: true)
        let installed = installer.installedBundle
        for path in [installed.path, installed.appendingPathComponent("Contents").path,
                     installed.appendingPathComponent("Contents/marker.txt").path] {
            #expect(getxattr(path, name, nil, 0, 0, XATTR_NOFOLLOW) == -1)
        }
        // The app's own copy keeps its mark: only what was installed is changed.
        #expect(getxattr(source.path, name, nil, 0, 0, XATTR_NOFOLLOW) > 0)
    }

    @Test func anUpdateOfTheSelectedCopySwitchesAwayAndBack() throws {
        try installer.install(from: scratch.makeBundle(named: "Old/VieTyperIM.app", version: "1.0.0", marker: "old"), enabling: true)
        control.selectInputMethod()
        let before = control.calls.count
        try installer.install(from: scratch.makeBundle(version: "1.1.0"), enabling: true)
        #expect(Array(control.calls.dropFirst(before)) == ["selectKeyboardLayout", "stop", "register", "enable", "start", "select"])
        #expect(control.isSelected)
        #expect(marker(in: installer.installedBundle) == "new")
        #expect(installer.installedVersion == BundleVersion(version: "1.1.0"))
    }

    @Test func anUpdateCanLeaveATurnedOffCopyOff() throws {
        try installer.install(from: scratch.makeBundle(version: "1.0.0"), enabling: false)
        #expect(!control.isEnabled)
        #expect(!control.calls.contains("enable"))
    }

    @Test func aCopyThatFailsLeavesTheOldOneInPlace() throws {
        try installer.install(from: scratch.makeBundle(named: "Old/VieTyperIM.app", version: "1.0.0", marker: "old"), enabling: true)
        let before = control.calls
        let missing = scratch.url.appendingPathComponent("Nowhere/VieTyperIM.app")
        #expect(throws: (any Error).self) { try installer.install(from: missing, enabling: true) }
        #expect(marker(in: installer.installedBundle) == "old")
        // The running input method was not stopped for a copy that never arrived.
        #expect(control.calls == before)
    }

    @Test func removingDeletesTheCopyAndTurnsItOff() throws {
        try installer.install(from: scratch.makeBundle(version: "1.0.0"), enabling: true)
        control.selectInputMethod()
        try installer.remove()
        #expect(installer.installedVersion == nil)
        #expect(!FileManager.default.fileExists(atPath: installer.installedBundle.path))
        #expect(!control.isEnabled)
        #expect(!control.isSelected)
        #expect(control.calls.suffix(3) == ["selectKeyboardLayout", "disable", "stop"])
    }

    @Test func removingWhatIsNotThereIsNoError() throws {
        try installer.remove()
        #expect(installer.installedVersion == nil)
    }

    @Test func versionsCompareNumberByNumber() {
        #expect(BundleVersion(version: "1.9") < BundleVersion(version: "1.10"))
        #expect(BundleVersion(version: "0.9.9") < BundleVersion(version: "1.0"))
        #expect(!(BundleVersion(version: "1.0.0") < BundleVersion(version: "1.0")))
        #expect(!(BundleVersion(version: "2.0") < BundleVersion(version: "1.9.9")))
        #expect(BundleVersion(version: "1.0", build: "3") < BundleVersion(version: "1.0", build: "12"))
        #expect(BundleVersion(version: "1.0", build: "7").description == "1.0 (7)")
        #expect(BundleVersion(version: "1.0").description == "1.0")
        #expect(BundleVersion(bundle: scratch.url.appendingPathComponent("None.app")) == nil)
    }
}

@MainActor
struct InputMethodStatusTests {
    private let scratch = ScratchFolder()
    private let control = PretendInputSources()

    private func status(embedded version: String? = "1.1.0") -> InputMethodStatus {
        let installer = InputMethodInstaller(folder: scratch.url.appendingPathComponent("Input Methods"), control: control)
        return InputMethodStatus(installer: installer, embeddedBundle: version.map { scratch.makeBundle(version: $0) })
    }

    private func installOld(_ version: String = "1.0.0") {
        scratch.makeBundle(named: "Input Methods/VieTyperIM.app", version: version, marker: "old")
    }

    @Test func theStagesFollowTheThreeFacts() {
        let status = status()
        #expect(status.stage == .notInstalled)
        #expect(!status.isInstalled)
        status.install()
        #expect(status.stage == .enabled)
        #expect(status.installedVersion == BundleVersion(version: "1.1.0"))
        status.select()
        #expect(status.stage == .selected)
        #expect(status.failure == nil)
        status.remove()
        #expect(status.stage == .notInstalled)
    }

    @Test func aCopyThatGoesAwayIsToldToTheInputSources() {
        installOld()
        let status = status()
        #expect(!control.calls.contains("bundleIsMissing"))
        status.remove()
        #expect(control.calls.last == "bundleIsMissing")
        // Once is enough: nothing is told again while there is still no copy.
        status.refresh()
        #expect(control.calls.filter { $0 == "bundleIsMissing" }.count == 1)
    }

    @Test func aStartWithoutACopyIsToldToTheInputSources() {
        let status = status()
        #expect(control.calls == ["bundleIsMissing"])
        status.install()
        status.remove()
        #expect(control.calls.filter { $0 == "bundleIsMissing" }.count == 1)
    }

    @Test func enabledOrSelectedMeansNothingWithoutACopyOnDisk() {
        control.isEnabled = true
        control.isSelected = true
        #expect(status().stage == .notInstalled)
    }

    @Test func selectingTurnsItOnFirst() {
        installOld("1.1.0")
        let status = status()
        #expect(status.stage == .installed)
        status.select()
        #expect(status.stage == .selected)
        #expect(control.calls == ["register", "enable", "select"])
    }

    @Test func turningOnStopsAtEnabled() {
        installOld("1.1.0")
        let status = status()
        status.turnOn()
        #expect(status.stage == .enabled)
    }

    @Test func anOlderCopyIsReplacedAndStaysTurnedOff() {
        installOld("1.0.0")
        let status = status()
        #expect(status.needsUpdate)
        status.updateIfOlder()
        #expect(!status.needsUpdate)
        #expect(status.installedVersion == BundleVersion(version: "1.1.0"))
        #expect(status.stage == .installed)
        #expect(!control.calls.contains("enable"))
    }

    @Test func anOlderCopyThatWasOnStaysOn() {
        installOld("1.0.0")
        control.isEnabled = true
        let status = status()
        status.updateIfOlder()
        #expect(status.stage == .enabled)
    }

    @Test func aCopyAsNewOrNewerIsLeftAlone() {
        installOld("1.1.0")
        let same = status()
        same.updateIfOlder()
        #expect(control.calls.isEmpty)
        installOld("2.0.0")
        let newer = status()
        #expect(!newer.needsUpdate)
        newer.updateIfOlder()
        #expect(control.calls.isEmpty)
        #expect(newer.installedVersion == BundleVersion(version: "2.0.0"))
    }

    @Test func installingWithNothingToInstallSaysSo() {
        let status = status(embedded: nil)
        status.install()
        #expect(status.failure != nil)
        #expect(status.stage == .notInstalled)
        // Nothing was asked of the input sources.
        #expect(control.calls == ["bundleIsMissing"])
    }

    @Test func becomingSelectedIsAnnouncedOnce() {
        installOld("1.1.0")
        let status = status()
        var announcements = 0
        status.onSelected = { announcements += 1 }
        status.select()
        status.refresh()
        #expect(announcements == 1)
    }
}
