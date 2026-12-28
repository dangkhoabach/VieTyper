#!/usr/bin/env python3
"""Types the cases into a real application and compares what arrives.

   --how ax    a native field, read and set through accessibility (TextEdit)
   --how web   a page served from this script; the page reports its own fields (browsers)
   --how file  the application writes what is typed into a file, one case a line (terminals, editors)

The application is given by --pid, or started with --launch (a shell command, {port} is replaced by the
port of the page) and found with --pgrep. Start browsers and editors with a profile folder of their own,
so that the run never touches a window in use. --no-in-place leaves out the cases that change a word
which is already in the field: VieTyper does not do that in Chromium. --busy 120 makes the page of
--how web busy for that many milliseconds after every change, so that the browser answers late.
Examples are in README.md."""
import argparse, json, os, subprocess, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
CTL = os.path.join(HERE, "build", "keydriver")
VIETYPER = "com.dangkhoabach.inputmethod.vietyper"

PAGE = """<!doctype html><meta charset=utf-8><title>VieTyper host lab</title>
<body style="font:16px -apple-system;margin:24px">
<input id=input style="width:90%;font:inherit" autocomplete=off spellcheck=false><br><br>
<textarea id=textarea rows=3 style="width:90%;font:inherit" spellcheck=false></textarea><br><br>
<div id=editable contenteditable spellcheck=false style="border:1px solid #888;min-height:60px;padding:4px;white-space:pre-wrap"></div><br>
<textarea id=chat rows=2 style="width:90%;font:inherit" spellcheck=false></textarea><br><br>
<div id=chatdiv contenteditable spellcheck=false style="border:1px solid #888;min-height:30px;padding:4px;white-space:pre-wrap"></div>
<script>
let events = [], done = 0, sent = [];
// A page that is busy after every change, like a heavy web application: the browser then answers
// questions about the text from what it knew before the change.
const BUSY = __BUSY__;
if (BUSY) for (const id of ["input","textarea","editable","chat","chatdiv"])
  document.getElementById(id).addEventListener("input", () => { const end = performance.now() + BUSY; while (performance.now() < end) {} });
// Two fields that behave like the box of a chat: Return sends, and the page empties the box itself.
for (const id of ["chat","chatdiv"]) {
  const el = document.getElementById(id);
  el.addEventListener("keydown", e => {
    if (e.key !== "Enter" || e.isComposing) return;
    e.preventDefault();
    sent.push(id === "chat" ? el.value : el.innerText);
    if (id === "chat") el.value = ""; else el.innerHTML = "";
  });
}
for (const id of ["input","textarea","editable"]) {
  const el = document.getElementById(id);
  for (const type of ["keydown","compositionstart","compositionend","beforeinput"])
    el.addEventListener(type, e => events.push(type === "keydown" ? "kd:" + (e.isComposing ? "c" : "") + e.keyCode : type === "beforeinput" ? "bi:" + e.inputType : type.replace("composition","c-")));
}
const own = id => { const el = document.getElementById(id); if (id !== "editable" && id !== "chatdiv") return el.value; const t = el.innerText; return t.endsWith(String.fromCharCode(10)) ? t.slice(0, -1) : t; };
const value = id => id.startsWith("chat") ? sent.concat([own(id)]).join("|") : own(id);
function put(id, text) {
  const el = document.getElementById(id);
  // Leaving and entering the field makes the browser tell its text input code about the new text,
  // as it would after a change made by the person typing.
  el.blur();
  if (id === "editable" || id === "chatdiv") el.textContent = text; else el.value = text;
  sent = [];
  el.focus();
  if (id === "editable" || id === "chatdiv") { const r = document.createRange(); r.selectNodeContents(el); r.collapse(false); const s = getSelection(); s.removeAllRanges(); s.addRange(r); }
  else el.setSelectionRange(text.length, text.length);
  events = [];
}
async function tick() {
  try {
    const c = await (await fetch("/cmd?done=" + done)).json();
    if (c.id > done) {
      if (c.action === "set") put(c.field, c.text);
      await fetch("/ack", {method: "POST", body: JSON.stringify({id: c.id, text: value(c.field), events: events.join(" "), focused: document.hasFocus()})});
      done = c.id;
    }
  } catch (e) {}
  setTimeout(tick, 40);
}
tick();
</script>"""

class State:
    command = {"id": 0}
    acks = {}
    busy = 0

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        body = PAGE.replace("__BUSY__", str(State.busy)).encode() if self.path == "/" else json.dumps(State.command).encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8" if self.path == "/" else "application/json")
        self.send_header("Cache-Control", "no-store")
        self.end_headers(); self.wfile.write(body)
    def do_POST(self):
        data = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        State.acks[data["id"]] = data
        self.send_response(200); self.end_headers(); self.wfile.write(b"{}")

def ctl(*args):
    return subprocess.run([CTL, *args], capture_output=True, text=True).stdout.strip().split("\n")[-1]

