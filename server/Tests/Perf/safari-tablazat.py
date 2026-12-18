#!/usr/bin/env python3
"""Táblázatdobozok nézetei Safariban: nyugalmi kép, kijelölt, szerkesztett (cella nyitva és zárva), szerkesztés után
kijelölt és újra nyugalmi állapot képe és mérése (table-probe.js); az értékelést a table-judge.mjs végzi. Tesztmódú szerver kell.

    python3 Tests/Perf/make-tablazat.py
    python3 -u Tests/Perf/safari-tablazat.py KÉPEK_MAPPÁJA [doboz-szűrő, pl. ^t-alap]
"""
import base64, json, math, os, re, shutil, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, editor_url, move, pause, DOWN, UP, RIGHT_DOWN, RIGHT_UP   # noqa: E402

NODE = os.environ.get("TN_NODE") or shutil.which("node") or "/Users/Metatron/X-Code/RunTime/NodeJS/versions/node-v22.23.5-darwin-x64/bin/node"
ESC = {"actions": [{"type": "key", "id": "keys", "actions": [{"type": "keyDown", "value": ""}, {"type": "keyUp", "value": ""}]}]}


def center(s, node, zoom):
    for _ in range(20):
        k = s.js("return __perf.view().k")
        if abs(k / zoom - 1) < .004: break
        s.js("__perf.wheel(800, 480, arguments[0]); return 1", max(-120, min(120, math.log2(k / zoom) / .002)))
        time.sleep(.06)
    time.sleep(.5)
    for _ in range(12):
        at = s.js("return __perf.node(arguments[0])", node)
        dx, dy = (max(-380, min(380, v)) for v in (760 - at["x"], 520 - at["y"]))
        if abs(dx) < 3 and abs(dy) < 3: break
        s.pointer([move(760 - dx / 2, 520 - dy / 2, 0), RIGHT_DOWN, pause(60), move(760, 520, 60), move(760 + dx / 2, 520 + dy / 2, 60), pause(60), RIGHT_UP])
        time.sleep(.3)
    s.pointer([move(20, 500, 0)]); time.sleep(.6)


def raise_window(s):
    """A vezérelt ablak előre (ha a felhasználónak is van nyitott Safari-ablaka, az `open -a Safari` azt hozná előre, és a
    vezérelt ablak nem kapná az egéreseményeket): a címe alapján, a Rendszereseményekkel."""
    title = s.js("return document.title")
    for _ in range(4):
        if s.js("return document.hasFocus()"): return True
        subprocess.run(["osascript", "-e", 'tell application "Safari" to activate', "-e",
                        'tell application "System Events" to tell process "Safari" to perform action "AXRaise" of (first window whose name is "%s")' % title.replace('"', '')],
                       capture_output=True, timeout=20)
        time.sleep(1)
    print("FIGYELEM: a vezérelt Safari-ablak nincs fókuszban.", flush=True)
    return False


def main():
    shots, only = sys.argv[1], re.compile(sys.argv[2] if len(sys.argv) > 2 else ".")
    zoom = float(os.environ.get("TN_ZOOM", "1"))
    os.makedirs(shots, exist_ok=True)
    probes = "".join(open(os.path.join(HERE, name), encoding="utf8").read() + ";" for name in ("table-probe.js",))
    s, results = Safari(), []
    try:
        s.call("POST", "/window/rect", {"x": 20, "y": 30, "width": 1600, "height": 1060})
        for sheet in os.environ.get("TN_SHEETS", "tablak").split(","):
            s.open(editor_url(os.environ.get("TN_BASE", "http://localhost:8888"), "test/tablazat-nezet/" + sheet))
            raise_window(s)
            s.js(probes + " return 1")
            ids = [i for i in s.js("return [...new Set([...document.querySelectorAll('.editor-canvas [data-node]')].map(e => e.dataset.node))]") if only.search(i)]
            for node in ids:
                center(s, node, zoom)
                states = {}

                def shot(name):
                    with open(os.path.join(shots, "%s-%s.png" % (node, name)), "wb") as f: f.write(base64.b64decode(s.call("GET", "/screenshot")))
                    states[name] = s.js("return __table.state(arguments[0])", node)
                away = [move(20, 500, 0)]
                for attempt in range(3):
                    if attempt: raise_window(s); time.sleep(.5)
                    states.clear()
                    shot("1-passziv")
                    full = s.js("return __perf.node(arguments[0])", node)
                    # Kattintás a doboz bal felső cellájába (a második sor második cellája, ha van).
                    x, y = full["x"] - full["w"] / 2 + 100, max(full["top"], 160) + 36   # a képernyőnél magasabb dobozban a látható részen
                    s.pointer([move(x, y, 0), DOWN, pause(40), UP] + away); time.sleep(1.2)
                    shot("2-kijelolt")
                    s.js("const [x, y] = arguments; document.elementFromPoint(x, y).dispatchEvent(new MouseEvent('dblclick', {bubbles: true, clientX: x, clientY: y, detail: 2})); return 1", x, y)
                    time.sleep(1.0)
                    shot("3-szerkesztett")
                    s.call("POST", "/actions", ESC); time.sleep(.5)
                    shot("3b-cella-zarva")
                    s.call("POST", "/actions", ESC); time.sleep(.8)
                    shot("3c-szerkesztes-utan")
                    s.pointer([move(full["x"] - full["w"] / 2 - 80, max(110, full["top"] - 80), 0), DOWN, pause(40), UP] + away); time.sleep(1.4)
                    shot("4-ujra-passziv")
                    if states["2-kijelolt"]["selected"] and states["3-szerkesztett"]["editing"]: break
                results.append({"id": node, "inner": s.js("return innerWidth"), "states": states})
                print(node, "kész", flush=True)
    finally: s.close()
    with open(os.path.join(shots, "meres.json"), "w", encoding="utf8") as f: json.dump(results, f, ensure_ascii=False, indent=1)
    sys.exit(subprocess.run([NODE, os.path.join(HERE, "table-judge.mjs"), shots]).returncode)


if __name__ == "__main__": main()
