#!/usr/bin/env python3
"""Élő .web dobozok állapotai és a távoli dobozmozgatás simítása Safariban (WebDriver, valódi egéresemények).
Működési ellenőrzés, nem mérés: megfelelt / nem felelt meg, és képek szemrevételre (docs/web-kep-ujragondolas-plan.md).

Lépések: megnyitáskor minden élő doboz betöltődik és látszik, a kép nélküli doboz képe magától elkészül (Safari
képkészítése); kijelölés → aktív; másik doboz kijelölése → az előző felfüggesztve, **láthatóan** marad (nincs
újratöltés, a görgetés megmarad); Esc; végül egy Chrome-résztvevő (remote-drag.mjs) dobozt húz, a Safari képkockánként
követi.

Előfeltétel: szerver tesztmódban a 8888-on, `web-live` próbalap, Safariban engedélyezett távoli automatizálás.
    python3 -u Tests/Perf/safari-web-states.py [KÉPEK MAPPÁJA]
"""
import base64, json, os, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, move, DOWN, UP, pause, editor_url   # noqa: E402

BASE = os.environ.get("TN_BASE", "http://localhost:8888")
SHOTS = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "..", ".build", "safari-web-states")
os.makedirs(SHOTS, exist_ok=True)
failed = []

def check(name, ok, detail=""):
    print(("  ✔ " if ok else "  ✘ ") + name + (" – " + str(detail) if detail != "" else ""), flush=True)
    if not ok: failed.append(name)

STATE = """return {awake: __webProbe.awake(), active: __webProbe.active(), sel: __webProbe.selected(),
  states: Object.fromEntries(Object.entries(__webProbe.states()).map(([id, s]) => [id, s.state])),
  loads: Object.fromEntries(Object.entries(__webProbe.states()).map(([id, s]) => [id, s.loads])),
  drawn: document.querySelectorAll('.web-live.ready:not(.parked)').length}"""
WEBS = """return [...new Set([...document.querySelectorAll('[data-node]')].map(e => e.dataset.node))].map(id => __perf.node(id)).filter(n => n && n.type === 'preview')"""
IMAGES = """return [...document.querySelectorAll('[data-node] image.node-site-preview')].map(e => e.getAttribute('href') || '')"""
MAIN = "w-reszponziv"

