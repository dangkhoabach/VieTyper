import Cocoa
import InputMethodKit

// The system finds the input method by this name; it comes from Info.plist so that the two
// cannot drift apart.
guard let connection = Bundle.main.infoDictionary?["InputMethodConnectionName"] as? String,
      let server = IMKServer(name: connection, bundleIdentifier: Bundle.main.bundleIdentifier)
else {
    exit(EXIT_FAILURE)
}

ForeignWords.warmUp()
// The session listens for the app's messages from the start, not from the first key.
_ = Session.shared

withExtendedLifetime(server) {
    NSApplication.shared.run()
}
