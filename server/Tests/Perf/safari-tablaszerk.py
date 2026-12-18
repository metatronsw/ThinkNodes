#!/usr/bin/env python3
"""Táblázat szerkesztése gépeléssel Safariban: a szerkesztes lap táblázataiba szöveget, számot és képletet ír, minden
beírás után méri a dobozt és a rácsot (table-probe.js), a végén a szerkesztőt bezárja, és az újra nyugalmi képhez veti
a szerkesztés utáni és az újra megnyitott szerkesztő képét (table-judge.mjs: a sorok helye, a hézagok, a fejlécsávok és a
képek). Tesztmódú szerver kell.

    python3 Tests/Perf/make-tablazat.py
    python3 -u Tests/Perf/safari-tablaszerk.py KÉPEK_MAPPÁJA [doboz-szűrő, pl. ^e-ures]
"""
import base64, importlib.util, json, os, re, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, editor_url, move, pause, DOWN, UP   # noqa: E402

spec = importlib.util.spec_from_file_location("safari_tablazat", os.path.join(HERE, "safari-tablazat.py"))
views = importlib.util.module_from_spec(spec); spec.loader.exec_module(views)
center, raise_window, ESC, NODE = views.center, views.raise_window, views.ESC, views.NODE

ENTER, DOWN_KEY = "", ""
# Beírások a kattintott cellától lefelé: szöveg, egész és tört szám, ékezetes és túl hosszú szöveg, képletek.
ENTRIES = ["Szoveg", "12345", "-3,5", "Hosszu szoveg, ami nem fer el a cellaban", "=B2*2", "=SUM(B2:B3)", "árvíztűrő", "1e6"]


def keys(s, values, gap=40):
    acts = []
    for v in values: acts += [{"type": "keyDown", "value": v}, {"type": "keyUp", "value": v}, {"type": "pause", "duration": gap}]
    s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": acts}]})


def main():
    shots, only = sys.argv[1], re.compile(sys.argv[2] if len(sys.argv) > 2 else ".")
    os.makedirs(shots, exist_ok=True)
    probes = open(os.path.join(HERE, "table-probe.js"), encoding="utf8").read() + ";"
    s, results = Safari(), []
    try:
        s.call("POST", "/window/rect", {"x": 20, "y": 30, "width": 1600, "height": 1060})
        s.open(editor_url(os.environ.get("TN_BASE", "http://localhost:8888"), "test/tablazat-nezet/szerkesztes"))
        raise_window(s)
        s.js(probes + " return 1")
        ids = [i for i in s.js("return [...new Set([...document.querySelectorAll('.editor-canvas [data-node]')].map(e => e.dataset.node))]") if only.search(i)]
        for node in ids:
            center(s, node, 1)
            states = {}

            def shot(name, image=True):
                if image:
                    with open(os.path.join(shots, "%s-%s.png" % (node, name)), "wb") as f: f.write(base64.b64decode(s.call("GET", "/screenshot")))
                states[name] = s.js("return __table.state(arguments[0])", node)
            away = [move(20, 500, 0)]
            raise_window(s)
            shot("1-passziv")
            full = s.js("return __perf.node(arguments[0])", node)
            x, y = full["x"] - full["w"] / 2 + 100, full["top"] + 36
            s.pointer([move(x, y, 0), DOWN, pause(40), UP] + away); time.sleep(1.2)
            s.js("const [x, y] = arguments; document.elementFromPoint(x, y).dispatchEvent(new MouseEvent('dblclick', {bubbles: true, clientX: x, clientY: y, detail: 2})); return 1", x, y)
            time.sleep(1.0)
            s.call("POST", "/actions", ESC); time.sleep(.4)
            shot("2-szerkeszto", image=False)
            if not states["2-szerkeszto"]["editing"]: print(node, "nem nyílt meg a szerkesztő", flush=True)
            # Csak a meglévő sorokba (a kattintott 2. sortól lefelé): az utolsó sor alatti lefelé nyíl új sort nyit.
            entries = ENTRIES[:max(1, len(states["2-szerkeszto"].get("rows") or [0, 0]) - 1)]
            for n, text in enumerate(entries):
                keys(s, list(text) + [ENTER]); time.sleep(.35)
                shot("g%d" % (n + 1), image=False)
                if n + 1 < len(entries): keys(s, [DOWN_KEY]); time.sleep(.15)
            shot("3-gepelt")
            s.call("POST", "/actions", ESC); time.sleep(.8)
            shot("3c-szerkesztes-utan")
            s.pointer([move(full["x"] - full["w"] / 2 - 80, max(110, full["top"] - 80), 0), DOWN, pause(40), UP] + away); time.sleep(2.0)
            shot("4-ujra-passziv")
            # Újra megnyitva: a szerkesztő a mentett tartalommal ugyanúgy néz ki.
            s.pointer([move(x, y, 0), DOWN, pause(40), UP] + away); time.sleep(1.2)
            s.js("const [x, y] = arguments; document.elementFromPoint(x, y).dispatchEvent(new MouseEvent('dblclick', {bubbles: true, clientX: x, clientY: y, detail: 2})); return 1", x, y)
            time.sleep(1.0)
            s.call("POST", "/actions", ESC); time.sleep(.4)
            shot("5-ujra-szerkeszto")
            s.call("POST", "/actions", ESC); time.sleep(.5)
            s.pointer([move(full["x"] - full["w"] / 2 - 80, max(110, full["top"] - 80), 0), DOWN, pause(40), UP] + away); time.sleep(1.0)
            results.append({"id": node, "inner": s.js("return innerWidth"), "states": states, "prefer": ["4-ujra-passziv"]})
            print(node, "kész", flush=True)
    finally: s.close()
    with open(os.path.join(shots, "meres.json"), "w", encoding="utf8") as f: json.dump(results, f, ensure_ascii=False, indent=1)
    sys.exit(subprocess.run([NODE, os.path.join(HERE, "table-judge.mjs"), shots]).returncode)


if __name__ == "__main__": main()
