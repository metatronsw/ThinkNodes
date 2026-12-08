#!/usr/bin/env python3
"""Safari, p1000 teljes nézet (H): doboz és csomópont húzása – fps, lenyomás / felengedés → képkocka, és hogy maradt-e
`will-change` az elengedés után. Használat (release szerver tesztmódban a mérő-adatmappával):
    python3 Tests/Perf/safari-full-drag.py ['tnPerf={"liftLayer":true}']
PERF.md „Safari: a húzott elem rétege a nézettől függ”."""
import os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import perf
q = sys.argv[1] if len(sys.argv) > 1 else ""
s = perf.Safari()
try:
    s.open(perf.editor_url("http://localhost:8888", "p1000", q))
    s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": [{"type": "keyDown", "value": ""}, {"type": "keyUp", "value": ""}, {"type": "keyDown", "value": "h"}, {"type": "keyUp", "value": "h"}]}]})
    time.sleep(2)
    print("visible", s.js("return [...document.querySelectorAll('svg.node-layer')].filter(e => e.style.contentVisibility !== 'hidden' && !e.hasAttribute('data-offscreen')).length"))
    for kind in ["box", "junction"]:
        for run in range(2):
            nodes = s.js("return __perf.nodes(arguments[0], 6)", kind)
            n = nodes[2 + run]
            s.js("window.__lat = __perf.latencies(['pointerdown', 'pointerup']); return 1")
            fr = perf.recorded(s, lambda: perf.drag(s, [(n["x"], n["y"]), (n["x"] + 120, n["y"] + 80), (n["x"], n["y"])], 30))
            lat = s.js("return window.__lat.stop()")
            print(kind, "fps", fr.get("fps"), "p95", fr.get("p95"), "max", fr.get("max"), "lat", lat, "lifted", s.js("return document.querySelectorAll('[style*=\"will-change\"]').length"))
finally:
    s.close()
