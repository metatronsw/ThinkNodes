"""Safari (WebDriver): doboz húzása, elengedés utáni képkockák, visszavonás késése és helyessége, újra, törlés + visszavonás.
Használat: python3 -u Tests/Perf/safari-undo.py [LAP=p1000]  (a lap a végén visszaáll)"""
import os, sys, time, statistics
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import perf
from perf import move, DOWN, UP, pause, drag, editor_url

CTRL = ""
fails = 0
def check(label, ok, detail=""):
    global fails
    print(("  ✓ " if ok else "  ✗ ") + label + ((" — " + str(detail)) if detail else ""), flush=True)
    if not ok: fails += 1

def keys(s, *names):
    acts = []
    for n in names: acts.append({"type": "keyDown", "value": n})
    for n in reversed(names): acts.append({"type": "keyUp", "value": n})
    s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": acts}]})

def ctrl_key(s, key):
    # Ctrl előre lenyomva (valós használat), majd a betű, mérés a betű lenyomásától.
    s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": [{"type": "keyDown", "value": CTRL}]}]})
    time.sleep(.4)
    s.js("window.__l = __perf.latencies(['keydown']); __perf.start(); return 1")
    s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": [{"type": "keyDown", "value": CTRL}, {"type": "keyDown", "value": key}, {"type": "keyUp", "value": key}]}]})
    time.sleep(1.2)
    frames = s.js("return __perf.stop()"); lat = s.js("return window.__l.stop()")
    s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": [{"type": "keyUp", "value": CTRL}]}]})
    s.call("DELETE", "/actions")
    return (lat[0] if lat else None), frames

pos = lambda s, i: s.js("const g = document.querySelector('g.node[data-node=\"' + arguments[0] + '\"]'); return g ? g.getAttribute('transform') : null", i)
s = perf.Safari()
rows = []
try:
    s.open(editor_url("http://localhost:8888", sys.argv[1] if len(sys.argv) > 1 else "p1000"))
    boxes = s.js("return __perf.nodes('box', 12)")[4:10]
    s.pointer([move(boxes[0]["x"], boxes[0]["y"], 0), DOWN, pause(40), UP, pause(300)]); time.sleep(1)
    for b in boxes[1:]:
        p0 = pos(s, b["id"])
        s.js("window.__r = __perf.latencies(['pointerup']); return 1")
        drag(s, [(b["x"], b["y"]), (b["x"] + 120, b["y"] + 80)], 12)
        s.js("__perf.start(); return 1"); time.sleep(1.2); after = s.js("return __perf.stop()"); rel = s.js("return window.__r.stop()")
        p1 = pos(s, b["id"])
        lat, undo = ctrl_key(s, "z")
        p2 = pos(s, b["id"])
        check(b["id"] + " húzás és visszavonás", p1 != p0 and p2 == p0, p0 + " → " + str(p1) + " → " + str(p2))
        rows.append({"release": rel[0] if rel else None, "afterMax": after["max"], "undo": lat, "undoMax": undo["max"]})
    b = boxes[2]; p0 = pos(s, b["id"])
    drag(s, [(b["x"], b["y"]), (b["x"] + 120, b["y"] + 80)], 12); time.sleep(1.2); p1 = pos(s, b["id"])
    ctrl_key(s, "z"); ctrl_key(s, "y"); time.sleep(.5)
    check("újra (Ctrl+Y) visszahozza a húzást", pos(s, b["id"]) == p1 and p1 != p0, str(pos(s, b["id"])))
    ctrl_key(s, "z"); time.sleep(.5)
    check("ismét visszavonva", pos(s, b["id"]) == p0)
    z = boxes[3]; z0 = pos(s, z["id"])
    edges = lambda: s.js("return document.querySelectorAll('[data-edge].wire').length")
    e0 = edges()
    s.pointer([move(z["x"], z["y"], 0), DOWN, pause(40), UP, pause(400)]); time.sleep(.6)
    keys(s, ""); time.sleep(1.5)
    check("törlés", pos(s, z["id"]) is None and edges() < e0, str(edges()))
    ctrl_key(s, "z"); time.sleep(.5)
    check("törlés visszavonása (helye és vonalai)", pos(s, z["id"]) == z0 and edges() == e0, str(pos(s, z["id"])) + ", vonal " + str(edges()))
finally:
    s.close()
for r in rows: print(r)
med = lambda k: statistics.median([r[k] for r in rows if isinstance(r[k], (int, float))]) if rows else None
print("medián: elengedés", med("release"), "| elengedés utáni leghosszabb képkocka", med("afterMax"), "| visszavonás", med("undo"), "| utána leghosszabb", med("undoMax"))
print("Rendben." if not fails else str(fails) + " hiba")
