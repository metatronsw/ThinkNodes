#!/usr/bin/env python3
"""Élő weboldal: nyugalmi megállítás és saját görgetősáv Safariban (a web-live-rest.mjs párja). Nem mérés: működési
ellenőrzés a `web-live` próbalapon, tesztmódú szerverrel; a Safari ablaka legyen látható.
Használat: python3 -u Tests/Perf/safari-web-live-rest.py [KÉPEK MAPPÁJA]
"""
import base64, json, os, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, move, DOWN, UP, pause   # noqa: E402

BASE = os.environ.get("TN_BASE", "http://localhost:8888")
SHOTS = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "../../.build/perf-results/web-live-rest")
os.makedirs(SHOTS, exist_ok=True)
results = []
def note(name, ok, detail=""):
    results.append(ok); print(("  rendben  " if ok else "  HIBA     ") + name + (" – " + str(detail) if detail else ""), flush=True)
def click(s, x, y, count=1):
    actions = [move(x, y, 0)]
    for _ in range(count): actions += [DOWN, pause(40), UP, pause(70)]
    s.pointer(actions); time.sleep(.6)
def shot(s, name):
    with open(os.path.join(SHOTS, "safari-" + name + ".png"), "wb") as out: out.write(base64.b64decode(s.call("GET", "/screenshot")))
def frames(s, name, seconds=1.5):
    a = (s.js("return window.__pages") or {}).get(name, {}).get("frames")
    time.sleep(seconds)
    b = (s.js("return window.__pages") or {}).get(name, {}).get("frames")
    return None if a is None or b is None else round((b - a) / seconds)
BAR = "const e = document.querySelector('.web-live-bars[data-live-bars=\"w-reszponziv\"] ' + arguments[0]); const b = e && e.getBoundingClientRect(); return b ? {x: b.left, y: b.top, w: b.width, h: b.height} : null"

s = Safari()
try:
    s.open(BASE + "/edit/web-live", json.dumps({"renderer": "dom", "webProbe": True}))
    s.js("window.__pages = {}; window.addEventListener('message', e => { if (e.data && e.data.probe) window.__pages[e.data.probe] = e.data; }); return 1")
    time.sleep(4)
    passive = frames(s, "animalt")
    note("passzív élő ablak áll", passive is not None and passive <= 2, f"{passive} képkocka / mp")
    node = s.js("return __perf.node('w-animalt')")
    click(s, node["x"], node["y"])  # egy kattintás: interaktív
    active = frames(s, "animalt")
    note("interaktívan fut", s.js("return __webProbe.active()") == "w-animalt" and (active or 0) > 20, f"{active} képkocka / mp")
    empty = s.js("return __perf.emptyPoint()")
    click(s, empty["x"], empty["y"])
    after = frames(s, "animalt")
    note("kilépés után újra áll", after is not None and after <= 2, f"{after} képkocka / mp")

    target = s.js("return __perf.node('w-reszponziv')")
    click(s, target["x"], target["y"])
    track, thumb = s.js(BAR, ".web-live-sb-y"), s.js(BAR, ".web-live-sb-y .web-live-sb-thumb")
    note("kijelölt dobozon a sáv a jobb szélen", bool(track and thumb), track)
    shot(s, "1-sav")
    if track and thumb:
        gx, gy = thumb["x"] + thumb["w"] / 2, thumb["y"] + thumb["h"] / 2
        s.pointer([move(gx, gy, 0), DOWN, pause(120)] + [move(gx, gy + 8 * i, 16) for i in range(1, 9)] + [pause(60), UP]); time.sleep(.8)
        moved = s.js(BAR, ".web-live-sb-y .web-live-sb-thumb")
        page = (s.js("return window.__pages") or {}).get("reszponziv", {})
        note("a hüvelyk húzása görgeti az oldalt", bool(moved) and moved["y"] > thumb["y"] + 40 and page.get("scroll", 0) > 0,
             f"hüvelyk {round(thumb['y'])} → {round(moved['y']) if moved else None}, oldal görgetése {page.get('scroll')}")
        still = s.js("return __perf.node('w-reszponziv')")
        note("a doboz nem mozdult, kijelölve maradt", abs(still["x"] - target["x"]) < 1 and abs(still["y"] - target["y"]) < 1 and s.js("return __webProbe.selected()") == "w-reszponziv")
        shot(s, "2-gorgetve")
finally:
    s.close()
print(f"{sum(results)} / {len(results)} rendben")
sys.exit(0 if all(results) else 1)
