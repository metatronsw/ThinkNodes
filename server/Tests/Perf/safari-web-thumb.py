#!/usr/bin/env python3
"""Az élő .web doboz automatikus megosztott képe (a bélyegképhez) Safariban: működési ellenőrzés, nem mérés (editor.js
autoSnapshot). Új (kép nélküli) doboznak és átméretezés után magától készül kép; nagyítás és kijelölés után nem.

A lap a `test/flexpont/kep-nelkul` másolata (`uj-kep`), minden futás elején újraírva. Előfeltétel: szerver tesztmódban a 8888-on.
    python3 -u Tests/Perf/safari-web-thumb.py [KÉPEK MAPPÁJA]
"""
import base64, json, os, re, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, editor_url, move, DOWN, UP, pause   # noqa: E402

BASE = os.environ.get("TN_BASE", "http://localhost:8888")
FOLDER = os.path.join(HERE, "..", "..", "..", "projects", "test", "flexpont")
SHOTS = sys.argv[1] if len(sys.argv) > 1 else None
failed = []
IMAGES = "return Object.fromEntries([...document.querySelectorAll('[data-node] image.node-site-preview')].map(e => [e.closest('[data-node]').dataset.node, e.getAttribute('href') || '']))"

def check(name, ok, detail=""):
    print(("  ✔ " if ok else "  ✘ ") + name + ("" if ok else " – " + str(detail)[:500]), flush=True)
    if not ok: failed.append(name)

def main():
    sheet = json.load(open(os.path.join(FOLDER, "kep-nelkul.thnode"), encoding="utf-8"))
    for node in sheet["nodes"]: node.pop("webSnapshot", None)
    json.dump(sheet, open(os.path.join(FOLDER, "uj-kep.thnode"), "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    s = Safari()
    try:
        s.call("POST", "/window/rect", {"x": 20, "y": 30, "width": 1800, "height": 1100})
        s.open(editor_url(BASE, "test/flexpont/uj-kep"))
        version = lambda href: (re.search(r"/api/web-snapshot/.*[?&]v=([^&]+)", href) or [None, None])[1]
        versions = lambda: {id: version(href) for id, href in s.js(IMAGES).items()}
        def until(ok, seconds):
            end = time.time() + seconds
            while not ok(versions()) and time.time() < end: time.sleep(1)
            return versions()
        began = time.time()
        first = until(lambda v: len(v) == 2 and all(v.values()), 60)
        check("mindkét új doboznak magától készült képe", len(first) == 2 and all(first.values()), first)
        print("    (%d mp alatt)" % (time.time() - began), flush=True)
        box = lambda: s.js("const b = document.querySelector('.web-live[data-live]').getBoundingClientRect(); return [document.querySelector('.web-live[data-live]').dataset.live, b.left, b.top, b.width, b.height]")
        id, x, y, w, h = box()
        s.pointer([move(x + w / 2, y + h / 2, 60), DOWN, pause(40), UP]); time.sleep(1.5)
        s.js("for (let i = 0; i < 3; i++) __perf.wheel(arguments[0], arguments[1], -120, true); for (let i = 0; i < 14; i++) __perf.wheel(arguments[0], arguments[1], 120, true); return 1", x + w / 2, y + h / 2)
        time.sleep(16)
        check("kijelölés és nagyítás után nem készül új kép", versions() == first, (first, versions()))
        # A Safari ablaka néha elveszíti a fókuszt, és az első lenyomás elvész: legfeljebb három próba, mindet kiírva.
        for attempt in range(1, 4):
            id, x, y, w, h = box()
            s.pointer([move(x + w - 2, y + h - 2, 60), DOWN, pause(60), move(x + w - 20, y + h - 18, 150), move(x + w - 40, y + h - 36, 150), pause(60), UP]); time.sleep(1)
            after = box()
            if after[3] < w - 15 or after[4] < h - 15: break
            print("    %d. húzás hatástalan; fókusz: %s, kijelölt fogók: %s" % (attempt, s.js("return document.hasFocus()"), s.js("return document.querySelectorAll('[class*=resize]').length")), flush=True)
            s.pointer([move(x + w / 2, y + h / 2, 60), DOWN, pause(40), UP]); time.sleep(1.5)
        check("a doboz átméretezve", after[3] < w - 15 or after[4] < h - 15, (w, h, after))
        s.pointer([move(400, 1000, 60), DOWN, UP])
        second = until(lambda v: v.get(id) != first[id], 45)
        check("átméretezés után új kép készült, csak ahhoz", second[id] and second[id] != first[id] and all(second[o] == first[o] for o in first if o != id), (first, second))
        if SHOTS:
            image = s.wait("return fetch(arguments[0]).then(r => r.blob()).then(b => new Promise(ok => { const f = new FileReader(); f.onload = () => ok(f.result); f.readAsDataURL(b); }))", s.js(IMAGES)[id])
            open(os.path.join(SHOTS, "web-kep.png"), "wb").write(base64.b64decode(image.split(",", 1)[1]))
        time.sleep(3)
        s.call("POST", "/url", {"url": BASE + "/test/flexpont/?map"}); time.sleep(6)
        if SHOTS: open(os.path.join(SHOTS, "oldalterkep.png"), "wb").write(base64.b64decode(s.call("GET", "/screenshot")))
    finally: s.close()
    print("HIBA: %d" % len(failed) if failed else "rendben", flush=True)
    return 1 if failed else 0

if __name__ == "__main__": sys.exit(main())
