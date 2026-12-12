#!/usr/bin/env python3
"""Interaktív (éppen használt) élő .web ablak kicsinyítés közben – Safari (2026-12-11).

A G9 oldal élő dobozát interaktívvá teszi (kijelölés + kattintás), majd görgős kicsinyítés / nagyítás (perf.py zoom_slow,
zoom_fast) a `tnPerf.webZoomActive` kapcsoló nélkül és vele (az interaktív ablak is képre vált). Méri a képkockákat,
és hogy zoom közben rejtve volt-e az ablak, utána interaktív maradt-e, és a fókusz az oldalnál maradt-e.

Előfeltétel: szerver tesztmódban (`run.sh --port:8888 --test`), a lap: `test/webteszt-meres/interaktiv`.
Használat: python3 -u Tests/Perf/safari-web-zoom-active.py [KÖRÖK=2]
"""
import json, os, subprocess, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import perf

BASE, SHEET = "http://localhost:8888", "test/webteszt-meres/interaktiv"
ROUNDS = int(sys.argv[1]) if len(sys.argv) > 1 else 2

def prepare(s):
    # Az élő ablak kész legyen (és a pillanatképe is elkészüljön: anélkül a kezdőoldalon nincs mire váltani).
    for _ in range(80):
        if s.js("return !!document.querySelector('.web-live[data-live=\"web\"] iframe')"): break
        time.sleep(.5)
    # A pillanatkép a lapra kerül (`webSnapshot`); legfeljebb 60 mp-ig várunk rá.
    sheet = os.path.join(perf.HERE, "../../../projects", SHEET + ".thnode")
    for _ in range(60):
        if '"webSnapshot"' in open(sheet, encoding="utf-8").read(): break
        time.sleep(1)
    else: print("FIGYELEM: nincs pillanatkép a lapon", flush=True)
    time.sleep(4)
    s.pointer([perf.pause(20)], [{"type": "keyDown", "value": "h"}, {"type": "keyUp", "value": "h"}])
    time.sleep(1.5)
    box = s.js("return __perf.node('web')")
    # Az első kattintás kijelöl, a második interaktívvá tesz; ha már az első után interaktív, a második az oldalé
    # volna (érintés) – akkor nincs második.
    for _ in range(3):
        if s.js("return !!document.querySelector('.web-live.active')"): break
        s.pointer(perf.tap(box["x"], box["y"]))
        time.sleep(1)
    return s.js("return !!document.querySelector('.web-live.active')")

WATCH = """
  window.__hid = 0;
  const live = document.querySelector('.web-live[data-live="web"]');
  window.__obs?.disconnect();
  window.__obs = new MutationObserver(() => { if (live.hasAttribute('data-zooming')) window.__hid++; });
  window.__obs.observe(live, {attributes: true, attributeFilter: ['data-zooming']});
  return 1"""

def state(s):
    return s.js("""const live = document.querySelector('.web-live[data-live="web"]');
      return {hidden: window.__hid, active: !!document.querySelector('.web-live.active'),
              focus: document.activeElement?.tagName === 'IFRAME' && live.contains(document.activeElement)}""")

def short(r):
    return {k: r.get(k) for k in ("fps", "max", "p95", "over50") if k in r} if isinstance(r, dict) else r

results = []
s = perf.Safari()
try:
    for round_ in range(ROUNDS):
        for variant, options, touch in (("ki", json.dumps({"webZoomActive": False}), False), ("be", None, False), ("be, érintve", None, True)):
            subprocess.run(["open", "-a", "Safari"]); time.sleep(1)
            s.open(perf.editor_url(BASE, SHEET), options)
            active = prepare(s)
            # Érintés: egy billentyű az oldalnak (a fókusz már ott van) – utána a kép már nem biztosan a látott állapot.
            if touch: s.pointer([perf.pause(20)], [{"type": "keyDown", "value": "a"}, {"type": "keyUp", "value": "a"}]); time.sleep(.6)
            s.js(WATCH)
            slow = perf.zoom_slow(s); after_slow = state(s)
            time.sleep(1)
            fast = perf.zoom_fast(s); after_fast = state(s)
            row = {"kör": round_ + 1, "változat": variant, "interaktív előtte": active,
                   "lassú": short(slow), "gyors": short(fast), "utána": after_fast, "lassú után": after_slow}
            results.append(row)
            print(json.dumps(row, ensure_ascii=False), flush=True)
finally:
    s.close()
out = os.path.join(perf.HERE, "../../.build/perf-results")
os.makedirs(out, exist_ok=True)
with open(os.path.join(out, "web-zoom-active.json"), "w", encoding="utf-8") as f: json.dump(results, f, ensure_ascii=False, indent=1)
