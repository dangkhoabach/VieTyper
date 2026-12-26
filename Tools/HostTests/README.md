# Host tests

The engine and the composer are tested headless in `VieTyperCore`. These tools test the last step,
which no unit test reaches: the installed input method inside real applications. Keys are posted to
one application as a keyboard would send them, and what arrives in the text field is compared with
what should.

They are for development. VieTyper itself needs no permission; these tools need the Accessibility
permission for the terminal they are run from, because they post key events and read text fields.

## What is here

| File | What it is |
|---|---|
| `Sources/keydriver` | Posts keys to one process, reads and sets the focused field through accessibility, selects the input source. It stops typing the moment its target is no longer the active application. |
| `Sources/hostlab` | A window with one field of each kind applications are built from: `NSTextView`, `NSTextField`, and a web view with an input, a textarea and an editable element. |
| `run-app.py` | Runs the cases in a real application: a native field (accessibility), a web page it serves (browsers), or a file the application writes (terminals, editors). |
| `run-matrix.sh` | Runs everything: the lab window, TextEdit, Safari, Microsoft Edge, Terminal and Visual Studio Code. |
| `cases/common.json` | Words, sentences, English words, backspace, punctuation, an address, Return. |
| `cases/in-place.json` | Cases that only make sense when text is edited in place: a tone added to a word that is already there. |
| `cases/chat.json` | The box of a chat: Return sends, and the page empties the field itself. Run in the browser. |
| `cases/shortcut.json` | The shortcut that switches between Vietnamese and English, as it is out of the box. |
| `cases/convert.json` | The shortcut that converts the selected text: a sentence in TCVN3 and in VNI, the letter "ư" (a soft hyphen in TCVN3), undo, a part of the text, three paragraphs, a long text. |
| `cases/convert-quiet.json` | Selections the shortcut must leave alone: two words, text that is Unicode already, a line with signs, no selection. |
| `cases/convert/` | The same sentence as plain text and as RTF with an old font, for the editor and for the Services menu. |

A case is `{"keys": "vieejt ", "expect": "việt "}`, with an optional `"pre"` (text in the field before
typing), `"multiline": true` (skipped in one-line fields) and `"inPlace": true` (skipped where the
application writes to a file, since those are not edited in place). Keys are written as on a U.S. keyboard;
`<bs>`, `<ret>`, `<tab>`, `<esc>`, `<left>`, `<wait 200>` and the like are keys without a character.

## Running

```zsh
./build.sh
./run-matrix.sh                        # every host, 14 ms between keys
./run-matrix.sh --delay 60 edge vscode # two hosts at the speed of a fast typist
./run-matrix.sh --force composition    # one way of putting text in, for every application
./run-matrix.sh --convert              # converting old text: the shortcut in every host, and the Services menu
```

`--convert` sets the shortcut to Control-Option-C in the settings file for the length of the run and puts
the file back. The alert sound plays once for every case that must change nothing. The Services menu is
called on a pasteboard of its own, so the clipboard is not touched.

Build and install VieTyper first (`scripts/install-local.sh`) and enable it. The run selects VieTyper,
and selects the input source that was active before when it ends.

**The run takes over the keyboard** for a few minutes: leave the Mac alone while it runs. TextEdit,
Safari and Terminal are skipped when they are already open, so a window in use is never typed into;
Edge and Visual Studio Code are started as separate processes with an empty profile. Results are
written to `build/results`, one file a host, with what was typed, expected and received for each case.

## What the results mean

- A count such as `28/28 ok` is for one kind of field.
- `the input method never answered` means the field did not take up the input method that was
  selected by a program. macOS does this now and then to any input method; the run moves the focus
  away and back a few times before it gives up. It says nothing about typing.
- TextEdit capitalises the first letter of a sentence by itself; those cases are counted as passed
  and reported separately.
- 14 ms between keys is several times faster than anyone types. A failure that appears only at that
  speed is worth knowing about, and is not what a person would see; compare with `--delay 60`.
