#!/usr/bin/env python3
"""Élő .web doboz Safariban: az elmaradt mérések (PERF.md „Élő weboldal használata után akadó vászon”). Előtte szólni kell.
    TN_FRONT=1 python3 -u Tests/Perf/safari-web-more.py hasznalat   kattintgatás az oldalban, majd nagyítás, kicsinyítés, pásztázás
    TN_FRONT=1 python3 -u Tests/Perf/safari-web-more.py ketten      ugyanaz, közben egy Chrome-résztvevő az oldalban kattintgat
    TN_FRONT=1 python3 -u Tests/Perf/safari-web-more.py jobb        jobb kattintás (helyi menü) a vásznon, dobozon, élő és interaktív oldalon
    TN_FRONT=1 python3 -u Tests/Perf/safari-web-more.py sok         12 élő oldal: a Safari lapfolyamatainak memóriája, nagyítás
A „sok” lapja (`test/flexpont/sok-elo`) a `kep-nelkul` két web dobozának 6-6 másolata, futáskor készül.
"""
import copy, json, os, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, editor_url, move, DOWN, UP, RIGHT_DOWN, RIGHT_UP, pause   # noqa: E402

FOLDER = os.path.join(HERE, "..", "..", "..", "projects", "test", "flexpont")
NODE = os.path.expanduser("~/X-Code/RunTime/NodeJS/current/bin/node")
BOX = "const b = document.querySelector('.web-live[data-live]').getBoundingClientRect(); return [b.left + b.width / 2, b.top + b.height / 2]"

