"""Példány dobozok – működési próba Safariban (WebDriver), mellette egy valódi Chrome mint második felhasználó ugyanazon a
lapon (nem mérés). Lap: test/peldany. Előtte: a szerver leállítva `python3 Tests/Perf/instances-sheet.py`, majd a szerver
tesztmódban (`run.sh --port:8888 --test`). A lapot módosítja.
Használat: python3 -u Tests/Perf/safari-instances.py"""
import os, sys, time, json, subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import perf
from perf import move, DOWN, UP, RIGHT_DOWN, RIGHT_UP, pause, path, editor_url

HERE = os.path.dirname(os.path.abspath(__file__))
NODE = os.environ.get("TN_NODE", "/Users/Metatron/X-Code/RunTime/NodeJS/versions/node-v22.23.5-darwin-x64/bin/node")
ALT, SHIFT, CTRL, DELETE, ENTER, ESCAPE = "", "", "", "", "", ""
SHEET = "test/peldany"
fails = 0
def check(label, ok, detail=""):
    global fails
    print(("  ✓ " if ok else "  ✗ ") + label + ((" — " + str(detail)) if detail else ""), flush=True)
    if not ok: fails += 1

BOXES = """return [...document.querySelectorAll('g[data-node]')].map(g => { const r = (g.querySelector('.node-surface') || g).getBoundingClientRect();
  const name = g.querySelector('.node-name'), nr = name ? name.getBoundingClientRect() : null;
  return {id: g.dataset.node, x: Math.round(r.x + r.width / 2), y: Math.round(r.y + r.height / 2), w: Math.round(r.width), h: Math.round(r.height),
    name: name ? name.textContent : null, nameWidth: nr ? Math.round(nr.width) : 0, nameAbove: nr ? nr.bottom <= r.top + 2 : null,
    comment: (g.querySelector('.node-comment-text') || {}).textContent || null, text: (g.querySelector('.node-text') || {}).textContent || null}; })"""

