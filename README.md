# VieTyper

An open-source Vietnamese input method for macOS. It is built on InputMethodKit, the system's
own interface for input methods, so it needs no Accessibility and no Input Monitoring
permission, and the part that receives your keys runs sandboxed with no access to the network.
One thing is the exception, and it is off until you turn it on: typing in place in a Windows
program run by Wine, which asks for the Accessibility permission.

## Status

Version 1.2.2 is the newest release. It has been tried on one Mac and one version of macOS
only (see [What has been tried](#what-has-been-tried)); reports from other setups are welcome
as issues.

## What it does

**Typing**

- **Typing methods.** Telex, VNI, and Simple Telex, where a `w` on its own stays `w`.
- **Tone placement.** The new style (`hoà`, `khoẻ`, `thuý`) or the old one (`hòa`, `khỏe`,
  `thúy`).
- **Keys in any order.** A tone or mark key works wherever it is typed in the word, not only
  right after its vowel.
- **Taking a mark back.** Typing its key again: `ass` gives `as`, `aaa` gives `aa`.
- **Drawing a word out.** The last letter typed again keeps the word as it is: `chafooo` gives
  `chàooo`, `owiii` gives `ơiii`.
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
- A small label by the text cursor says which of the two is on each time it changes. It can be
  turned off.
- The choice can be remembered for each application, and an application can be set to always
  start in one or the other.
- Optionally, a tap on a modifier key of your choice turns the word being typed back into the
  keys you pressed and leaves the rest of that word alone.

**Converting old text**

- **Old encodings to Unicode, and back.** The Convert page reads text written in the font
  encodings TCVN3 (ABC) and VNI Windows and writes it as Unicode, precomposed or combining. It
  writes the old encodings too.
- **It finds the encoding itself,** line by line, so an English line among old text stays as it
  is. A few words alone do not tell their encoding: the page then shows each way to read them
  and changes nothing until you choose.
- **Formatted text keeps its formatting.** Text pasted or opened as RTF is read font by font: a
  heading set in a capitals-only font such as `.VnTimeH` comes out in capitals, and the old
  fonts become Times New Roman or Arial.
- **Files.** `.txt`, `.csv`, `.srt` and `.rtf`, read in whatever encoding they were saved in.
  The result is saved as a new file; the file that was read is never written over.
- **Other changes.** Marks removed, capitals, small letters, first letters, sentence case, and
  tone marks moved to the new or the old place.
- **In any application.** A shortcut of your choice, or *Convert Selection to Unicode* in the
  input menu, replaces the selected text where it stands while VieTyper is the input source.
  *Convert to Unicode with VieTyper* in the Services menu does the same under any input source,
  and the menu bar panel converts what is on the clipboard. Nothing is shown and nothing is
  asked: text whose encoding is not certain is left as it is.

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
  default. A field that completes what you type and selects the rest, such as the address
  field of a browser, is typed the same way: the completion does not end the word. So is an
  application that answers late, such as a browser whose page is busy: VieTyper goes by what
  it typed itself until the application has caught up, and a word it could not place in the
  meantime is put right a moment later.
- **Composition.** The word is held in the system's composition area until it ends. macOS draws
  an underline under it; an input method cannot turn that off. VieTyper falls back to this by
  itself for an application that does not replace the text it is asked to, or whose text
  cannot be read back at all. It remembers that, except for a browser or an application built
  like one, which is tried in place again the next time.
  Visual Studio Code and the editors built from it are the exception: they are typed in place
  and stay so. The terminal inside them cannot be typed in place, and VieTyper cannot tell it
  from the editor, so Vietnamese typed in that terminal comes out wrong. Set them to
  composition if you type Vietnamese there.
- **Terminal.** Like composition, with Return, Tab and the Control keys sent along with the
  word, because terminals drop a key pressed while a word is being composed.
  Apple's Terminal and iTerm2 are typed without the underline: each change is typed over the
  word, and a composition that shows nothing is kept open while the word lasts, so that the
  terminal goes on telling VieTyper about Return and Backspace. kitty, WezTerm and Ghostty lose
  Return under such a composition and keep the underline. To have the underline back in
  Terminal or iTerm2, choose Terminal for it on the Apps page.

You can choose the way for any application yourself.

**Windows programs run by Wine**

A Windows program run by Wine, CrossOver or an application built on them tells an input method
nothing about its text, and can only be given a word once it is finished. Many such programs
show nothing of the word until then: the ones built on Chromium, Steam among them. That is how
VieTyper types in them at first.

**Type in place in Windows programs**, on the Apps page, changes that. Letters go to the
program as you type them, and when a key changes letters that are already there, VieTyper sends
the Backspace key for them and writes them again, the way a hand would. Nothing is underlined
and nothing is held back. Sending a key to another program is something macOS allows only with
the Accessibility permission, so the switch is off at first. The permission is used for those
keys and nothing else, and only in an application that reports nothing about its text.

How the permission is given depends on the macOS version:

- **Up to macOS 27.2**, macOS asks when you turn the switch on: allow VieTyper under System
  Settings › Privacy & Security › Accessibility.
- **From macOS 27.3**, macOS no longer asks, and calls the permission System & App Protection
  Override. Press **Open System Settings…** next to the switch, and on the page that opens
  press **+**, choose **VieTyperIM** under Recently Requested, and then **Override System
  Protections**. VieTyperIM is only on that menu for a while after the button was pressed.
  macOS words that choice as letting the program control the whole Mac, because it is the same
  permission whatever the program does with it. The other choice, Choose Apps, allows the keys
  in the applications you pick only, and VieTyper then types in place in those and the
  ordinary way everywhere else; it has not been tested.

What to know about it:

- VieTyper cannot see the text of such a program, so it goes by what it typed. A press of the
  pointer ends the word being typed, because the caret may have moved.
- A word that turns out not to be Vietnamese is put back when a key that types something ends
  it, such as Space or Return. Before a shortcut or an arrow key it stays as it is.
- With older versions of Wine, Steam changes the letters that the Western European code page lacks
  (ă arrives as a, ế as a question mark). That happens on the Windows side, after VieTyper has
  handed the letters over. ExeHarbor 2.1.3 on macOS 27 has a version in which they arrive as typed.

### What has been tried

The engine is tested headless with every Vietnamese syllable it knows, in each method and key
order, with the system's list of English words, and with random typing including Backspace.

The input method has been tried by a script that types into real applications
([Tools/HostTests](Tools/HostTests)), on macOS 27 on Apple silicon only: the standard text
fields of AppKit and WebKit, TextEdit, Notes, Safari, Microsoft Edge, Visual Studio Code, Xcode
and Terminal. Other applications, Intel Macs, and macOS 14 to 26, have not been tried yet.

The converter is tested headless with every Vietnamese letter in each encoding, against the
system's `iconv` where it knows the encoding, with some 20,000 pieces of made-up Vietnamese text
of one to twenty words, and with 210 lines of English, French, German, Spanish and Portuguese
that must come out untouched. The shortcut and the entry of the Services menu have been tried by
the same script in TextEdit, Safari, Microsoft Edge and Visual Studio Code. The converter has not
been tried on other people's real documents yet, nor in Word, Pages or Notes.

## Requirements

macOS 14 Sonoma or later, Apple silicon or Intel. No permission is asked for.

## Install

Download the latest version from
[apps.dangkhoabach.vn/vietyper](https://apps.dangkhoabach.vn/vietyper) or from
[Releases](https://github.com/dangkhoabach/VieTyper/releases), and drag VieTyper to
Applications.

1. The app is signed with an Apple Development certificate, not a Developer ID, and is not
   notarized, so macOS blocks the first launch. Open it once from
   **System Settings → Privacy & Security → Open Anyway**.
2. In the app, click **Install Input Method**, then **Switch to VieTyper**. No logging out and
   no permission is needed.
3. From then on, choose VieTyper from the input menu in the menu bar like any other input
   source. The app does not have to stay open.

The input method is a second program, which the app copies into `~/Library/Input Methods`. It
needs no approval of its own: the app takes the mark macOS puts on downloaded files off that
copy, so the system starts it from where it was installed.

Updates arrive through **Check for Updates…** in the app, signed with the release key. To
remove VieTyper, click **Remove Input Method…** on the Setup page, then move the app to the
Trash.

## Privacy

- The input method runs in the App Sandbox without a network entitlement: it cannot send
  anything anywhere.
- It asks for no permission, unless you turn on typing in place in Windows programs: that
  needs Accessibility, which lets the input method send keys. It sends Backspace, one key that
  stands for the letters it then writes, and the key you pressed once more; it reads nothing
  with it.
- What you type is never written to a file, a log or the pasteboard. It is kept in memory for
  the word being typed and no longer.
- Text you ask VieTyper to convert is changed in memory and goes back only to where you sent it
  from: the document, the clipboard or a file you chose. It is never logged, kept or sent
  anywhere. The clipboard is read only when you press the button, and not at all when what is
  on it is marked private, as password managers mark what they copy.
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
  turns what the engine says into edits of an application's text; the converter between the
  old encodings and Unicode, with its tables, its detector and its reader of RTF; and the
  settings. It is tested headless.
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

Releases are built, signed and packaged locally: see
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
