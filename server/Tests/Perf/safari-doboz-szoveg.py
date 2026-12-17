#!/usr/bin/env python3
"""Dobozok szövege és görgetősávja Safariban: a chrome-doboz-szoveg.mjs párja, ugyanazokkal a próbalapokkal és szabállyal.
A képeket és a feljegyzést egy mappába menti, az értékelést a box-judge.mjs végzi. Tesztmódú szerver kell.

    python3 Tests/Perf/make-dobozszoveg.py
    TN_FRONT=1 python3 -u Tests/Perf/safari-doboz-szoveg.py KÉPEK_MAPPÁJA [doboz-szűrő, pl. ^md]
"""
import base64, json, math, os, re, shutil, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, editor_url, move, pause, DOWN, UP, RIGHT_DOWN, RIGHT_UP   # noqa: E402

NODE = os.environ.get("TN_NODE") or shutil.which("node") or "/Users/Metatron/X-Code/RunTime/NodeJS/versions/node-v22.23.5-darwin-x64/bin/node"


def main():
    shots, only = sys.argv[1], re.compile(sys.argv[2] if len(sys.argv) > 2 else ".")
    zoom = float(os.environ.get("TN_ZOOM", "1"))
    os.makedirs(shots, exist_ok=True)
    probe = open(os.path.join(HERE, "box-probe.js"), encoding="utf8").read()
    s, results = Safari(), []
    try:
        s.call("POST", "/window/rect", {"x": 20, "y": 30, "width": 1600, "height": 1060})
        for sheet in os.environ.get("TN_SHEETS", "fajlok").split(","):
            s.open(editor_url(os.environ.get("TN_BASE", "http://localhost:8888"), "test/dobozszoveg/" + sheet))
            s.js(probe + "; return 1")
            ids = [i for i in s.js("return [...new Set([...document.querySelectorAll('.editor-canvas [data-node]')].map(e => e.dataset.node))]") if only.search(i)]
            for node in ids:
                # A kért nagyítás (TN_ZOOM, alap 1; görgőesemény a lapon belülről), majd a doboz középre pásztázva.
                for _ in range(20):
                    k = s.js("return __perf.view().k")
                    if abs(k / zoom - 1) < .004: break
                    s.js("__perf.wheel(800, 480, arguments[0]); return 1", max(-120, min(120, math.log2(k / zoom) / .002)))
                    time.sleep(.06)
                time.sleep(.7)
                for _ in range(12):
                    at = s.js("return __perf.node(arguments[0])", node)
                    dx, dy = (max(-380, min(380, v)) for v in (800 - at["x"], 470 - at["y"]))
                    if abs(dx) < 3 and abs(dy) < 3: break
                    s.pointer([move(800 - dx / 2, 470 - dy / 2, 0), RIGHT_DOWN, pause(60), move(800, 470, 60), move(800 + dx / 2, 470 + dy / 2, 60), pause(60), RIGHT_UP])
                    time.sleep(.3)
                s.pointer([move(20, 500, 0)]); time.sleep(.5)
                r = s.js("return __box.rect(arguments[0])", node)
                full = r["full"]

                def shot(name):
                    # A teljes ablak képe; a doboz területét az értékelő vágja ki (a kép képpontsűrűségével).
                    with open(os.path.join(shots, "%s-%s.png" % (node, name)), "wb") as f: f.write(base64.b64decode(s.call("GET", "/screenshot")))
                away = [move(20, 500, 0)]
                # A vezérelt Safari kattintása időnként elvész (más ablak van elöl): ilyenkor előtérbe hozva újra, legfeljebb háromszor.
                for attempt in range(3):
                    if attempt: subprocess.run(["open", "-a", "Safari"]); time.sleep(1.2)
                    shot("1-passziv")
                    s.js("return __box.watch(arguments[0])", node)
                    s.pointer([move(full["x"], full["y"], 0), DOWN, pause(40), UP] + away); time.sleep(1.2)
                    frames = s.js("return __box.stop()"); shot("2-kijelolt"); chosen = s.js("return __box.state(arguments[0])", node)
                    # A Safari WebDriver nem küld `dblclick` eseményt: a már kijelölt dobozon szkriptből megy.
                    s.js("const [x, y] = arguments; document.elementFromPoint(x, y).dispatchEvent(new MouseEvent('dblclick', {bubbles: true, clientX: x, clientY: y, detail: 2})); return 1", full["x"], full["y"])
                    time.sleep(.9)
                    shot("3-szerkesztett"); editing = s.js("return __box.state(arguments[0])", node)
                    for _ in range(2):
                        s.call("POST", "/actions", {"actions": [{"type": "key", "id": "keys", "actions": [{"type": "keyDown", "value": "\uE00C"}, {"type": "keyUp", "value": "\uE00C"}]}]}); time.sleep(.4)
                    s.js("return __box.watch(arguments[0])", node)
                    s.pointer([move(full["l"] - 60, max(110, full["t"] - 60), 0), DOWN, pause(40), UP] + away); time.sleep(.9)
                    leaving = s.js("return __box.stop()"); shot("4-ujra-passziv")
                    record = {"id": node, "rect": r, "inner": s.js("return innerWidth"), "frames": frames, "chosen": chosen, "editing": editing, "leaving": leaving}
                    if chosen["selected"] and editing["editing"]: break
                results.append(record)
    finally: s.close()
    with open(os.path.join(shots, "meres.json"), "w", encoding="utf8") as f: json.dump(results, f, ensure_ascii=False)
    sys.exit(subprocess.run([NODE, os.path.join(HERE, "box-judge.mjs"), shots]).returncode)


if __name__ == "__main__": main()
