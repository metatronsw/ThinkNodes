#!/usr/bin/env python3
"""A .md doboz szerkesztésének próbája Safariban, valódi billentyűkkel (feladatok: md-gepeles.json, lapon belüli rész: md-gepeles.js).
Ellenőrzi a forrást, a látszó szöveget, a tördelést, az ugrásokat, és a végén a fájlt és a visszavonást. Tesztmódú szerver kell.

    python3 -u Tests/Perf/safari-md-gepeles.py [KÉPEK_MAPPÁJA] [doboz-szűrő]
"""
import base64, json, os, re, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, editor_url, move, pause, DOWN, UP, RIGHT_DOWN, RIGHT_UP   # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", "projects", "test", "dobozszoveg"))
KEYS = {"Enter": "", "Backspace": "", "Delete": "", "Escape": "", "ArrowRight": "", "ArrowLeft": "", "ArrowUp": "", "ArrowDown": "", "End": "", "Home": ""}
META, SHIFT = "", ""


def main():
    shots, only = sys.argv[1] if len(sys.argv) > 1 else None, re.compile(sys.argv[2] if len(sys.argv) > 2 else ".")
    subprocess.run([sys.executable, os.path.join(HERE, "make-dobozszoveg.py")], check=True, stdout=subprocess.DEVNULL)
    if shots: os.makedirs(shots, exist_ok=True)
    tasks = [t for t in json.load(open(os.path.join(HERE, "md-gepeles.json"), encoding="utf8")) if only.search(t["box"])]
    s, bad = Safari(), 0

    def press(*keys, wait=55):
        # A módosítóbillentyű külön, kis szünettel: egyszerre küldve a Safari néha nem adja át a lapnak a betűt.
        actions = []
        for k in keys: actions += [{"type": "keyDown", "value": k}] + ([pause(60)] if len(keys) > 1 else [])
        for k in reversed(keys): actions += [{"type": "keyUp", "value": k}] + ([pause(40)] if len(keys) > 1 else [])
        s.call("POST", "/actions", {"actions": [{"type": "key", "id": "keys", "actions": actions + [pause(wait)]}]})

    def type_text(text):
        actions = []
        for c in text: actions += [{"type": "keyDown", "value": c}, {"type": "keyUp", "value": c}, pause(55)]
        s.call("POST", "/actions", {"actions": [{"type": "key", "id": "keys", "actions": actions}]})

    def run(step):
        if "type" in step: type_text(step["type"])
        elif "wait" in step: time.sleep(step["wait"] / 1000)
        elif "undo" in step: [press(META, "z") for _ in range(step["undo"])]
        elif "redo" in step: [press(META, SHIFT, "z") for _ in range(step["redo"])]
        else: [press(KEYS[step["key"]]) for _ in range(step.get("times", 1))]

    def picture(name):
        if shots:
            with open(os.path.join(shots, name + ".png"), "wb") as f: f.write(base64.b64decode(s.call("GET", "/screenshot")))

    def outside(full): s.pointer([move(full["l"] - 60, max(110, full["t"] - 60), 0), DOWN, pause(40), UP])

    try:
        s.call("POST", "/window/rect", {"x": 20, "y": 30, "width": 1600, "height": 1060})
        s.open(editor_url(os.environ.get("TN_BASE", "http://localhost:8888"), "test/dobozszoveg/gepeles"))
        s.js(open(os.path.join(HERE, "box-probe.js"), encoding="utf8").read() + open(os.path.join(HERE, "md-gepeles.js"), encoding="utf8").read() + "; return 1")
        s.js("window.__ev=[]; for (const n of ['pointerdown','pointerup','pointercancel','click','dblclick','contextmenu']) addEventListener(n, e => __ev.push(n+' '+Math.round(e.clientX)+','+Math.round(e.clientY)+' '+(e.target.closest?.('[data-node]')?.dataset.node ?? e.target.className?.baseVal ?? e.target.className)+' b'+e.button+' '+Math.round(performance.now())), true); for (const n of ['keydown','keyup','blur','focus','beforeinput']) addEventListener(n, e => { if (n[0] !== 'k' || e.metaKey || e.key === 'Meta') __ev.push(n+' '+(e.key ?? e.inputType ?? '')+' meta'+e.metaKey+' '+(e.target.className ?? 'ablak')+' '+Math.round(performance.now())); }, true); return 1")
        for box in dict.fromkeys(t["box"] for t in tasks):
            for _ in range(12):
                at = s.js("return __perf.node(arguments[0])", box)
                dx, dy = (max(-380, min(380, v)) for v in (800 - at["x"], 470 - at["y"]))
                if abs(dx) < 3 and abs(dy) < 3: break
                s.pointer([move(800 - dx / 2, 470 - dy / 2, 0), RIGHT_DOWN, pause(60), move(800, 470, 60), move(800 + dx / 2, 470 + dy / 2, 60), pause(60), RIGHT_UP]); time.sleep(.3)
            full = s.js("return __box.rect(arguments[0])", box)["full"]
            original = open(os.path.join(ROOT, box + ".md"), encoding="utf8").read()
            s.pointer([move(full["x"], full["y"], 0), DOWN, pause(40), UP, move(20, 500, 0)]); time.sleep(.8)
            s.js("const [x, y] = arguments; document.elementFromPoint(x, y).dispatchEvent(new MouseEvent('dblclick', {bubbles: true, clientX: x, clientY: y, detail: 2})); return 1", full["x"], full["y"]); time.sleep(.8)
            for n, task in enumerate(t for t in tasks if t["box"] == box):
                if "click" in task:
                    s.js("__ev.length = 0; return 1"); place = s.js("return __md.place(...arguments)", box, *task["click"])
                    if place: s.pointer([move(place["x"], place["y"], 0), DOWN, pause(40), UP, move(20, 500, 0)]); time.sleep(.6)
                if os.environ.get("TN_LOG"): print(s.js("return JSON.stringify([__md.state().caret, getSelection().focusNode.nodeName, getSelection().focusNode.data, getSelection().focusOffset])"))
                if task.get("end"): press(META, KEYS["ArrowDown"]); time.sleep(.2)
                before = s.js("return __md.state()"); s.js("return __md.watch()")
                for step in task["steps"]: run(step)
                time.sleep(.5)
                faults, now = s.js("return __md.stop()"), s.js("return __md.state()")
                if not now: picture("nincs"); print(s.js("return __ev.join('\\n')")); raise RuntimeError("a szerkesztő nem nyílt meg: " + box)
                source, html = now.get("source", ""), re.sub(r' class="[^"]*"', "", now.get("html", ""))
                if "source" in task and source != task["source"]: faults.append("forrás: %r, várt: %r" % (source, task["source"]))
                if "ends" in task and not source.endswith(task["ends"]): faults.append("forrás vége: %r, várt: %r" % (source[-len(task["ends"]) - 20:], task["ends"]))
                if "shown" in task and now["shown"].strip("\n") != task["shown"]: faults.append("látszik: %r" % now["shown"])
                if "shownHas" in task and task["shownHas"] not in now["shown"]: faults.append("látszik: %r" % now["shown"])
                if "has" in task and task["has"] not in html: faults.append("hiányzik: " + task["has"])
                if "lacks" in task and task["lacks"] in html: faults.append("megmaradt: " + task["lacks"])
                if task.get("differs") and source == before["source"]: faults.append("nem változott")
                if "caretMoved" in task and not ((now["caret"] or {}).get("x", 0) - (before["caret"] or {}).get("x", 0) >= task["caretMoved"]): faults.append("a kurzor nem mozdult: %s → %s" % (before["caret"], now["caret"]))
                if "lines" in task and now["height"] < 18 * task["lines"]: faults.append("nem tördelt: %s px" % now["height"])
                if now.get("spell"): faults.append("helyesírás-ellenőrző")
                print("%s %s – %s%s" % ("✘" if faults else "✔", box, task["name"], "".join("\n    " + f for f in faults)), flush=True)
                if faults and os.environ.get("TN_LOG"): print("\n".join(s.js("return __mdlog.concat(__ev.splice(0).slice(-40))")))
                bad += bool(faults); picture("%s-%d" % (box, n + 1))
            edited = (s.js("return __md.state()") or {}).get("source")
            outside(full); time.sleep(1.2)
            disk = lambda: open(os.path.join(ROOT, box + ".md"), encoding="utf8").read()
            checks = [("mentés", disk() == edited)]; picture(box + "-vege")
            if edited != original:
                # Felváltva billentyűvel és az eszköztár gombjával.
                mouse = len(original) % 2 == 1
                def history(label, *keys):
                    if not mouse: press(*keys); return
                    at = s.js("const r = document.querySelector('button[aria-label=\"' + arguments[0] + '\"]').getBoundingClientRect(); return {x: r.x + r.width / 2, y: r.y + r.height / 2}", label)
                    s.pointer([move(at["x"], at["y"], 0), DOWN, pause(40), UP])
                history("Visszavonás", META, "z"); time.sleep(1.5); checks.append(("visszavonás a szerkesztés után", disk() == original)); picture(box + "-vissza")
                history("Újra", META, SHIFT, "z"); time.sleep(1.5); checks.append(("újra a szerkesztés után", disk() == edited))
                outside(full); time.sleep(.5)
            for name, ok in checks: print("%s %s – %s" % ("✔" if ok else "✘", box, name), flush=True); bad += not ok
    finally: s.close()
    print("hibás: %d" % bad); sys.exit(bool(bad))


if __name__ == "__main__": main()
