#!/usr/bin/env python3
"""Élő .web oldal jobb klikkje Safariban (WebDriver), 2026-12-07: a hídon át érkező helyi menü után a szerkesztő
dokumentuma visszakapja a fókuszt (`document.hasFocus()`), így a billentyűk (Delete, Ctrl+Z, Esc) a szerkesztőhöz mennek.
A WebDriver nem küld `contextmenu` eseményt: az oldalon belül szintetikus esemény indítja a hidat (web-bridge.js).

Előfeltétel: szerver tesztmódban a 8888-on, `web-live` próbalap, Safariban engedélyezett távoli automatizálás.
    python3 -u Tests/Perf/safari-web-context.py
"""
import json, os, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, move, DOWN, UP, pause, editor_url   # noqa: E402

BASE = os.environ.get("TN_BASE", "http://localhost:8888")
WEBS = """return [...new Set([...document.querySelectorAll('[data-node]')].map(e => e.dataset.node))].map(id => __perf.node(id)).filter(n => n && n.type === 'preview')"""
failed = []

def check(name, ok, detail=""):
    print(("  ✔ " if ok else "  ✘ ") + name + (" – " + str(detail) if detail != "" else ""), flush=True)
    if not ok: failed.append(name)

def main():
    s = Safari()
    try:
        s.open(editor_url(BASE, "test/web-live/web-live"))
        for _ in range(30):
            if s.js("return document.querySelectorAll('.web-live.ready').length") > 0: break
            time.sleep(1)
        web = s.js(WEBS)[0]
        x, y = web["x"] - web["w"] / 2 + 30, web["y"] - web["h"] / 2 + 30
        s.pointer([move(x, y, 0), DOWN, pause(40), UP]); time.sleep(1.5)
        s.pointer([move(x, y, 0), DOWN, pause(40), UP]); time.sleep(1.5)
        frame = s.call("POST", "/element", {"using": "css selector", "value": '.web-live[data-live="%s"] iframe' % web["id"]})
        s.call("POST", "/frame", {"id": frame})
        s.js("window.focus(); document.body.focus(); window.dispatchEvent(new MouseEvent('contextmenu', {bubbles: true, cancelable: true, clientX: 40, clientY: 40})); return 1")
        s.call("POST", "/frame", {"id": None})
        time.sleep(1)
        state = s.js("return {focus: document.hasFocus(), active: document.activeElement && (document.activeElement.className.baseVal ?? document.activeElement.className), menu: !!document.querySelector('.context-menu, .quick-tools, [role=menu]')}")
        check("a helyi menü megnyílt", state["menu"], state)
        check("a szerkesztő dokumentuma fókuszban (a billentyűk a szerkesztőhöz mennek)", state["focus"] and "web-live" not in str(state["active"]), state)
    finally:
        s.close()
    print("\nEredmény: " + ("MEGFELELT" if not failed else "NEM FELELT MEG: " + ", ".join(failed)), flush=True)
    sys.exit(1 if failed else 0)

main()