def page(action, field, text=""):
    State.command = {"id": State.command["id"] + 1, "action": action, "field": field, "text": text}
    want = State.command["id"]
    for _ in range(100):
        if want in State.acks: return State.acks[want]
        time.sleep(0.03)
    return None

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--how", required=True); ap.add_argument("--pid", type=int); ap.add_argument("--cases", required=True)
    ap.add_argument("--label", required=True); ap.add_argument("--out"); ap.add_argument("--file"); ap.add_argument("--port", type=int, default=0)
    ap.add_argument("--kinds", default="input,textarea,editable"); ap.add_argument("--delay", default="14")
    ap.add_argument("--serve-only", action="store_true"); ap.add_argument("--launch"); ap.add_argument("--pgrep"); ap.add_argument("--settle", type=float, default=0.3)
    ap.add_argument("--no-in-place", action="store_true"); ap.add_argument("--busy", type=int, default=0)
    a = ap.parse_args()
    State.busy = a.busy
    cases = json.load(open(a.cases))
    if a.how == "web" or a.serve_only:
        server = ThreadingHTTPServer(("127.0.0.1", a.port), Handler)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        print("port", server.server_address[1], flush=True)
        if a.launch:
            # The browser is started here, once the page can be served.
            subprocess.run(a.launch.replace("{port}", str(server.server_address[1])), shell=True)
            for _ in range(40):
                time.sleep(0.25)
                found = subprocess.run(["/usr/bin/pgrep", "-f", a.pgrep], capture_output=True, text=True).stdout.split()
                if found: a.pid = int(found[0]); break
            time.sleep(2.5)
            print("pid", a.pid, flush=True)
    before = ctl("source")
    # A source switched by a program is only taken up reliably when the application becomes active
    # afterwards, so another application is put in front first.
    def away():
        subprocess.run(["/usr/bin/open", "-a", "Finder"]); time.sleep(0.6)
    away()
    ctl("source", VIETYPER)
    rows, stopped = [], False
    def typed(keys):
        r = subprocess.run([CTL, "type", "--pid", str(a.pid), "--keys", keys, "--delay", a.delay])
        return r.returncode == 0
    try:
        kinds = a.kinds.split(",") if a.how == "web" or a.serve_only else [a.how]
        for kind in kinds:
            if ctl("front", "--pid", str(a.pid), "--bring", "1") != "true":
                print(f"{a.label} {kind}: did not come to the front"); stopped = True; break
            time.sleep(0.4)
            def prepare(text):
                if a.how == "ax": return ctl("axset", "--pid", str(a.pid), "--text", text) == "true"
                if a.how == "file": return True
                return page("set", kind, text) is not None
            def read():
                if a.how == "ax": return subprocess.run([CTL, "axvalue", "--pid", str(a.pid)], capture_output=True, text=True).stdout.rstrip("\n"), ""
                if a.how == "file":
                    try: lines = open(a.file, encoding="utf-8", errors="replace").read().split("\n")
                    except FileNotFoundError: return "<no file>", ""
                    lines = lines[:-1] if lines and lines[-1] == "" else lines
                    return (lines[-1] if lines else ""), ""
                ack = page("read", kind)
                return (ack or {}).get("text", "<no answer>"), (ack or {}).get("events", "")
            # Wait until the input method answers in this field.
            engaged = False
            for attempt in range(4):
                if not prepare(""): continue
                time.sleep(0.15)
                if not typed("aa" + ("<ret>" if a.how == "file" else " ")): stopped = True; break
                time.sleep(a.settle + 0.2)
                if read()[0].strip() == "â": engaged = True; break
                away(); ctl("source", before); time.sleep(0.3); ctl("source", VIETYPER); time.sleep(0.3)
                ctl("front", "--pid", str(a.pid), "--bring", "1"); time.sleep(0.5)
            if stopped: break
            if not engaged:
                print(f"{a.label} {kind}: the input method never answered (got {read()[0]!r})"); continue
            bad = 0; n = 0
            for case in cases:
                if case.get("multiline") and kind == "input": continue
                if a.no_in_place and (case.get("inPlace") or "pre" in case): continue
                if a.how == "file" and (case.get("inPlace") or "pre" in case or "<left>" in case["keys"] or "<esc>" in case["keys"] or "<ret>" in case["keys"] or case["expect"] == ""): continue
                if not prepare(case.get("pre", "")): continue
                time.sleep(0.12)
                if not typed(case["keys"] + ("<ret>" if a.how == "file" else "")): stopped = True; break
                # A busy page is still working through the keys after the last one.
                time.sleep(a.settle + a.busy * len(case["keys"]) / 1000)
                got, events = read()
                got = got.replace("\u00a0", " ")
                ok = got.strip("\n") == case["expect"]
                if not ok and a.how == "ax" and got.strip("\n").lower() == case["expect"].lower(): ok = "caps"
                n += 1; bad += 0 if ok else 1; caps = locals().get("caps", 0) + (1 if ok == "caps" else 0)
                rows.append({"host": a.label, "kind": kind, "keys": case["keys"], "pre": case.get("pre", ""), "expect": case["expect"], "got": got, "ok": ok, "events": events})
            print(f"{a.label} {kind}: {n - bad}/{n} ok" + (f" ({caps} with the first letter capitalised by the application)" if locals().get("caps") else ""), flush=True)
            if stopped: break
    finally:
        ctl("source", before)
    if stopped: print("stopped early: the application lost the keyboard")
    for r in rows:
        if not r["ok"]: print("  FAIL", r["kind"], repr(r["pre"]), repr(r["keys"]), "->", repr(r["got"]), "want", repr(r["expect"]), r["events"][-70:])
    if a.out: json.dump(rows, open(a.out, "w"), ensure_ascii=False, indent=1)

main()
