#!/usr/bin/env python3
"""Szerveres .web-raszterezés Safariban (mint chrome-server-raster.mjs): automatikus első kép, pillanatkép, tartalék kiírt
okkal (a kapcsoló menet közben ki), élőből passzívba „Rendering…” felirattal. Tesztmódú szerverrel, a funkció bekapcsolva,
a Test projektben engedélyezve:
    TN_RASTER_BASE=<alapállapot.json> python3 Tests/Perf/safari-server-raster.py"""
import json, os, sys, time, urllib.request
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from perf import Safari, editor_url

base_url = "http://localhost:8888"
sheet, node_id = "test/szerver-raszter/raszter", "g9"
sheet_file = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../projects/test/szerver-raszter/raszter.thnode")
base_state = os.environ.get("TN_RASTER_BASE")
t0 = time.time()
failed = []
def check(name, ok, detail=None):
    print("%5.1f  %s %s%s" % (time.time() - t0, "✔" if ok else "✘", name, "" if detail is None else " – " + json.dumps(detail, ensure_ascii=False)), flush=True)
    if not ok: failed.append(name)
def until(test, tries=60, wait=.5):
    for _ in range(tries):
        value = test()
        if value: return value
        time.sleep(wait)
    return None
def node(): return next(n for n in json.load(urllib.request.urlopen(base_url + "/api/worksheet/" + sheet))["nodes"] if n["id"] == node_id)
def reset():
    if base_state: open(sheet_file, "w", encoding="utf-8").write(open(base_state, encoding="utf-8").read())

WRAP = """if (!window.__requests) { window.__requests = []; const original = window.fetch;
  window.fetch = (url, options) => { window.__requests.push([(options && options.method || "GET").toUpperCase(), String(url)]); return original(url, options); }; } return 1"""
REQUESTS = "return window.__requests.filter(([m, u]) => /web-render|web-snapshot/.test(u) && m !== 'GET')"
SWITCH = """return fetch("/admin/raster", {method: "POST", body: new URLSearchParams(Object.assign({csrf: document.querySelector("[data-csrf]").dataset.csrf}, arguments[0] ? {enabled: "on"} : {}))}).then(r => r.status)"""

reset()
s = Safari()
def load():
    s.open(editor_url(base_url, sheet), json.dumps({"webProbe": True}))
    s.js(WRAP)
    return until(lambda: s.js("return window.__webProbe && __webProbe.states()[arguments[0]] && __webProbe.states()[arguments[0]].state === 'ready'", node_id), 80)
try:
    check("élő doboz betöltve", bool(load()))
    check("a szerkesztő szerveres módban", s.js("return __webProbe.serverRaster().on") is True)

    first = until(lambda: node().get("webSnapshot"), 80)
    auto = s.js(REQUESTS)
    check("automatikus első kép elkészült", bool(first), first)
    # Az első képet a szerver magától is elkészítheti (autoWebPictures), mielőtt a szerkesztő kérné: a lényeg, hogy
    # a böngésző nem töltött fel képet.
    check("szerveres kép, böngészős feltöltés nélkül", not any(m == "PUT" for m, _ in auto), auto)

    s.js("window.__requests.length = 0; return 1")
    began = time.time()
    shot = s.wait("return __webProbe.takeSnapshot(arguments[0])", node_id)
    shot_ms = round((time.time() - began) * 1000); shot_requests = s.js(REQUESTS)
    check("pillanatkép: új változat", bool(shot) and shot != first, {"shot": shot, "ms": shot_ms})
    check("pillanatkép: szerveres, feltöltés nélkül", len(shot_requests) == 1 and shot_requests[0][0] == "POST", shot_requests)

    check("kapcsoló kikapcsolva (Admin)", s.wait(SWITCH, False) in (200, 303))
    s.js("window.__requests.length = 0; return 1")
    began = time.time()
    fallback = s.wait("return __webProbe.takeSnapshot(arguments[0])", node_id)
    fallback_ms = round((time.time() - began) * 1000); fallback_requests = s.js(REQUESTS); notice = s.js("return __webProbe.notice()")
    check("tartalék: a kép elkészült a böngészőben", bool(fallback) and fallback != shot and any(m == "PUT" for m, _ in fallback_requests), {"requests": fallback_requests, "ms": fallback_ms})
    check("tartalék: az üzenetsáv kiírja az okot", "ki van kapcsolva" in (notice or "") and "böngésző készíti" in (notice or ""), notice)

    check("kapcsoló visszakapcsolva", s.wait(SWITCH, True) in (200, 303))
    check("újratöltve, élő", bool(load()))
    s.js("window.__requests.length = 0; window.__plain = null; __webProbe.makePlain(arguments[0]).then(r => { window.__plain = r; }); return 1", node_id)
    began = time.time()
    label = until(lambda: s.js("return __webProbe.rendering(arguments[0]) && (document.querySelector('[data-live=\"' + arguments[0] + '\"] .web-rendering') || {}).textContent", node_id), 50, .1)
    check("„Rendering…” felirat a dobozon", label == "Rendering…", label)
    plain = until(lambda: s.js("return window.__plain"), 120, .5)
    plain_ms = round((time.time() - began) * 1000); plain_requests = s.js(REQUESTS); info = s.js("return __webProbe.plain(arguments[0]).info", node_id)
    check("passzív kép: a doboz átváltott", bool(plain) and plain.get("view") == "plain" and bool(plain.get("version")), {"plain": plain, "ms": plain_ms})
    # Több szerveres kérés is lehet: a tartalék-lépés böngészős pillanatképét a szerkesztő magától szerveresre cseréli.
    check("passzív kép: szerveres, feltöltés nélkül", len(plain_requests) >= 1 and all(r[0] == "POST" for r in plain_requests), plain_requests)
    check("passzív kép: méret, szeletek, elemhelyek", bool(info) and info["width"] > 0 and info["height"] > 0 and info["anchors"] > 0, info)
    saved = node()
    check("passzív kép: a lapon mentve", saved.get("webView") == "plain" and saved.get("webPlain") == (plain or {}).get("version"))
    time.sleep(1)
    shown = until(lambda: s.js("const img = document.querySelector('.web-plain-grid img'); return !!img && img.complete && img.naturalWidth > 0 && img.getAttribute('src').includes(arguments[0])", (plain or {}).get("version", "?")), 20)
    check("passzív kép a dobozban látszik (első szelet betöltve)", bool(shown))
    print("%5.1f  idők: pillanatkép %d ms (szerver), tartalék %d ms (böngésző), passzív kép %d ms (szerver)" % (time.time() - t0, shot_ms, fallback_ms, plain_ms))
finally:
    try: s.wait(SWITCH, True)
    except Exception: pass
    s.close()
    reset()
print("HIBA: %d ellenőrzés" % len(failed) if failed else "Minden ellenőrzés rendben.")
sys.exit(1 if failed else 0)
