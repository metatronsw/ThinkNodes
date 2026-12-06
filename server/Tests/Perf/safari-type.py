#!/usr/bin/env python3
"""Gépelés Safariban (WebDriver, valódi billentyűesemények) egy doboz szövegében vagy egy fájldobozban: a leütéstől a
következő képkockáig eltelt idő és a képkockaidők. A beírt szöveg a végén a szerkesztő saját visszavonásával (Cmd+Z)
kikerül; a `restored` mutatja, hogy a szerkesztő szövege az eredeti lett-e.
Használat: python3 Tests/Perf/safari-type.py LAP DOBOZ [--base URL]
  pl. python3 Tests/Perf/safari-type.py test/gepeles/markdown hosszu
"""
import json, sys, time
from perf import Safari, editor_url, focus_on, move, pause, recorded, DOWN, UP

TEXT = "a gyors barna roka atugorja a lusta kutyat "
META = ""

def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    base = sys.argv[sys.argv.index("--base") + 1] if "--base" in sys.argv else "http://localhost:8888"
    sheet, node = args[0], args[1]
    s = Safari()
    out = {}
    try:
        s.open(editor_url(base, sheet))
        selector = '[data-node="%s"]' % node
        if not s.js("return !!document.querySelector(arguments[0])", selector): print("nincs doboz:", node); return
        focus_on(s, selector, 640)
        b = s.js("const b = document.querySelector(arguments[0]).getBoundingClientRect(), a = document.querySelector('.canvas-area').getBoundingClientRect();"
                 "const top = Math.max(b.top, a.top + 80), bottom = Math.min(b.bottom, a.bottom - 80); return {x: b.left + b.width / 2, y: (top + bottom) / 2}", selector)
        # A Safari WebDriver nem küld `dblclick` eseményt: egy valódi kattintás kijelöl, a dupla kattintás szkriptből megy.
        s.pointer([move(b["x"], b["y"], 0), DOWN, pause(30), UP])
        time.sleep(.8)
        s.js("const [x, y] = arguments; document.elementFromPoint(x, y).dispatchEvent(new MouseEvent('dblclick', {bubbles: true, clientX: x, clientY: y, detail: 2})); return 1", b["x"], b["y"])
        time.sleep(1.5)
        if not s.js("return !!document.activeElement?.matches('[contenteditable]')"): print("HIBA: a szerkesztő nem nyílt meg"); return
        original = s.js("return document.activeElement.textContent")
        s.js("window.__lat = __perf.latencies(['keydown']); return 1")
        acts = []
        for ch in TEXT: acts += [{"type": "keyDown", "value": ch}, {"type": "keyUp", "value": ch}, {"type": "pause", "duration": 60}]
        frames = recorded(s, lambda: s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": acts}]}))
        lat = s.js("return __perf.stats(window.__lat.stop())")
        out.update({"fps": frames.get("fps"), "p95": frames.get("p95"), "max": frames.get("max"), "over50": frames.get("over50"),
                    "latency": lat.get("p50"), "latencyMax": lat.get("max"), "typed": TEXT.strip() in s.js("return document.activeElement.textContent")})
        for _ in range(80):
            if s.js("return document.activeElement.textContent") == original: break
            s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": [
                {"type": "keyDown", "value": META}, {"type": "keyDown", "value": "z"}, {"type": "keyUp", "value": "z"}, {"type": "keyUp", "value": META}]}]})
            time.sleep(.08)
        out["restored"] = s.js("return document.activeElement.textContent") == original
        s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": [{"type": "keyDown", "value": ""}, {"type": "keyUp", "value": ""}]}]})
        time.sleep(1)
        for k, v in out.items(): print(k.ljust(14), v, flush=True)
    finally:
        s.close()

if __name__ == "__main__":
    main()
