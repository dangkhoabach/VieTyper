#!/bin/zsh
# Types the test cases into real applications through the installed input method and prints,
# for each kind of field, how many cases arrived as expected.
#
#   ./run-matrix.sh [--delay 14] [--force direct|composition|terminal] [--out <folder>] [host ...]
#
# Hosts: lab textedit safari edge terminal vscode (all of them when none is named).
# --delay is the time between two keys in milliseconds; 14 is far faster than a person, 60 a fast typist.
# --force makes the input method use one way of putting text in for every application, for the length
#   of the run, by setting "forcedOutput" in the settings file; the file is put back afterwards.
#
# The run takes the keyboard: every application is started for the run, comes to the front, and is
# closed again. TextEdit, Safari and Terminal are skipped when they are open already; Edge and VS Code
# are started as separate processes with an empty profile of their own in build/tmp. So no window in
# use is touched. Typing stops when the application under test loses the keyboard.
# Needs: ./build.sh, VieTyper installed and enabled, and the Accessibility permission for this terminal.
set -u
cd "$(dirname "$0")"
here=$PWD
tmp=$here/build/tmp
out=$here/build/results
delay=14
force=""
hosts=()
while (( $# )); do
  case $1 in
    --delay) delay=$2; shift 2 ;;
    --force) force=$2; shift 2 ;;
    --out) out=$2; shift 2 ;;
    *) hosts+=($1); shift ;;
  esac