class Peer:
    def __init__(self):
        self.proc = subprocess.Popen([NODE, os.path.join(HERE, "instances-peer.mjs"), SHEET], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        self.read()
    def read(self):
        while True:
            line = self.proc.stdout.readline()
            if not line: raise RuntimeError("A Chrome-társ leállt.")
            try: return json.loads(line)
            except ValueError: print("  (chrome) " + line.strip(), flush=True)
    def ask(self, cmd, **more):
        self.proc.stdin.write(json.dumps({"cmd": cmd, **more}) + "\n"); self.proc.stdin.flush()
        answer = self.read()
        if "error" in answer: raise RuntimeError(answer["error"])
        return answer["result"]
    def close(self):
        try: self.proc.stdin.write('{"cmd": "quit"}\n'); self.proc.stdin.flush(); self.proc.wait(timeout=15)
        except Exception: self.proc.kill()

def keys(s, *names):
    acts = [{"type": "keyDown", "value": n} for n in names] + [{"type": "keyUp", "value": n} for n in reversed(names)]
    s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": acts}]})
    s.call("DELETE", "/actions")

def drag(s, start, end, held=()):
    """Húzás bal gombbal, a `held` billentyűk a lenyomás előtt le-, az elengedés után felengedve."""
    actions = [move(*start, 0), DOWN, pause(140)] + path([start, end], 14) + [pause(120), UP]
    lead = len(held)
    pointer = [pause(30)] * lead + actions + [pause(30)] * lead
    key = [{"type": "keyDown", "value": k} for k in held] + [{"type": "pause"}] * len(actions) + [{"type": "keyUp", "value": k} for k in reversed(held)]
    s.pointer(pointer, key if held else None)
    s.call("DELETE", "/actions")

def boxes(s): return s.js(BOXES)
def by(s, i): return next((b for b in boxes(s) if b["id"] == i), None)
def names(all_boxes, ids): return " | ".join(str(next((b["name"] for b in all_boxes if b["id"] == i), "–")) for i in ids)
def empty(s):
    p = s.js("return __perf.emptyPoint()")
    if p: s.pointer([move(p["x"], p["y"], 0), DOWN, pause(40), UP]); time.sleep(.6)
def click(s, b): s.pointer([move(b["x"], b["y"], 0), DOWN, pause(40), UP]); time.sleep(.6)
def write(s, i, text):
    b = by(s, i)
    click(s, b)
    # A Safari WebDriver nem küld `dblclick` eseményt: a dupla kattintás szkriptből megy (Alt-tal: szöveg szerkesztése).
    s.js("const [x, y] = arguments; document.elementFromPoint(x, y).dispatchEvent(new MouseEvent('dblclick', {bubbles: true, clientX: x, clientY: y, detail: 2, altKey: true})); return 1", b["x"], b["y"])
    time.sleep(.9)
    s.js("document.execCommand('selectAll'); return 1")
    acts = []
    for ch in text: acts += [{"type": "keyDown", "value": ch}, {"type": "keyUp", "value": ch}, {"type": "pause", "duration": 30}]
    s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": acts}]})
    time.sleep(.3); keys(s, ENTER); time.sleep(.9)
def status(s): return s.js("const e = document.querySelector('.canvas-status'); return e ? e.textContent : ''")

# Előbb a Chrome-társ indul: az induló Chrome-ablak elvenné a fókuszt a Safaritól, és a fókusz nélküli Safari-ablak nem
# kapja meg a szimulált egéreseményeket (perf.py Safari.open); a Safari ezután kerül előtérbe.
c = Peer()
s = None
try:
    s = perf.Safari()
    s.open(editor_url("http://localhost:8888", SHEET))
    for _ in range(5):
        subprocess.run(["osascript", "-e", 'tell application "Safari" to activate']); time.sleep(1.5)
        if s.js("return document.hasFocus()"): break
    if not s.js("return document.hasFocus()"): print("FIGYELEM: a Safari ablaka nincs fókuszban.", flush=True)
    known = ["p1", "p2", "sima", "megj", "cel"]
    fresh = lambda who: [b for b in who if b["id"] not in known]

    def copy_drag(i, dx, dy, held):
        """Másoló húzás; ha a fókusz nélküli Safari-ablakba nem érkezett meg (nincs új doboz), egyszer újra."""
        for attempt in range(2):
            b = by(s, i)
            drag(s, (b["x"], b["y"]), (b["x"] + dx, b["y"] + dy), held); time.sleep(.6)
            keys(s, ESCAPE); time.sleep(.4); empty(s); time.sleep(1.5)
            new = fresh(boxes(s))
            if new: return new
            print("  (a húzás nem érkezett meg, újra: fókusz=%s)" % s.js("return document.hasFocus()"), flush=True)
            subprocess.run(["osascript", "-e", 'tell application "Safari" to activate']); time.sleep(1.5)
        return []

    print("Betöltés (Safari):", flush=True)
    all_s = boxes(s)
    check("öt doboz, a példányok neve sorszámmal", len(all_s) == 5 and names(all_s, ["p1", "p2"]) == "Szerver (1) | Szerver (2)", names(all_s, ["p1", "p2"]))
    p1, p2 = by(s, "p1"), by(s, "p2")
    check("a név a doboz fölött látszik (van mérete)", p1["nameWidth"] > 30 and p1["nameAbove"], str(p1["nameWidth"]))
    check("közös szöveg, saját megjegyzés", p1["text"] == "Közös doboz" and p2["text"] == "Közös doboz" and p1["comment"] is None and p2["comment"] == "tartalék gép")
    check("sima doboz megjegyzése látszik", "".join((by(s, "megj")["comment"] or "").split()) == "ezamegjegyzésadobozalatt", by(s, "megj")["comment"])
    wires = lambda: s.js("return document.querySelectorAll('[data-edge].wire').length")
    wires0 = wires()

    print("Shift + Alt + húzás: példánymásolat (Safari):", flush=True)
    new = copy_drag("sima", 260, 20, (ALT, SHIFT))
    i2 = new[0]["id"] if new else None
    check("egy új doboz jött létre", len(new) == 1, len(new))
    check("az eredeti (1), a másolat (2), a szöveg közös", names(boxes(s), ["sima", i2]) == "(1) | (2)" and new and new[0]["text"] == "Sima doboz", names(boxes(s), ["sima", i2]))
    check("nincs új vonal", wires() == wires0, str(wires0) + " → " + str(wires()))
    check("a Chrome-felhasználó is látja", names(c.ask("boxes"), ["sima", i2]) == "(1) | (2)", names(c.ask("boxes"), ["sima", i2]))
    known.append(i2)

    print("Alt + húzás: sima másolat (Safari, példányról):", flush=True)
    new = copy_drag("p2", 250, -30, (ALT,))
    plain = new[0]["id"] if new else None
    check("egy új doboz, a vonala is másolódott", len(new) == 1 and wires() == wires0 + 1, str(len(new)) + " doboz, " + str(wires()) + " vonal")
    check("a másolat önálló, a csoport sorszámai változatlanok", names(boxes(s), [plain, "p1", "p2"]) == "Szerver | Szerver (1) | Szerver (2)", names(boxes(s), [plain, "p1", "p2"]))
    known.append(plain)

    print("Helyi menü: Példánymásolat a doboz mellé (Safari):", flush=True)
    at = None
    for attempt in range(3):
        b = by(s, "sima")
        click(s, b); time.sleep(.4)
        s.pointer([move(b["x"], b["y"], 0), RIGHT_DOWN, pause(80), RIGHT_UP]); time.sleep(1)
        at = s.js("""const b = document.querySelector('[data-tool="instance-add"] button, button[data-tool="instance-add"], [data-tool="instance-add"]');
          if (!b || b.disabled) return null; const r = b.getBoundingClientRect(); return {x: r.x + r.width / 2, y: r.y + r.height / 2}""")
        if at: break
        print("  (a menü nem nyílt meg, újra: fókusz=%s, menügombok=%s)" % (s.js("return document.hasFocus()"), s.js("return document.querySelectorAll('[data-tool]').length")), flush=True)
        subprocess.run(["open", "-a", "Safari"]); time.sleep(1.5); empty(s)
    check("a menüben van a gomb", bool(at))
    if at: s.pointer(perf.tap(at["x"], at["y"])); time.sleep(1.5)
    empty(s); time.sleep(1.5)
    new = fresh(boxes(s))
    i3 = new[0]["id"] if new else None
    check("új doboz, (3) sorszámmal", len(new) == 1 and names(boxes(s), ["sima", i2, i3]) == "(1) | (2) | (3)", names(boxes(s), ["sima", i2, i3]))
    check("a Chrome-felhasználó is látja", names(c.ask("boxes"), ["sima", i2, i3]) == "(1) | (2) | (3)", names(c.ask("boxes"), ["sima", i2, i3]))
    known.append(i3)

    print("Közös módosítás:", flush=True)
    c.ask("write", id=i2, text="Chrome szoveg"); time.sleep(1.5)
    texts = [b["text"] for b in boxes(s) if b["id"] in ("sima", i2, i3)]
    check("Chrome ír → Safariban mindhárom példány átíródott", len(texts) == 3 and all(t == "Chrome szoveg" for t in texts), " | ".join(map(str, texts)))
    write(s, i3, "Safari szoveg"); empty(s); time.sleep(2)
    texts = [b["text"] for b in boxes(s) if b["id"] in ("sima", i2, i3)]
    check("Safari ír → Safariban mindhárom átíródott", len(texts) == 3 and all(t == "Safari szoveg" for t in texts), " | ".join(map(str, texts)))
    texts = [b["text"] for b in c.ask("boxes") if b["id"] in ("sima", i2, i3)]
    check("… és a Chrome-ban is", len(texts) == 3 and all(t == "Safari szoveg" for t in texts), " | ".join(map(str, texts)))
    check("a többi doboz nem változott", by(s, "cel")["text"] == "Vonal célja" and by(s, "p1")["text"] == "Közös doboz")

    print("Törlés és újraszámozás (Safari törli a 2.-at):", flush=True)
    click(s, by(s, i2)); keys(s, DELETE); time.sleep(1.8)
    check("Safari: a 3. doboz lett a 2.", by(s, i2) is None and names(boxes(s), ["sima", i3]) == "(1) | (2)", names(boxes(s), ["sima", i3]))
    check("Chrome: ugyanaz", names(c.ask("boxes"), ["sima", i2, i3]) == "(1) | – | (2)", names(c.ask("boxes"), ["sima", i2, i3]))
    s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": [{"type": "keyDown", "value": CTRL}, {"type": "pause", "duration": 200}, {"type": "keyDown", "value": "z"}, {"type": "keyUp", "value": "z"}, {"type": "pause", "duration": 200}, {"type": "keyUp", "value": CTRL}]}]})
    s.call("DELETE", "/actions"); time.sleep(2)
    check("visszavonva: újra (1) (2) (3) mindkét böngészőben", names(boxes(s), ["sima", i2, i3]) == "(1) | (2) | (3)" and names(c.ask("boxes"), ["sima", i2, i3]) == "(1) | (2) | (3)", names(boxes(s), ["sima", i2, i3]) + " / " + names(c.ask("boxes"), ["sima", i2, i3]))
    empty(s)

    print("Más által fogott példány (Chrome kijelöli az 1.-t, Safari a 2.-at írná):", flush=True)
    c.ask("click", id="p1"); time.sleep(1.5)
    write(s, "p2", "Tiltott")
    message = status(s)
    empty(s); time.sleep(1.5)
    check("Safari: a szöveg visszaállt, figyelmeztetéssel", by(s, "p2")["text"] == "Közös doboz" and "példány" in message, str(by(s, "p2")["text"]) + " / " + message)
    check("Chrome: a fogott példány változatlan", next(b for b in c.ask("boxes") if b["id"] == "p1")["text"] == "Közös doboz")
    c.ask("empty"); time.sleep(1.5)
    write(s, "p2", "Szabad"); empty(s); time.sleep(2)
    check("elengedés után módosítható, mindkét böngészőben", by(s, "p1")["text"] == "Szabad" and next(b for b in c.ask("boxes") if b["id"] == "p1")["text"] == "Szabad", str(by(s, "p1")["text"]))

    print("Újratöltve Safariban:", flush=True)
    time.sleep(1.5)
    s.open(editor_url("http://localhost:8888", SHEET))
    after, peer = boxes(s), c.ask("boxes")
    check("a dobozok száma egyezik a Chrome-mal", len(after) == len(peer), str(len(after)) + " / " + str(len(peer)))
    check("sorszámok és szövegek megmaradtak", names(after, ["sima", i2, i3, "p1", "p2"]) == "(1) | (2) | (3) | Szerver (1) | Szerver (2)" and by(s, i3)["text"] == "Safari szoveg", names(after, ["sima", i2, i3, "p1", "p2"]))
    errors = c.ask("errors")
    check("nincs hiba a Chrome konzolján", not errors, " | ".join(map(str, errors[:5])))
finally:
    if c: c.close()
    if s: s.close()
print("Rendben." if not fails else str(fails) + " hiba")
