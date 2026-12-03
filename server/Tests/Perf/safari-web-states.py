#!/usr/bin/env python3
"""Élő .web dobozok három állapota (aktív / felfüggesztett / passzív) és a távoli dobozmozgatás simítása Safariban
(WebDriver, valódi egéresemények). Működési ellenőrzés, nem mérés: megfelelt / nem felelt meg, és képek szemrevételre.

Lépések: kijelölés → aktív ablak; másik doboz kijelölése → az előző felfüggesztve a memóriában marad; a negyedik után a
legrégebbi kiszorul, a látott állapotáról kép készül (Safari képkészítése); görgetés megmarad; Esc interaktív módból
felfüggesztett ablak mellett; végül egy Chrome-résztvevő (remote-drag.mjs) dobozt húz, a Safari képkockánként követi.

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
  states: Object.fromEntries(Object.entries(__webProbe.states()).map(([id, s]) => [id, s.state]))}"""
WEBS = """return [...new Set([...document.querySelectorAll('[data-node]')].map(e => e.dataset.node))].map(id => __perf.node(id)).filter(n => n && n.type === 'preview')"""

def main():
    s = Safari()
    try:
        s.open(editor_url(BASE, "web-live/web-live"), json.dumps({"webProbe": True, "webSuspended": 3}))
        shot = lambda name: open(os.path.join(SHOTS, name + ".png"), "wb").write(base64.b64decode(s.call("GET", "/screenshot")))
        state = lambda: s.js(STATE)
        webs = sorted(s.js(WEBS), key=lambda n: -n["w"] * (len(n["id"]) > 20))   # elöl a hosszú, görgethető oldal (v1)
        print("web dobozok:", [(n["id"][:12], round(n["x"]), round(n["y"]), round(n["w"]), round(n["h"])) for n in webs], flush=True)
        check("öt .web doboz a lapon", len(webs) == 5, len(webs))
        check("kijelölés nélkül nincs betöltött ablak", state()["awake"] == [], state()["awake"])
        shot("1-passziv")
        corner = lambda n: (n["x"] - n["w"] / 2 + 14, n["y"] - n["h"] / 2 + 14)
        def pick(n):
            x, y = corner(n)
            s.pointer([move(x, y, 0), DOWN, pause(40), UP]); time.sleep(3)
            if s.js("return __webProbe.selected()") != n["id"]:
                # Elveszett kattintás: jellemzően a Safari ablaka vesztette el a fókuszt (más ablak került elé).
                print("  (a kattintás elveszett: fókusz=%s, rejtett=%s – előtérbe hozás, újra)" % tuple(s.js("return [document.hasFocus(), document.hidden]")), flush=True)
                subprocess.run(["open", "-a", "Safari"]); time.sleep(2)
                s.pointer([move(x, y, 0), DOWN, pause(40), UP]); time.sleep(3)
            if s.js("return __webProbe.active()"):
                s.pointer([], [{"type": "keyDown", "value": ""}, {"type": "keyUp", "value": ""}]); time.sleep(.5)
        first = webs[0]
        print("== 1. Aktív", flush=True)
        pick(first); st = state()
        check("a kijelölt doboz ablaka betöltve és kész", st["awake"] == [first["id"]] and st["states"].get(first["id"]) == "ready", st)
        x, y = corner(first)
        # Görgő csak interaktívan görget: kijelölve, de nem aktívan a vászon nagyít, az oldal áll (2026-12-03).
        k0 = s.js("return __perf.view().k")
        for _ in range(3): s.js("__perf.wheel(arguments[0], arguments[1], 200); return 1", x + 40, y + 60); time.sleep(.2)
        time.sleep(1)
        still = (s.js("return __webProbe.scroll(arguments[0])", first["id"]) or {}).get("scroll", [0, 0])[1]
        check("kijelölt, nem aktív dobozon a görgő nem görget, a vászon nagyít", still < 2 and s.js("return __perf.view().k") != k0, still)
        for _ in range(3): s.js("__perf.wheel(arguments[0], arguments[1], -200); return 1", x + 40, y + 60); time.sleep(.2)   # vissza
        time.sleep(1)
        s.js("__webProbe.scrollTo(arguments[0], 600); return 1", first["id"])
        scrolled = 0
        for _ in range(20):
            time.sleep(.25)
            scrolled = (s.js("return __webProbe.scroll(arguments[0])", first["id"]) or {}).get("scroll", [0, 0])[1]
            if scrolled > 100: break
        check("a saját sávval (hídon át) görgethető", scrolled > 100, scrolled)
        shot("2-aktiv-gorgetve")
        print("== 2. Felfüggesztett", flush=True)
        for n in webs[1:4]: pick(n)
        st = state()
        check("a kijelölt + három felfüggesztett van betöltve", len(st["awake"]) == 4 and first["id"] in st["awake"], st["awake"])
        time.sleep(2.5)
        hidden, drawn = s.js("return [__webProbe.hidden().length, document.querySelectorAll('.web-live:not(.parked)').length]")
        check("a felfüggesztettek képre véve, rejtve vannak (csak a kijelölt rajzolódik)", hidden == 3 and drawn == 1, (hidden, drawn))
        kept = (s.js("return __webProbe.scroll(arguments[0])", first["id"]) or {}).get("scroll", [0, 0])[1]
        check("a felfüggesztett ablak görgetése megmaradt", abs(kept - scrolled) < 2, kept)
        shot("3-felfuggesztett")
        print("== 3. Passzív (kiszorítás, kép a látott állapotról)", flush=True)
        pick(webs[4]); time.sleep(4); st = state()
        check("a legrégebben használt ablak kiszorult", first["id"] not in st["awake"] and len(st["awake"]) == 4, st["awake"])
        local = s.js("return __webProbe.localView(arguments[0])", first["id"])
        check("kép készült a kiszorult ablak látott állapotáról", bool(local) and abs(local["scroll"][1] - scrolled) < 2, local and local["scroll"])
        href = s.js("return document.querySelector('[data-node=\"' + arguments[0] + '\"] image')?.getAttribute('href') ?? null", first["id"])
        check("a doboz a helyi képet mutatja", bool(href) and href.startswith("blob:"), href and href[:40])
        shot("4-passziv-helyi-kep")
        pick(first); time.sleep(1.5); st = state()
        back = (s.js("return __webProbe.scroll(arguments[0])", first["id"]) or {}).get("scroll", [0, 0])[1]
        check("újra kijelölve betölt és a görgetés visszaáll", st["states"].get(first["id"]) == "ready" and abs(back - scrolled) < 2, back)
        shot("5-ujra-aktiv")
        print("== 4. Interaktív mód és Esc felfüggesztett ablakok mellett", flush=True)
        s.pointer([move(first["x"], first["y"], 0), DOWN, pause(40), UP]); time.sleep(1.5)
        check("kattintásra interaktív", s.js("return __webProbe.active()") == first["id"], s.js("return __webProbe.active()"))
        s.pointer([], [{"type": "keyDown", "value": ""}, {"type": "keyUp", "value": ""}]); time.sleep(.6)
        check("Esc kilép az interaktív módból", s.js("return __webProbe.active()") is None, s.js("return __webProbe.active()"))
        empty = s.js("return __perf.emptyPoint()")
        s.pointer([move(empty["x"], empty["y"], 0), DOWN, pause(40), UP]); time.sleep(5)
        st = state()
        check("kijelölés nélkül három felfüggesztett marad", st["sel"] is None and len(st["awake"]) == 3, st)
        shot("6-kijeloles-nelkul")
        capture = s.wait("return __webProbe.snapshot(arguments[0])", st["awake"][0])
        print("  képkészítés (tájékoztató):", {k: v for k, v in (capture or {}).items() if k != "url"}, flush=True)
        check("képkészítés a felfüggesztett ablakról", bool(capture) and not capture.get("error"), capture and capture.get("error"))
        print("== 5. Távoli dobozmozgatás (Chrome-résztvevő húz)", flush=True)
        node = os.path.expanduser("~/X-Code/RunTime/NodeJS/current/bin/node")
        mover = subprocess.Popen([node, os.path.join(HERE, "remote-drag.mjs"), "web-live/web-live", "folotte", "5000", "2"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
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
        shot("7-vege")
    finally: s.close()
    print("\n" + ("Rendben." if not failed else "HIBA: " + "; ".join(failed)), flush=True)
    sys.exit(1 if failed else 0)

main()