STATE = "const t = document.querySelector('.canvas-area').__zoom, e = document.querySelector('.web-live[data-live]'); return [t.k, t.x, t.y, e.classList.contains('active') ? 'interaktív' : 'nem interaktív']"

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
    options = sys.argv[2] if len(sys.argv) > 2 else None   # tnPerf JSON, pl. '{"webPan":"none"}'
    sheet, wanted = many() if mode == "sok" else ("test/flexpont/kezelo_felulet", 2)
    other = None
    s = Safari()
    try:
        s.call("POST", "/window/rect", {"x": 20, "y": 30, "width": 1800, "height": 1100}); time.sleep(2)
        before = memory()
        s.open(editor_url(os.environ.get("TN_BASE", "http://localhost:8888"), sheet), options)
        for _ in range(120):
            ready = s.js("return document.querySelectorAll('.web-live.ready').length")
            if ready >= wanted: break
            time.sleep(.5)
        time.sleep(40 if mode == "sok" else 8)   # sok: a 12 új doboz bélyegképe is elkészül a mérés előtt
        print("%s  %s  " % (mode, options or "(alap)") + "%s  betöltve %d  memória %d → %d MB" % (sheet, ready, before, memory()), flush=True)
        if mode == "ketten":
            other = subprocess.Popen([NODE, os.path.join(HERE, "remote-web-use.mjs"), sheet, "75"], stdout=subprocess.PIPE, text=True)
            print("  másik résztvevő:", other.stdout.readline().strip(), flush=True)
        x, y = s.js(BOX)
        s.js("window.__t = []; (function tick(t) { __t.push(t); requestAnimationFrame(tick); })(performance.now()); return 1")
        # Kijelölt weboldal fölött a sima görgő az oldalé: ott csippentés (ctrl) nagyít; pásztázni a jobb gomb pásztáz.
        wheel = lambda d, pinch: s.js("let left = 28; const [x, y, d, c] = arguments; (function step() { __perf.wheel(x, y, d, c); if (--left) setTimeout(step, 30); })(); return 1", x, y, d, pinch)
        clicks = lambda: s.pointer([move(x, y, 60)] + [DOWN, pause(40), UP, pause(250)] * 8)
        def pan():
            for _ in range(2): s.pointer([move(400, 860, 60), RIGHT_DOWN] + [move(400 + 40 * i, 860 - 20 * i, 60) for i in range(1, 16)] + [move(400 + 40 * i, 860 - 20 * i, 60) for i in range(14, 0, -1)] + [move(440, 850, 60), RIGHT_UP])
        rest, off = (lambda: None), (lambda: s.pointer([move(400, 880, 60), DOWN, UP]))
        steps = [("nyugalom", rest, False)]
        if mode != "sok": steps += [("kattintgatás", clicks, False), ("csippentés be", lambda: wheel(-5, True), True), ("csippentés ki", lambda: wheel(5, True), True), ("pásztázás", pan, True), ("kattintgatás", clicks, False), ("megszüntetés", off, False)]
        if mode == "jobb":
            # A menü ideje: a lenyomástól a helyi menü (vagy gyors eszközök) megjelenéséig, képkockánként figyelve.
            bx, by = s.js("const webs = new Set([...document.querySelectorAll('.web-live[data-live]')].map(e => e.dataset.live)); const b = [...document.querySelectorAll('[data-node]')].filter(e => !webs.has(e.dataset.node)).map(e => e.getBoundingClientRect()).find(b => b.width > 25 && b.height > 8 && b.top > 150 && b.bottom < 850 && b.left > 250 && b.right < 1100); return [b.left + b.width / 2, b.top + b.height / 2]")
            right = lambda px, py: (lambda: s.pointer([move(px, py, 60), RIGHT_DOWN, pause(60), RIGHT_UP]))
            close = lambda: s.pointer([move(400, 880, 60), DOWN, UP])
            one = lambda: s.pointer([move(x, y, 60), DOWN, pause(40), UP])
            steps = [("nyugalom", rest, False)]
            for _ in range(2): steps += [("vászon jobb", right(400, 880), False), ("bezárás", close, False), ("doboz jobb", right(bx, by), False), ("bezárás", close, False),
                                         ("élő jobb", right(x, y), False), ("bezárás", close, False), ("kattintás", one, False), ("interakt. jobb", right(x, y), False), ("bezárás", close, False)]
        else: steps += [("görgő be", lambda: wheel(-60, False), True), ("görgő ki", lambda: wheel(60, False), True)]
        if mode == "sok": steps += [("pásztázás", pan, True)]
        for name, run, moves in steps:
            # Fókusz nélküli (hátul lévő) ablakban a Safari máshogy ütemez: a mérés ablaka minden szakasz előtt elöl van.
            if not s.js("return document.hasFocus()"): subprocess.run(["open", "-a", "Safari"]); time.sleep(1.5)
            old = s.js(STATE); start = s.js("return performance.now()"); run(); time.sleep(4)
            gaps = s.js("const t = __t, at = arguments[0], g = []; for (let i = 1; i < t.length; i++) if (t[i] > at) g.push(t[i] - t[i - 1]); g.push(performance.now() - t[t.length - 1]); return g", start)
            total = sum(gaps)
            print("  %-13s fps %5.1f  leghosszabb %5d ms  akadás %5d ms  50+ %3d  fókusz %s" % (name, 1000 * len(gaps) / total, max(gaps), sum(max(0, g - 17) for g in gaps), sum(g > 50 for g in gaps), s.js("return document.hasFocus()")), flush=True)
            new = s.js(STATE)
            if name.endswith("jobb") and not s.js("return document.querySelectorAll('.context-menu, .quick-tools').length"): print("  ✘ a helyi menü nem nyílt meg", flush=True)
            if moves and new[:3] == old[:3]: print("  ✘ a nézet nem mozdult: a szakasz érvénytelen", flush=True)
            print("                lépték %.2f → %.2f, eltolás %d, %d, %s" % (old[0], new[0], new[1] - old[1], new[2] - old[2], new[3]), flush=True)
        print("  memória a végén %d MB" % memory(), flush=True)
    finally:
        s.close()
        if other:
            try: other.wait(timeout=90)
            except subprocess.TimeoutExpired: other.terminate()   # a szkript a leállításkor a Chrome-ját is bezárja

if __name__ == "__main__": main()