done
(( ${#hosts} )) || hosts=(lab textedit safari edge terminal vscode)
[[ -x build/keydriver ]] || { echo "Run ./build.sh first."; exit 1; }
mkdir -p "$tmp" "$out"

settings="$HOME/Library/Application Support/com.dangkhoabach.vietyper/settings.json"
before=$(build/keydriver source | tail -1)
saved=""
restore() {
  build/keydriver source "$before" > /dev/null
  if [[ -n $force ]]; then
    if [[ -n $saved ]]; then cp "$saved" "$settings"; else rm -f "$settings"; fi
  fi
}
trap restore EXIT INT TERM

if [[ -n $force ]]; then
  if [[ -f $settings ]]; then saved=$tmp/settings-before.json; cp "$settings" "$saved"; fi
  mkdir -p "$(dirname "$settings")"
  python3 - "$settings" "$force" <<'PY'
import json, os, sys
path, mode = sys.argv[1], sys.argv[2]
data = json.load(open(path)) if os.path.exists(path) else {}
data["forcedOutput"] = mode
json.dump(data, open(path, "w"), ensure_ascii=False, indent=2)
PY
fi

# In-place editing has cases of its own: words that are already in the document.
cases=$tmp/cases.json
python3 - "$force" "$cases" <<'PY'
import json, sys
cases = json.load(open("cases/common.json"))
if sys.argv[1] in ("", "direct"): cases += json.load(open("cases/in-place.json"))
json.dump(cases, open(sys.argv[2], "w"), ensure_ascii=False)
PY

# What the input method learned in earlier runs would decide this one.
build/keydriver forget
started=$(date "+%Y-%m-%d %H:%M:%S")

label() { echo "$1${force:+-$force}-${delay}ms"; }
stop() { [[ -n ${1:-} ]] && kill "$1" 2> /dev/null; sleep 1; }
# An application that is already open belongs to the person at the Mac: it is not typed into and not
# closed. The browsers with a profile of their own are separate processes and are not affected.
in_use() {
  if pgrep -f "$1" > /dev/null; then echo "$2 is open already: close it to test it. Skipped."; return 0; fi
  return 1
}

for host in $hosts; do
  name=$(label $host)
  echo "=== $name"
  case $host in
    lab)
      pkill -x HostLab; sleep 0.3
      open -n build/HostLab.app; sleep 2
      pid=$(pgrep -x HostLab | head -1)
      build/keydriver run "$cases" --pid $pid --delay $delay --out "$out/$name.json" | tail -7
      # The shortcut for Vietnamese and English, as it is out of the box: Control-Shift.
      build/keydriver run cases/shortcut.json --pid $pid --kinds textview,web-textarea --delay $delay --out "$out/$name-shortcut.json" | tail -2
      stop $pid ;;
    textedit)
      in_use "TextEdit.app/Contents/MacOS/TextEdit$" TextEdit && continue
      : > "$tmp/textedit.txt"
      open -a TextEdit "$tmp/textedit.txt"; sleep 2.5
      pid=$(pgrep -x TextEdit | head -1)
      python3 run-app.py --how ax --pid $pid --cases "$cases" --label $name --delay $delay --out "$out/$name.json" | tail -8
      stop $pid ;;
    safari)
      in_use "Safari.app/Contents/MacOS/Safari$" Safari && continue
      python3 run-app.py --how web --cases "$cases" --label $name --delay $delay --out "$out/$name.json" \
        --launch "open -a Safari http://127.0.0.1:{port}/" --pgrep "Safari.app/Contents/MacOS/Safari$" | grep -v "^port\|^pid" | tail -10
      stop "$(pgrep -f "Safari.app/Contents/MacOS/Safari$" | head -1)" ;;
    edge)
      rm -rf "$tmp/edge-profile"; mkdir -p "$tmp/edge-profile"
      match="^/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge --user-data-dir=$tmp/edge-profile"
      python3 run-app.py --how web --cases "$cases" --label $name --delay $delay --out "$out/$name.json" --no-in-place \
        --launch "open -n -a 'Microsoft Edge' --args --user-data-dir=$tmp/edge-profile --no-first-run --no-default-browser-check http://127.0.0.1:{port}/" \
        --pgrep "$match" | grep -v "^port\|^pid" | tail -10
      stop "$(pgrep -f "$match" | head -1)"
      # The box of a chat: Return sends, and the page empties the field itself.
      rm -rf "$tmp/edge-profile"; mkdir -p "$tmp/edge-profile"
      python3 run-app.py --how web --kinds chat,chatdiv --cases cases/chat.json --label $name-chat --delay $delay --out "$out/$name-chat.json" \
        --launch "open -n -a 'Microsoft Edge' --args --user-data-dir=$tmp/edge-profile --no-first-run --no-default-browser-check http://127.0.0.1:{port}/" \
        --pgrep "$match" | grep -v "^port\|^pid" | tail -10
      stop "$(pgrep -f "$match" | head -1)" ;;
    terminal)
      in_use "Terminal.app/Contents/MacOS/Terminal$" Terminal && continue
      # The shell is replaced by cat, so that what is typed lands in a file, one case a line.
      printf '#!/bin/sh\nclear\nexec cat > "%s"\n' "$tmp/terminal.txt" > "$tmp/terminal.command"
      chmod +x "$tmp/terminal.command"; rm -f "$tmp/terminal.txt"
      open -a Terminal "$tmp/terminal.command"; sleep 3.5
      pid=$(pgrep -x Terminal | head -1)
      python3 run-app.py --how file --file "$tmp/terminal.txt" --pid $pid --cases "$cases" --label $name --delay $delay --settle 0.35 --out "$out/$name.json" | tail -8
      stop $pid ;;
    vscode)
      rm -rf "$tmp/vscode-profile" "$tmp/vscode-extensions"; mkdir -p "$tmp/vscode-profile/User" "$tmp/vscode-extensions"
      cp cases/vscode-settings.json "$tmp/vscode-profile/User/settings.json"
      : > "$tmp/vscode.txt"
      open -n -a "Visual Studio Code" --args --user-data-dir "$tmp/vscode-profile" --extensions-dir "$tmp/vscode-extensions" \
        --disable-workspace-trust --skip-welcome --skip-release-notes -n "$tmp/vscode.txt"; sleep 7
      pid=$(pgrep -f "Visual Studio Code.app/Contents/MacOS/(Electron|Code) --user-data-dir $tmp/vscode-profile" | head -1)
      [[ -n $pid ]] && python3 run-app.py --how file --file "$tmp/vscode.txt" --pid $pid --cases "$cases" --label $name --delay $delay --settle 0.6 --out "$out/$name.json" | tail -8
      stop $pid ;;
    *) echo "unknown host $host" ;;
  esac
done

echo "=== applications the input method gave up editing in place during this run"
/usr/bin/log show --start "$started" --style compact \
  --predicate 'subsystem == "com.dangkhoabach.inputmethod.vietyper" AND category == "host"' 2> /dev/null \
  | grep -o "direct mode not usable in .*" | sort -u | grep . || echo "none"
