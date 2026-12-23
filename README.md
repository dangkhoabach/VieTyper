# VieTyper

An open-source Vietnamese input method for macOS. It is built on InputMethodKit, the system's
own interface for input methods, so it needs no Accessibility and no Input Monitoring
permission, and the part that receives your keys runs sandboxed with no access to the network.

## Status

VieTyper is in development and has no release yet: there is nothing to download, and it can
only be built from source. This file describes the code as it is.

## What it does

**Typing**

- **Typing methods.** Telex, VNI, and Simple Telex, where a `w` on its own stays `w`.
- **Tone placement.** The new style (`hoà`, `khoẻ`, `thuý`) or the old one (`hòa`, `khỏe`,
  `thúy`).
- **Keys in any order.** A tone or mark key works wherever it is typed in the word, not only
  right after its vowel.
- **Taking a mark back.** Typing its key again: `ass` gives `as`, `aaa` gives `aa`.
- **`ươ` the short way.** `uow` gives `ươ`.
- **English words left alone.** When a word ends and is not a Vietnamese syllable, it is put
  back as the keys that were typed: `text` stays `text`. A word that is both, like `as` and
  `á`, comes out Vietnamese; typing the tone key twice gives the English one. After a doubled
  key, the system's English dictionary settles which spelling was meant: `issue`, not `isue`.
- **`z`, `w`, `j`, `f` as letters** when no Vietnamese syllable would come of them.
- **Fixing a word already typed.** With the caret at the end of a word, a tone key changes that
  word's tone. Not in Chromium browsers, Electron applications and Visual Studio Code: what
  they report about the text around the caret is not reliable, so VieTyper does not act on it.
- **Text shortcuts** that expand when a word ends with a space, a punctuation mark, Return or
  Tab.

**Vietnamese and English**

- A shortcut switches between the two (Control-Shift unless you choose another), and so does
  the input menu.
- The choice can be remembered for each application, and an application can be set to always
  start in one or the other.
- Optionally, a tap on a modifier key of your choice turns the word being typed back into the
  keys you pressed and leaves the rest of that word alone.

**The app**

- Installs the input method, turns it on and selects it, without logging out, and removes it
  again.
- A field to try the typing method in, with the keys of each method next to it.
- Text shortcuts with search, import and export; rules for single applications; the shortcut
  for Vietnamese and English.
- A panel in the menu bar for the things changed most often.
- English and Vietnamese, light and dark.

**How text gets into an application**

VieTyper has three ways, and picks one for each application:

- **In place.** The letters already in the document are replaced as you type, so there is no
  underline under the word and nothing to confirm. Before every change VieTyper reads back what
  is before the caret, and changes it only when it is the word it put there. This is the
  default.
- **Composition.** The word is held in the system's composition area until it ends. macOS draws
  an underline under it; an input method cannot turn that off. VieTyper falls back to this by
  itself, and remembers it, for an application whose text cannot be read back reliably.
  Visual Studio Code and the editors built from it start this way: their answers about the
  text come too late for typing in place.
- **Terminal.** Like composition, with Return, Tab and the Control keys sent along with the
  word, because terminals drop a key pressed while a word is being composed.

You can choose the way for any application yourself.

### What has been tried

The engine is tested headless with every Vietnamese syllable it knows, in each method and key
order, with the system's list of English words, and with random typing including Backspace.

The input method has been tried by a script that types into real applications
([Tools/HostTests](Tools/HostTests)), on macOS 27 only: the standard text fields of AppKit and
WebKit, TextEdit, Safari, Microsoft Edge, Visual Studio Code and Terminal. Other applications,
and macOS 14 to 26, have not been tried yet.

## Requirements

macOS 14 Sonoma or later, Apple silicon or Intel. No permission is asked for.

## Install

There is nothing to download yet: build it from source, as described below. A release will be
signed with a Developer ID and notarized by Apple.

## Privacy

- The input method runs in the App Sandbox without a network entitlement: it cannot send
  anything anywhere.
- What you type is never written to a file, a log or the pasteboard. It is kept in memory for
  the word being typed and no longer.
- No account, no telemetry, no analytics.
- Logs (`log stream --predicate 'subsystem == "com.dangkhoabach.inputmethod.vietyper"'`) carry
  the bundle identifier of an application whose text could not be edited in place, never text.
- The input method stores which applications could not be edited in place, and whether
  Vietnamese was on. Nothing else, and never text.

More in [SECURITY.md](SECURITY.md).

## How it works

- **`VieTyperCore`** (Swift package, Foundation only): the typing engine, which keeps the keys
  of the word being typed and works out its letters, marks and tone from the structure of the
  Vietnamese syllable; the table of syllables it checks words against; the composer, which
  turns what the engine says into edits of an application's text; and the settings. It is
  tested headless.
- **`VieTyperIM`** (InputMethodKit): the input method. It receives the keys, asks the core, and
  puts the text into the application. It reads the settings and writes nothing.
- **`VieTyperApp`** (SwiftUI and AppKit): the app in `/Applications`. It carries the input
  method inside it and installs it into `~/Library/Input Methods`.
- **`Tools/HostTests`**: the script that types into real applications, for development.
- The engine is written for this project. Sparkle, for updates, is the only third-party code;
  it is pinned in `Package.resolved`, linked by the app only, and its license is in
  [`ThirdPartyNotices.txt`](VieTyperApp/Resources/ThirdPartyNotices.txt).

## Build from source

Requirements: Xcode 26 or later.

```zsh
cp Local.xcconfig.example Local.xcconfig   # then pick a signing identity in it
open VieTyper.xcodeproj
```

`Local.xcconfig` (gitignored) is the project's base configuration, so the build fails until it
exists rather than silently picking an identity. The example explains the choices.

To put a build on your Mac:

```zsh
./scripts/install-local.sh
```

It builds a Release copy, puts `VieTyper.app` in `/Applications` and the input method in
`~/Library/Input Methods`, and opens the app. The Setup page of the app turns the input method on
and selects it; no logging out is needed.

Tests:

```zsh
cd VieTyperCore && swift test
xcodebuild test -project VieTyper.xcodeproj -scheme VieTyperApp -destination 'platform=macOS'
```

Typing in real applications is tested by a script that takes over the keyboard for a few minutes:
see [Tools/HostTests](Tools/HostTests).

Releases are built, signed, notarized and packaged locally: see
[docs/release.md](docs/release.md).

## Forking

Change these before you ship your own build, so it doesn't share an input source, settings or
updates with the official app:

- `PRODUCT_BUNDLE_IDENTIFIER` of both targets in the Xcode project, and every place that spells
  the identifiers out: `VieTyperIM/VieTyperIM.entitlements`, `InputSources.swift` and
  `Settings.swift`.
- The Sparkle feed and key in `VieTyperApp/Info.plist`, with your own.

## Security

Please report vulnerabilities privately, as described in [SECURITY.md](SECURITY.md).

## Contributing

Issues are welcome. This is a personal project, so pull requests are read but may not be
merged.

## License

[MIT](LICENSE) for the source code. The VieTyper name and app icon are not covered by the
license; use your own for a fork.
