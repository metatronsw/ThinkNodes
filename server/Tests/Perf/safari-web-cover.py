#!/usr/bin/env python3
"""Élő .web doboz a vászon mozgása közben Safariban (editor.js suspendLive, settleLive): működési ellenőrzés, nem mérés.

Nyugalomban minden léptékben az élő oldal látszik, és egy kattintással interaktív; nagyítás közben az oldal háttérszínével
kitöltött keret áll a helyén (`webCover`); a vászon megállása után visszajön. Az oldal közben nem töltődik újra.

Előfeltétel: futó szerver a 8888-on, `test/flexpont`.
    python3 -u Tests/Perf/safari-web-cover.py [KÉPEK MAPPÁJA]
"""
import base64, os, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, editor_url, move, DOWN, UP   # noqa: E402

BASE = os.environ.get("TN_BASE", "http://localhost:8888")
SHOTS = sys.argv[1] if len(sys.argv) > 1 else None
failed = []
STATE = """const k = document.querySelector('.canvas-area').__zoom.k;
  return {k, sel: document.querySelectorAll('.web-live-select').length, active: document.querySelectorAll('.web-live.active').length, webs: [...document.querySelectorAll('.web-live[data-live]')].map(e => { const b = e.getBoundingClientRect(); return {id: e.dataset.live, ready: e.classList.contains('ready'),
    cover: e.getAttribute('data-zooming'), color: getComputedStyle(e).backgroundColor, shown: getComputedStyle(e).visibility, frame: getComputedStyle(e.querySelector('iframe')).visibility,
    x: b.left + b.width / 2, y: b.top + b.height / 2}; })}"""
ZOOM = "for (let i = 0; i < arguments[3]; i++) __perf.wheel(arguments[0], arguments[1], arguments[2], true); return 1"

def check(name, ok, detail=""):
    print(("  ✔ " if ok else "  ✘ ") + name + ("" if ok else " – " + str(detail)), flush=True)
    if not ok: failed.append(name)

def main():
    s = Safari()
    try:
        s.call("POST", "/window/rect", {"x": 20, "y": 30, "width": 1800, "height": 1100})
        state = lambda: s.js(STATE)
        shot = lambda name: SHOTS and open(os.path.join(SHOTS, name + ".png"), "wb").write(base64.b64decode(s.call("GET", "/screenshot")))
        def until(ok, seconds=15):
            end = time.time() + seconds
            while True:
                st = state()
                if ok(st) or time.time() > end: return st
                time.sleep(.3)
        covers = lambda st: [w["cover"] for w in st["webs"]]
        loaded = lambda st: len(st["webs"]) == 2 and all(w["ready"] for w in st["webs"])
        for sheet in ("test/flexpont/kezelo_felulet", "test/flexpont/kep-nelkul"):
            print("== " + sheet, flush=True)
            s.open(editor_url(BASE, sheet), '{"webProbe":true,"webCover":"color"}')
            loads = lambda: s.js("return Object.values(__webProbe.states()).map(one => one.loads)")
            live = lambda st: covers(st) == [None] * 2 and all(w["frame"] == "visible" for w in st["webs"])
            st = until(loaded, 30); time.sleep(1); st = state(); first = loads()
            check("mindkét oldal betöltött, teljes nézet", loaded(st) and st["k"] < .5, st)
            check("kicsiben, nyugalomban mindkettő élő", live(st), st)
            shot("elo")
            at = (st["webs"][0]["x"], st["webs"][0]["y"])
            for name, delta, steps in (("nagyítás", -120, 12), ("kicsinyítés", 120, 14)):
                s.js(ZOOM, at[0], at[1], delta, steps); time.sleep(.1); st = state()
                check(name + " közben színes keret", covers(st) == [""] * 2 and all(w["frame"] == "hidden" and w["color"] not in ("rgb(255, 255, 255)", "rgba(0, 0, 0, 0)") for w in st["webs"]), st)
                if delta > 0: shot("keret")
                check(name + " után, megállva mindkettő élő", live(until(live)), state())
            st = state()
            s.pointer([move(round(st["webs"][0]["x"]), round(st["webs"][0]["y"]), 100), DOWN, UP])
            st = until(lambda st: st["active"] == 1, 5)
            check("kicsiben egy kattintás interaktívvá teszi", st["k"] < .5 and st["active"] == 1 and live(st), st)
            s.js(ZOOM, at[0], at[1], -120, 3); time.sleep(.1); st = state()
            check("az interaktív is keretre vált nagyítás közben", covers(st) == [""] * 2, st)
            st = until(live)
            check("utána interaktív marad, nála a fókusz", live(st) and st["active"] == 1 and s.js("return document.activeElement.tagName") == "IFRAME", st)
            s.js(ZOOM, at[0], at[1], 120, 14); until(live); time.sleep(.5)
            s.pointer([move(400, 1000, 100), DOWN, UP]); time.sleep(1); st = state()
            check("a kijelölés megszüntetése után is élő", live(st) and st["active"] == 0, st)
            check("az oldalak egyszer töltődtek be", loads() == first, (first, loads()))
    finally: s.close()
    print("HIBA: %d" % len(failed) if failed else "rendben", flush=True)
    return 1 if failed else 0

if __name__ == "__main__": sys.exit(main())
