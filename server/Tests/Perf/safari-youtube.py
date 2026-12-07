#!/usr/bin/env python3
"""YouTube-doboz Safariban (WebDriver, valódi egéresemények), 2026-12-07. Működési ellenőrzés, nem mérés.

1. A lejátszó (HTML-réteg, editor.js videoLayer) a doboz helyén áll lejátszáskor, pásztázás és nagyítás után is
   (korábban a foreignObject-beli iframe-et a Safari rossz helyre rajzolta: a videó kikerült a dobozból).
2. Közös lejátszás: egy Chrome-résztvevő (CDP) elindítja a másik videót; a Safari megnyitja a lejátszót némítva
   (`mute=1`, a Safari hanggal nem indít mozdulat nélkül), és a „Hang bekapcsolása” gomb látszik.

Előfeltétel: szerver tesztmódban a 8888-on, Safariban engedélyezett távoli automatizálás, internet (YouTube).
    python3 -u Tests/Perf/safari-youtube.py [KÉPEK MAPPÁJA]
"""
import base64, json, os, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, move, DOWN, UP, RIGHT_DOWN, RIGHT_UP, pause, editor_url, tap   # noqa: E402

BASE = os.environ.get("TN_BASE", "http://localhost:8888")
SHOTS = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "..", ".build", "safari-youtube")
os.makedirs(SHOTS, exist_ok=True)
NODE = os.path.join(os.path.expanduser("~"), "X-Code", "RunTime", "NodeJS", "current", "bin", "node")
failed = []

def check(name, ok, detail=""):
    print(("  ✔ " if ok else "  ✘ ") + name + (" – " + str(detail) if detail != "" else ""), flush=True)
    if not ok: failed.append(name)

RECTS = """const id = arguments[0], n = __perf.node(id), f = document.querySelector('.video-frame[data-video="' + id + '"]');
  const b = f && f.getBoundingClientRect();
  return {box: n && [n.x - n.w / 2, n.y - n.h / 2, n.w, n.h].map(Math.round), frame: b && [b.left, b.top, b.width, b.height].map(Math.round),
    src: f && f.querySelector('iframe').getAttribute('src'), unmute: !!(f && f.querySelector('.video-unmute'))}"""
PLAY = """const b = document.querySelector('[data-node="' + arguments[0] + '"] .video-play'); if (!b) return null;
  const n = __perf.node(arguments[0]); return {x: n.x, y: n.y}"""

def same(r):
    return bool(r["box"] and r["frame"]) and all(abs(a - b) <= 3 for a, b in zip(r["box"], r["frame"]))

# A Chrome-résztvevő: megnyitja a lapot, és elindítja a `yt1` videót (a lejátszás gomb a doboz közepén).
REMOTE = r"""
import {launch, sleep, input, openEditor, focusNode} from "%s/chrome.mjs";
const c = await launch({width: 1300, height: 850}); const io = input(c);
try {
  await openEditor(c, "test/youtube", "", 3500);
  await io.click(5, 400); await sleep(200);
  const at = await focusNode(c, io, "yt1", 1);
  await io.click(at.x, at.y); await sleep(9000);
} finally { await c.close(); }
""" % HERE

def main():
    s = Safari()
    try:
        s.open(editor_url(BASE, "test/youtube"))
        shot = lambda name: open(os.path.join(SHOTS, name + ".png"), "wb").write(base64.b64decode(s.call("GET", "/screenshot")))
        print("== 1. Saját lejátszás: a lejátszó a doboz helyén", flush=True)
        at = s.js(PLAY, "yt2")
        check("a yt2 doboz lejátszás gombja látszik", bool(at), at)
        if at:
            s.pointer(tap(at["x"], at["y"])); time.sleep(3)
            r = s.js(RECTS, "yt2"); shot("1-lejatszas")
            check("lejátszáskor a lejátszó a doboz helyén", same(r), r)
            s.pointer([move(300, 700, 0), RIGHT_DOWN, pause(80), move(380, 640), move(460, 600), pause(60), RIGHT_UP]); time.sleep(1)
            r = s.js(RECTS, "yt2"); shot("2-pasztazas")
            check("pásztázás után is a doboz helyén", same(r), r)
            s.call("POST", "/actions", {"actions": [{"type": "wheel", "id": "wheel", "actions": [
                {"type": "scroll", "x": 700, "y": 400, "deltaX": 0, "deltaY": -240, "duration": 200}]}]}); time.sleep(1.2)
            r = s.js(RECTS, "yt2"); shot("3-nagyitas")
            check("nagyítás után is a doboz helyén", same(r), r)
            s.js("document.querySelector('.video-close')?.dispatchEvent(new MouseEvent('click', {bubbles: true})); return 1"); time.sleep(1)
        print("== 2. Közös lejátszás: a Chrome indít, a Safari némítva nyitja meg", flush=True)
        script = os.path.join(SHOTS, "remote.mjs")
        open(script, "w").write(REMOTE)
        chrome = subprocess.Popen([NODE, script])
        r = None
        for _ in range(30):
            time.sleep(1)
            r = s.js(RECTS, "yt1")
            if r["frame"]: break
        time.sleep(2); shot("4-tavoli")
        check("a Safari megnyitotta a lejátszót", bool(r and r["frame"]), r)
        check("némítva indul (mute=1), a „Hang bekapcsolása” gomb látszik", bool(r and r["src"] and "mute=1" in r["src"] and r["unmute"]), r and r["src"])
        chrome.wait(timeout=60)
    finally:
        s.close()
    print("\nEredmény: " + ("MEGFELELT" if not failed else "NEM FELELT MEG: " + ", ".join(failed)), flush=True)
    sys.exit(1 if failed else 0)

main()
