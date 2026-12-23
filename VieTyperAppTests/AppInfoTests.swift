import Foundation
import Testing
import VieTyperCore
@testable import VieTyper

@MainActor
struct AppInfoTests {
    @Test func theBuildIsShownOnlyWhenItSaysMore() {
        #expect(AboutInfo(info: ["CFBundleShortVersionString": "1.2.0", "CFBundleVersion": "1.2.0"]).versionText == "1.2.0")
        #expect(AboutInfo(info: ["CFBundleShortVersionString": "1.2.0", "CFBundleVersion": "45"]).versionText == "1.2.0 (45)")
        #expect(AboutInfo(info: ["CFBundleShortVersionString": "1.2.0"]).versionText == "1.2.0")
    }

    @Test func theReleaseDayIsReadFromTheInfoPlist() throws {
        let info = AboutInfo(info: ["AppReleaseDate": "2026-03-09"])
        let day = try #require(info.releaseDay)
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: day)
        #expect(parts.year == 2026)
        #expect(parts.month == 3)
        #expect(parts.day == 9)
    }

    @Test func aBuildThatWasNeverReleasedHasNoReleaseDay() {
        #expect(AboutInfo(info: ["AppReleaseDate": ""]).releaseDay == nil)
        #expect(AboutInfo(info: [:]).releaseDay == nil)
        #expect(AboutInfo(info: ["AppReleaseDate": "soon"]).releaseDay == nil)
    }

    @Test func updatesNeedBothTheFeedAndTheKey() {
        #expect(!AppUpdater.isConfigured(info: [:]))
        #expect(!AppUpdater.isConfigured(info: ["SUFeedURL": "https://example.com/appcast.xml"]))
        #expect(!AppUpdater.isConfigured(info: ["SUFeedURL": "https://example.com/appcast.xml", "SUPublicEDKey": ""]))
        #expect(AppUpdater.isConfigured(info: ["SUFeedURL": "https://example.com/appcast.xml", "SUPublicEDKey": "key"]))
    }

    @Test func theTestsRunAwayFromTheRealSettingsAndInputSources() {
        #expect(LaunchOptions.isTestHost)
        #expect(LaunchOptions.isIsolated)
        #expect(!LaunchOptions.updatesAtLaunch)
        #expect(SettingsStore.shared.fileURL != Settings.fileURL)
        #expect(InputMethodStatus.shared.installedBundle.path.hasPrefix(FileManager.default.temporaryDirectory.path))
        #expect(!AppUpdater.canCheck)
    }

    @Test func everySidebarPageHasATitleAndAnIcon() {
        let pages = SidebarSection.groups.flatMap(\.sections) + [.settings]
        #expect(Set(pages) == Set(SidebarSection.allCases))
        #expect(pages.count == SidebarSection.allCases.count)
    }
}
