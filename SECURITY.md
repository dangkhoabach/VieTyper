# Security policy

## Reporting a vulnerability

Please report security issues privately, not in a public issue:

- **GitHub:** Security tab → **Report a vulnerability** on this repository, or
- **Contact form** on [dangkhoabach.vn](https://dangkhoabach.vn), asking for a private channel.

Include the VieTyper version, your macOS version, the application you were typing in and the
steps to reproduce. Leave out anything you typed that you would not want read: a made-up
example that shows the fault is enough. You will get a reply within a week. Please give a fix
the chance to ship before you disclose the issue publicly.

## Supported versions

Only the latest release gets security fixes.

## How releases are signed

Releases are signed with an Apple Development certificate (Team ID `83829K9Z69`), not a
Developer ID, and are not notarized: Apple has not checked them, and macOS blocks the first
launch until you allow it under System Settings → Privacy & Security. Each release lists the
SHA-256 of its disk images, on GitHub and on the download page, to compare with the file you
downloaded. The source of every release is the commit its tag names.

The app copies the input method it carries into `~/Library/Input Methods` and takes the mark
macOS puts on downloaded files (`com.apple.quarantine`) off that copy, and off nothing else.
The copy is covered by the signature of the app you allowed, and macOS would otherwise run it
from a temporary copy of itself.

Updates are disk images signed with an EdDSA key whose public half is in the app. A copy that
is installed accepts no update without that signature.

## What an input method can see

While VieTyper is the selected input source, macOS hands it every key typed into a text field
before the application gets it. That is what an input method is for, and it is why VieTyper is
built in two parts with different rights:

- **The input method** (`VieTyperIM`) receives the keys. It runs in the App Sandbox with no
  network entitlement, so it has no way to send anything anywhere. Outside its sandbox it can
  read one folder, the one the app keeps the settings in, and write nowhere.
- **The app** (`VieTyper`) installs the input method, shows the settings and checks for updates.
  It never receives a key typed into another application.

VieTyper uses InputMethodKit, the system's own interface for input methods. It asks for no
Accessibility and no Input Monitoring permission, and gets no keys while another input source
is selected.

One setting changes that, and it is off until the user turns it on: typing in place in a
Windows program run by Wine. Such a program cannot be told to replace text, so the input method
sends it keys: Backspace for the letters to take away, F20 to stand for the letters it then
writes through InputMethodKit, and the key the user pressed once more when it has to come after
them. macOS allows a program to send keys only with the Accessibility permission, which
macOS 27.3 and later call System & App Protection Override, and which the user gives to the
input method in System Settings. The permission would also let a program read and drive other
applications; VieTyper uses it to send those keys and for nothing else.
With the setting on, the input method also hears when the pointer is pressed, anywhere, and
nothing more about it: a press ends the word being typed.

What is typed is never written to a file, a log or the pasteboard, and is kept in memory only
for the word being typed. The log carries the bundle identifier of an application whose text
could not be edited in place, never the text.

Text the user asks VieTyper to convert from an old encoding is changed in memory and goes back
only to where it came from:

- **The selection.** When the user presses the convert shortcut, or chooses the line in the
  input menu, the input method reads the selected text of the application through
  InputMethodKit and writes the converted text over it. It touches no pasteboard.
- **The Services menu.** macOS hands the selected text to the app and takes the converted text
  back.
- **The clipboard.** The app reads it only when the user presses Paste on the Convert page or
  Convert the clipboard in the menu bar panel, never in the background, and does not read what
  is marked as private or transient (the types listed at nspasteboard.org).
- **A file.** The app reads the file the user chose and writes the result only to the file the
  user names, never over the one it read.

None of that text is logged, stored or sent anywhere.

The input method stores two things, in its own sandbox: which applications could not be edited
in place, and whether Vietnamese was on, overall and in each application when that setting is
used. Both are lists of bundle identifiers.

## Scope

These are in scope:

- **Typed text leaving the input method:** any text or key written to a file, a log, the
  pasteboard or anywhere else that outlives the word being typed.
- **Converted text:** text handed over for conversion being written anywhere but back to where
  it came from, or the clipboard being read without the user pressing the button for it.
- **Network:** the input method opening a connection of any kind, or a release whose input
  method carries a network entitlement.
- **The sandbox:** the input method reading or writing outside its sandbox, other than reading
  the settings folder.
- **Settings:** a crafted settings file making the input method do anything but type
  differently, or stopping it from starting.
- **Keys sent:** the input method sending a key other than the ones named above, sending keys
  with the setting off, or using the Accessibility permission for anything else.
- **Installing:** the app putting anything but its own input method into
  `~/Library/Input Methods`, or being led to replace or delete something else there.
- **Updates:** installing an update that is not signed with the release key.

Out of scope:

- A Mac that is already compromised, or someone using it while it is unlocked.
- Another program that was given Accessibility or Input Monitoring permission and reads the
  keyboard by itself.
- What the application typed into does with the text once it has it.
