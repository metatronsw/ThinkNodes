#!/usr/bin/env python3
"""Homokozó-próba Safariban (docs/web-plan.md): a .web oldal a szerkesztő iframe-jében nem ér el külső címet (a Safari
`allow-same-origin` nélküli homokozós iframe-ben a CSP-t nem érvényesítette), nem éri el a szerkesztőt, és saját lapra
lépve sem kap saját origint. Csak az oldal saját kérései számítanak (a WebDriver JS-e az iframe-ben nem hiteles).

Előfeltétel: szerver a 8888-on, `web-live` próbaprojekt (sandbox-proba.web, sandbox-nav.web), Safariban engedélyezett
távoli automatizálás.
    python3 -u Tests/Perf/safari-web-sandbox.py
"""
import json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from perf import Safari, editor_url  # noqa: E402

SCRIPT = open(os.path.join(HERE, "web-sandbox.js")).read()
s = Safari()
try:
    s.open(editor_url("http://localhost:8888", "test/web-live/web-live"))
    result = s.call("POST", "/execute/async", {"script": "const done = arguments[arguments.length - 1]; (" + SCRIPT.split("\n", 3)[3].strip().rstrip(";") + ").then(done, error => done({error: String(error)}));", "args": []})
    p, failures = (result or {}).get("probe"), []
    def check(name, ok, detail=None):
        print(("  ✔ " if ok else "  ✘ ") + name + ("" if detail is None else " – " + json.dumps(detail, ensure_ascii=False)), flush=True)
        if not ok: failures.append(name)
    check("a próbaoldal jelentkezett", bool(p), result.get("error") if isinstance(result, dict) else None)
    if p:
        check("átlátszatlan origin", p["origin"] == "null", p["origin"])
        check("a szerkesztő DOM-ja, sütije, tára nem érhető el", p["parent"] == p["cookie"] == p["storage"] == "tiltva", [p["parent"], p["cookie"], p["storage"]])
        check("külső betű, kép, fetch tiltva", p["fonts"] == 0 and p["image"] == 0 and p["fetch"] == "tiltva", [p["fonts"], p["image"], p["fetch"]])
        check("a szabálysértés jelezve", p["violations"] > 0, p["violations"])
    for n in (result or {}).get("navigation", []):
        check("saját lapra lépve nincs saját origin: " + n["target"], not str(n["href"]).startswith("http"), n["href"])
    print("\nHIBA: " + "; ".join(failures) if failures else "\nRendben.")
    sys.exit(1 if failures else 0)
finally:
    s.close()
