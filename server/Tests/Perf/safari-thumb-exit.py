#!/usr/bin/env python3
"""A lap elhagyása után az oldaltérkép kártyája magától az új bélyegképre vált-e Safariban (mint chrome-thumb-exit.mjs).
Tesztmódú szerverrel: python3 Tests/Perf/safari-thumb-exit.py [projekt/mappa/lap]"""
import sys, time, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from perf import Safari, editor_url

base = "http://localhost:8888"
sheet = sys.argv[1] if len(sys.argv) > 1 else "test/webteszt-meres/g9"
folder, page = "/".join(sheet.split("/")[:-1]), sheet.split("/")[-1]
t0 = time.time()
def log(*a): print("%5.1f" % (time.time() - t0), *a, flush=True)
SAVE = """
const sheet = arguments[0];
return (async () => {
  const csrf = document.querySelector("[data-csrf]")?.dataset.csrf;
  const client = [...crypto.getRandomValues(new Uint8Array(16))].map(b => b.toString(16).padStart(2, "0")).join("");
  const headers = {"Content-Type": "application/json", "X-CSRF-Token": csrf, "X-Worksheet-Client": client};
  const presence = action => fetch("/api/presence/" + sheet, {method: "POST", headers, body: JSON.stringify({action})});
  await presence("select");
  const board = await (await fetch("/api/worksheet/" + sheet)).json();
  board.nodes[0].pos.x += 1;
  const r = await fetch("/api/worksheet/" + sheet, {method: "PUT", headers: {...headers, "If-Match": '"' + board.revision + '"'}, body: JSON.stringify(board)});
  await presence("leave");
  return r.status;
})();"""
s = Safari()
try:
    s.open(editor_url(base, sheet))
    log("szerkesztő nyitva")
    log("mentés", s.wait(SAVE.replace("arguments[0]", '"%s"' % sheet)))
    time.sleep(1)
    s.call("POST", "/url", {"url": base + "/" + folder + "/?map&page=" + page})
    src = lambda: s.js("return [...document.querySelectorAll('img[src*=\"/api/thumbnail/%s\"]')].map(i => i.getAttribute('src').split('v=')[1]).join(',')" % sheet)
    first = src()
    log("oldaltérkép, kép:", first)
    for i in range(30):
        time.sleep(1)
        now = src()
        if now != first: log("ÁTVÁLTOTT:", now); break
    else: log("30 mp alatt nem váltott")
finally: s.close()
