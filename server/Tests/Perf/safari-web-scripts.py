#!/usr/bin/env python3
"""Szkriptes .web jóváhagyás Safariban (docs/web-plan.md C) rész; a chrome-web-scripts.mjs párja): jóváhagyás előtt csak a
szerkesztő hídja fut (beágyazott szkript, saját .js fájl, eseménykezelő, eval nem), jóváhagyás után a .web saját
szkriptjei futnak, a mappán kívüli (`../`) szkript akkor sem. A jelölőket a híd képe (capture) mutatja, nem a WebDriver JS-e.

Előfeltétel: tesztmódú szerver a 8888-on (thinknodes-debug-test), `web-live` próbaprojekt, Safariban engedélyezett távoli
automatizálás. A próbaoldalt (projects/test/web-live/js-proba.web) minden futás egyedi tartalommal újraírja.
    python3 -u Tests/Perf/safari-web-scripts.py
"""
import json, os, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from perf import Safari, editor_url  # noqa: E402

project = os.path.normpath(os.path.join(HERE, "../../../projects/test/web-live"))
page = os.path.join(project, "js-proba.web")
os.makedirs(page, exist_ok=True)
nonce = str(int(time.time() * 1000))
with open(os.path.join(page, "index.html"), "w") as f:
    f.write("""<!doctype html><title>JS próba</title>
<style>p{margin:0;font:10px sans-serif}</style><p>static-ok %s</p>
<script>document.body.insertAdjacentHTML("beforeend", '<p>inline-ran</p>');</script>
<script src="app.js"></script>
<script src="../js-kint.js"></script>
<img src="data:," onerror="document.body.insertAdjacentHTML('beforeend', '<p>handler-ran</p>')">
""" % nonce)
with open(os.path.join(page, "app.js"), "w") as f:
    f.write("""// %s
document.body.insertAdjacentHTML("beforeend", '<p>file-ran</p>');
try { eval("document.body.insertAdjacentHTML('beforeend', '<p>eval-ran</p>')"); } catch {}
""" % nonce)
with open(os.path.join(project, "js-kint.js"), "w") as f:
    f.write("""document.body.insertAdjacentHTML("beforeend", '<p>outside-ran</p>');\n""")

SCRIPT = open(os.path.join(HERE, "web-scripts.js")).read()
s = Safari()
try:
    s.open(editor_url("http://localhost:8888", "test/web-live/web-live"))
    time.sleep(2.5)
    body = SCRIPT.split("\n", 4)[4].strip().rstrip(";")
    result = s.call("POST", "/execute/async", {"script": "const done = arguments[arguments.length - 1]; (" + body + ").then(done, error => done({error: String(error)}));", "args": []}) or {}
    print(json.dumps(result, ensure_ascii=False, indent=2))
    before, after, approval = result.get("before") or {}, result.get("after") or {}, result.get("approval") or {}
    checks = [
        ("jóváhagyás előtt a híd él", before.get("bridge") and before.get("static")),
        ("jóváhagyás előtt semmi nem fut (beágyazott, fájl, kezelő, eval, ../)", before.get("ran") == []),
        ("a jóváhagyás sikerül", approval.get("status") == 200 and "approved" in approval.get("body", "")),
        ("jóváhagyás után a híd él", after.get("bridge") and after.get("static")),
        ("jóváhagyás után fut: beágyazott, fájl, kezelő, eval", all(m in (after.get("ran") or []) for m in ["inline-ran", "file-ran", "handler-ran", "eval-ran"])),
        ("jóváhagyás után sem fut a .web mappán kívüli (../) szkript", "outside-ran" not in (after.get("ran") or [])),
    ]
    for name, ok in checks:
        print(("  ✔ " if ok else "  ✘ ") + name, flush=True)
    sys.exit(0 if all(ok for _, ok in checks) else 1)
finally:
    s.close()
