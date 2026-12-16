#!/usr/bin/env python3
"""Élő .web doboz Safariban: az elmaradt mérések (PERF.md „Élő weboldal használata után akadó vászon”). Előtte szólni kell.
    TN_FRONT=1 python3 -u Tests/Perf/safari-web-more.py hasznalat   kattintgatás az oldalban, majd nagyítás, kicsinyítés, pásztázás
    TN_FRONT=1 python3 -u Tests/Perf/safari-web-more.py ketten      ugyanaz, közben egy Chrome-résztvevő az oldalban kattintgat
    TN_FRONT=1 python3 -u Tests/Perf/safari-web-more.py sok         12 élő oldal: a Safari lapfolyamatainak memóriája, nagyítás
A „sok” lapja (`test/flexpont/sok-elo`) a `kep-nelkul` két web dobozának 6-6 másolata, futáskor készül.
"""
import copy, json, os, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, editor_url, move, DOWN, UP, pause   # noqa: E402

FOLDER = os.path.join(HERE, "..", "..", "..", "projects", "test", "flexpont")
NODE = os.path.expanduser("~/X-Code/RunTime/NodeJS/current/bin/node")
BOX = "const b = document.querySelector('.web-live[data-live]').getBoundingClientRect(); return [b.left + b.width / 2, b.top + b.height / 2]"

def memory():
    """A futó Safari-lapfolyamatok memóriája összesen (MB, RSS) – más nyitott lapoké is, ezért a különbség számít."""
    rows = subprocess.run(["ps", "-axo", "rss=,comm="], capture_output=True, text=True).stdout.splitlines()
    return sum(int(r.split(None, 1)[0]) for r in rows if "WebKit.WebContent" in r) // 1024

def many():
    sheet = json.load(open(os.path.join(FOLDER, "kep-nelkul.thnode"), encoding="utf-8"))
    webs = [n for n in sheet["nodes"] if n["type"] == "preview"]
    sheet["nodes"], sheet["edges"] = [], []
    for row in range(3):
        for column in range(4):
            node = copy.deepcopy(webs[(row + column) % len(webs)])
            node["id"] = "sok-%d-%d" % (row, column); node["pos"] = {"x": column * 1400, "y": row * 1300}
            sheet["nodes"].append(node)
    json.dump(sheet, open(os.path.join(FOLDER, "sok-elo.thnode"), "w", encoding="utf-8"), ensure_ascii=False)
    return "test/flexpont/sok-elo", 12

def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "hasznalat"
    sheet, wanted = many() if mode == "sok" else ("test/flexpont/kezelo_felulet", 2)
    other = None
    s = Safari()
    try:
        s.call("POST", "/window/rect", {"x": 20, "y": 30, "width": 1800, "height": 1100}); time.sleep(2)
        before = memory()
        s.open(editor_url(os.environ.get("TN_BASE", "http://localhost:8888"), sheet))
        for _ in range(120):
            ready = s.js("return document.querySelectorAll('.web-live.ready').length")
            if ready >= wanted: break
            time.sleep(.5)
        time.sleep(8)
        print("%s  %s  betöltve %d  memória %d → %d MB" % (mode, sheet, ready, before, memory()), flush=True)
        if mode == "ketten":
            other = subprocess.Popen([NODE, os.path.join(HERE, "remote-web-use.mjs"), sheet, "40"], stdout=subprocess.PIPE, text=True)
            print("  másik résztvevő:", other.stdout.readline().strip(), flush=True)
        x, y = s.js(BOX)
        s.js("window.__t = []; (function tick(t) { __t.push(t); requestAnimationFrame(tick); })(performance.now()); return 1")
        wheel = lambda d: s.js("let left = 14; const [x, y, d] = arguments; (function step() { __perf.wheel(x, y, d); if (--left) setTimeout(step, 30); })(); return 1", x, y, d)
        clicks = lambda: s.pointer([move(x, y, 60)] + [DOWN, pause(40), UP, pause(250)] * 8)
        pan = lambda: s.pointer([move(400, 1000, 60), DOWN] + [move(400 + 40 * i, 1000 - 20 * i, 60) for i in range(1, 16)] + [UP])
        steps = [("nyugalom", lambda: None), ("kattintgatás", clicks), ("kicsinyítés", lambda: wheel(120)), ("nagyítás", lambda: wheel(-120)), ("pásztázás", pan)]
        for name, run in steps:
            if mode == "sok" and name == "kattintgatás": continue
            start = s.js("return performance.now()"); run(); time.sleep(4)
            gaps = s.js("const t = __t, at = arguments[0], g = []; for (let i = 1; i < t.length; i++) if (t[i] > at) g.push(t[i] - t[i - 1]); g.push(performance.now() - t[t.length - 1]); return g", start)
            total = sum(gaps)
            print("  %-13s fps %5.1f  leghosszabb %5d ms  akadás %5d ms  50+ %3d  fókusz %s" % (name, 1000 * len(gaps) / total, max(gaps), sum(max(0, g - 17) for g in gaps), sum(g > 50 for g in gaps), s.js("return document.hasFocus()")), flush=True)
        print("  memória a végén %d MB" % memory(), flush=True)
    finally:
        s.close()
        if other:
            try: other.wait(timeout=60)
            except subprocess.TimeoutExpired: other.terminate()   # a szkript a leállításkor a Chrome-ját is bezárja

if __name__ == "__main__": main()
