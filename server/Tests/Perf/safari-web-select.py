#!/usr/bin/env python3
"""Élő .web doboz kijelölése álló vászonnál Safariban: hol akad a lap (a teljes lap nézetében, a legelső élő dobozon).
Szakaszok: nyugalom, 1. kattintás (interaktív), 2. kattintás, kijelölés megszüntetése, majd nagyítás és kicsinyítés a dobozon
(kijelöletlenül és interaktívan), utána megállva – ebben van az élő oldal visszatérése. Mérés: előtte szólni kell.

    TN_FRONT=1 python3 -u Tests/Perf/safari-web-select.py LAP ['tnPerf JSON'] [szakaszonként mp=4]
"""
import os, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, editor_url, move, DOWN, UP   # noqa: E402

BOX = "const b = document.querySelector('.web-live[data-live]').getBoundingClientRect(); return [b.left + b.width / 2, b.top + b.height / 2, document.querySelector('.canvas-area').__zoom.k, document.querySelectorAll('.web-live.ready').length]"
STATE = "const e = document.querySelector('.web-live[data-live]'); return (e.hasAttribute('data-zooming') ? 'takart' : 'élő') + (e.classList.contains('active') ? ', interaktív' : '') + (document.querySelector('.web-live-select') ? ', kijelölt' : '')"

def main():
    sheet, options, seconds = (sys.argv[1:] + [None] * 3)[:3]
    seconds = float(seconds or 4)
    s = Safari()
    try:
        s.call("POST", "/window/rect", {"x": 20, "y": 30, "width": 1800, "height": 1100})
        s.open(editor_url(os.environ.get("TN_BASE", "http://localhost:8888"), sheet), options)
        for _ in range(40):
            if s.js("return document.querySelectorAll('.web-live.ready').length") >= 2: break
            time.sleep(.5)
        time.sleep(3)
        x, y, k, ready = s.js(BOX)
        print("%s  %s  lépték %.2f  betöltve %d" % (sheet, options or "(alap)", k, ready), flush=True)
        s.js("window.__t = []; (function tick(t) { __t.push(t); requestAnimationFrame(tick); })(performance.now()); return 1")
        click = [move(x, y, 60), DOWN, UP]
        for name, actions in (("nyugalom", None), ("1. kattintás", click), ("2. kattintás", [DOWN, UP]), ("megszüntetés", [move(400, 1000, 60), DOWN, UP]),
                              ("nagyítás", -120), ("kicsinyítés", 120), ("kattintás", click), ("nagyítás", -120), ("kicsinyítés", 120)):
            start = s.js("return performance.now()")
            if isinstance(actions, int):
                s.js("let left = 14; const [x, y, d] = arguments; (function step() { __perf.wheel(x, y, d); if (--left) setTimeout(step, 30); })(); return 1", x, y, actions)
            elif actions: s.pointer(actions)
            time.sleep(seconds)
            gaps = s.js("const t = __t, at = arguments[0], g = []; for (let i = 1; i < t.length; i++) if (t[i] > at) g.push(t[i] - t[i - 1]); g.push(performance.now() - t[t.length - 1]); return g", start)
            total = sum(gaps)
            print("  %-13s fps %5.1f  leghosszabb %5d ms  akadás %5d ms  50+ %3d   %s" % (name, 1000 * len(gaps) / total, max(gaps), sum(max(0, g - 17) for g in gaps), sum(g > 50 for g in gaps), s.js(STATE)), flush=True)
    finally: s.close()

if __name__ == "__main__": main()