def main():
    s = Safari()
    try:
        s.open(editor_url(BASE, "test/web-live/web-live"), json.dumps({"webProbe": True}))
        shot = lambda name: open(os.path.join(SHOTS, name + ".png"), "wb").write(base64.b64decode(s.call("GET", "/screenshot")))
        state = lambda: s.js(STATE)
        scroll = lambda id: (s.js("return __webProbe.scroll(arguments[0])", id) or {}).get("scroll", [0, 0])[1]
        print("== 1. Megnyitás: minden betölt, a kép magától elkészül", flush=True)
        st = state()
        for _ in range(30):
            if len(st["states"]) == 4 and all(v == "ready" for v in st["states"].values()): break
            time.sleep(1); st = state()
        check("megnyitás után mind a négy élő doboz betöltve", len(st["states"]) == 4 and all(v == "ready" for v in st["states"].values()), st["states"])
        check("mind látszik (nincs rejtett, képre cserélt ablak)", st["drawn"] == 4, st["drawn"])
        shot("1-megnyitva")
        images = []
        for _ in range(45):
            images = s.js(IMAGES)
            if len(images) == 4 and all(href.startswith("/api/web-snapshot/") for href in images): break
            time.sleep(1)
        check("minden doboznak van megosztott képe (automatikusan, Safari képkészítése)", len(images) == 4 and all(href.startswith("/api/web-snapshot/") for href in images), [href[:24] for href in images])
        webs = sorted(s.js(WEBS), key=lambda n: n["id"] != MAIN)   # elöl a hosszú, görgethető oldal
        corner = lambda n: (n["x"] - n["w"] / 2 + 14, n["y"] - n["h"] / 2 + 14)
        def pick(n):
            x, y = corner(n)
            s.pointer([move(x, y, 0), DOWN, pause(40), UP]); time.sleep(2)
            if s.js("return __webProbe.selected()") != n["id"]:
                # Elveszett kattintás: jellemzően a Safari ablaka vesztette el a fókuszt (más ablak került elé).
                print("  (a kattintás elveszett: fókusz=%s, rejtett=%s – előtérbe hozás, újra)" % tuple(s.js("return [document.hasFocus(), document.hidden]")), flush=True)
                subprocess.run(["open", "-a", "Safari"]); time.sleep(2)
                s.pointer([move(x, y, 0), DOWN, pause(40), UP]); time.sleep(2)
        first = webs[0]
        print("== 2. Aktív és felfüggesztett", flush=True)
        pick(first); st = state()
        check("a kijelölt doboz kijelölve és kész", st["sel"] == first["id"] and st["states"].get(first["id"]) == "ready", st)
        s.js("__webProbe.scrollTo(arguments[0], 300); return 1", first["id"])
        scrolled = 0
        for _ in range(20):
            time.sleep(.25); scrolled = scroll(first["id"])
            if scrolled > 100: break
        check("a saját sávval (hídon át) görgethető", scrolled > 100, scrolled)
        shot("2-aktiv-gorgetve")
        for n in webs[1:]: pick(n)
        st = state()
        check("mind betöltve és látható marad", len(st["awake"]) == 4 and st["drawn"] == 4, (st["awake"], st["drawn"]))
        check("egyik ablak sem töltődött újra", all(v == 1 for v in st["loads"].values()), st["loads"])
        check("a felfüggesztett ablak görgetése megmaradt", abs(scroll(first["id"]) - scrolled) < 2, scroll(first["id"]))
        shot("3-felfuggesztett-lathato")
        print("== 3. Interaktív mód és Esc", flush=True)
        pick(first)
        if not s.js("return __webProbe.active()"):
            s.pointer([move(first["x"], first["y"], 0), DOWN, pause(40), UP]); time.sleep(1.5)
        check("kattintásra interaktív", s.js("return __webProbe.active()") == first["id"], s.js("return __webProbe.active()"))
        s.pointer([], [{"type": "keyDown", "value": "\ue00c"}, {"type": "keyUp", "value": "\ue00c"}]); time.sleep(.8)
        st = state()
        check("Esc kilép az interaktív módból", st["active"] is None, st["active"])
        check("kijelölés nélkül is mind látható", st["drawn"] == 4, st["drawn"])
        s.js("__webProbe.scrollTo(arguments[0], 0); return 1", first["id"]); time.sleep(.6)
        shot("4-kijeloles-nelkul")
        capture = s.wait("return __webProbe.snapshot(arguments[0])", first["id"])
        print("  képkészítés (tájékoztató):", {k: v for k, v in (capture or {}).items() if k != "url"}, flush=True)
        check("képkészítés a felfüggesztett ablakról", bool(capture) and not capture.get("error"), capture and capture.get("error"))
        print("== 4. Távoli dobozmozgatás (Chrome-résztvevő húz)", flush=True)
        node = os.path.expanduser("~/X-Code/RunTime/NodeJS/current/bin/node")
        mover = subprocess.Popen([node, os.path.join(HERE, "remote-drag.mjs"), "test/web-live/web-live", "folotte", "5000", "2"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        time.sleep(7)
        samples = s.wait("""
          return new Promise(done => { const out = [], from = performance.now(); const layer = document.querySelector('svg.node-layer[data-node="folotte"]') ?? document.querySelector('[data-node="folotte"]');
            const tick = now => { out.push([Math.round(now - from), layer.style.transform || layer.getAttribute('transform') || '', Math.round(layer.getBoundingClientRect().left * 10) / 10]);
              if (now - from < 12000) requestAnimationFrame(tick); else done(out); }; requestAnimationFrame(tick); setTimeout(() => done(out), 14000); })""")
        print("  mozgató:", (mover.communicate(timeout=60)[0] or "").strip().splitlines()[-1:], flush=True)
        xs = [row[2] for row in samples]; moving = [i for i in range(1, len(xs)) if xs[i] != xs[i - 1]]
        if moving:
            span = range(moving[0], moving[-1] + 1); steps = [abs(xs[i] - xs[i - 1]) for i in span]
            changed = sum(1 for d in steps if d > 0); gaps = [samples[i][0] - samples[i - 1][0] for i in span]
            print("  képkocka a mozgás alatt: %d, ebből mozdult: %d (%d%%), legnagyobb lépés %.1f px, képkockaköz átlag %.1f / max %d ms" % (len(steps), changed, 100 * changed / len(steps), max(steps), sum(gaps) / len(gaps), max(gaps)), flush=True)
            check("a távoli doboz mozog", max(xs) - min(xs) > 100, max(xs) - min(xs))
            check("a mozgás simított (a képkockák több mint 80%-ában lép)", changed / len(steps) > .8, "%d%%" % (100 * changed / len(steps)))
            check("nincs ugrás a mozgásban (40 px alatt képkockánként)", max(steps) < 40, "%.1f px" % max(steps))
            check("a doboz a végén a helyén van", abs(xs[-1] - xs[0]) < 1.5, (xs[0], xs[-1]))
        else: check("a távoli doboz mozog", False, "nem mozdult (%d minta, %s)" % (len(samples), samples[:1] + samples[-1:]))
        shot("5-vege")
    finally: s.close()
    print("\n" + ("Rendben." if not failed else "HIBA: " + "; ".join(failed)), flush=True)
    sys.exit(1 if failed else 0)

main()
