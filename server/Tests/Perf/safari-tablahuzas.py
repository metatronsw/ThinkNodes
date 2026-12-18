#!/usr/bin/env python3
"""Táblázat méretezése húzással Safariban (chrome-tablahuzas.mjs és chrome-tablaillesztes.mjs párja): az utolsó oszlop
és az utolsó sor kifelé / befelé (a doboz széle húzás közben is a rács szélén), a „◦” fogók (tartalmas sort / oszlopot
nem törölnek), Cmd + Z, és a „Tartalom a dobozhoz” táblázat oszlophúzása (állandó nagyítás, a doboz követi).
A húzás közbeni mérés: a gomb lenyomva marad a WebDriver-hívások között. Tesztmódú szerver kell.

    python3 Tests/Perf/make-tablazat.py
    python3 -u Tests/Perf/safari-tablahuzas.py KÉPEK_MAPPÁJA
"""
import base64, importlib.util, json, os, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, editor_url, move, pause, DOWN, UP   # noqa: E402

spec = importlib.util.spec_from_file_location("safari_tablazat", os.path.join(HERE, "safari-tablazat.py"))
views = importlib.util.module_from_spec(spec); spec.loader.exec_module(views)
center, raise_window, ESC = views.center, views.raise_window, views.ESC

faults = []
def check(ok, what):
    print(("✔ " if ok else "✘ ") + what, flush=True)
    if not ok: faults.append(what)

# A nagyított rétegben (font-zoom.js) a Safari a téglalapot a zoom nélküli egységben adja: visszaszorozva (table-probe.js).
ZOOMED = """const z = el => { const layer = el.closest('[data-font-zoom]'); return layer ? parseFloat(getComputedStyle(layer).zoom) || 1 : 1; };
const box = el => { const b = el.getBoundingClientRect(), k = z(el); return {l: b.left * k, t: b.top * k, r: b.right * k, b: b.bottom * k, w: b.width * k, h: b.height * k}; };"""
RECT = ZOOMED + """const el = document.querySelector(arguments[0]); return el ? box(el) : null;"""


def main():
    shots = sys.argv[1]
    os.makedirs(shots, exist_ok=True)
    probes = open(os.path.join(HERE, "table-probe.js"), encoding="utf8").read() + ";"
    s = Safari()
    base = os.environ.get("TN_BASE", "http://localhost:8888")
    try:
        s.call("POST", "/window/rect", {"x": 20, "y": 30, "width": 1600, "height": 1060})

        def state(node): return s.js("return __table.state(arguments[0])", node)
        def rect(selector): return s.js(RECT, selector)
        def edges(node):
            st = state(node)
            if not st.get("table"):
                print("   nincs rács:", json.dumps({k: st.get(k) for k in ("editing", "selected", "image")}), flush=True)
                with open(os.path.join(shots, "hiba.png"), "wb") as f: f.write(base64.b64decode(s.call("GET", "/screenshot")))
            return {"right": round(st["box"]["r"] - st["table"]["r"], 2), "bottom": round(st["box"]["b"] - st["table"]["b"], 2),
                    "bars": len(st["bars"]), "w": st["table"]["w"], "h": st["table"]["h"], "rows": len(st.get("rows") or []),
                    "box": st["box"], "zoom": s.js("const n = document.querySelector('.table-fit-note .tn-table'); return n ? getComputedStyle(n).getPropertyValue('--tn-inv') : ''")}

        def drag(node, start, end, steps=6):
            """Lenyomás, lépésenként mozgatás külön hívásokban (közben mérés), elengedés, újramérés."""
            s.pointer([move(start[0], start[1], 0), DOWN, pause(120)])
            during = []
            for i in range(1, steps + 1):
                x, y = start[0] + (end[0] - start[0]) * i / steps, start[1] + (end[1] - start[1]) * i / steps
                s.pointer([move(x, y, 30)]); time.sleep(.08)
                if i % 2 == 0: during.append(edges(node))
            s.pointer([pause(60), UP]); time.sleep(.6)
            if os.environ.get("TN_DEBUG"): print("   húzás közben:", [(e["w"], e["h"]) for e in during], flush=True)
            return during, edges(node)

        def flush(node, result, what):
            during, after = result
            bad = [e for e in during + [after] if abs(e["right"]) > 1 or abs(e["bottom"]) > 1 or e["bars"]]
            check(not bad, what + (" – %s" % json.dumps({k: bad[0][k] for k in ("right", "bottom", "bars")}) if bad else " (%d közbenső mérés)" % len(during)))

        def open_editor(sheet, node):
            s.open(editor_url(base, "test/tablazat-nezet/" + sheet))
            raise_window(s)
            s.js(probes + " return 1")
            center(s, node, 1)
            full = s.js("return __perf.node(arguments[0])", node)
            x, y = full["x"] - full["w"] / 2 + 100, full["top"] + 36
            away = [move(20, 500, 0)]
            s.pointer([move(x, y, 0), DOWN, pause(40), UP] + away); time.sleep(1.2)
            s.js("const [x, y] = arguments; document.elementFromPoint(x, y).dispatchEvent(new MouseEvent('dblclick', {bubbles: true, clientX: x, clientY: y, detail: 2})); return 1", x, y)
            time.sleep(1.0)
            s.call("POST", "/actions", ESC); time.sleep(.4)
            check(state(node)["editing"], node + ": a szerkesztő megnyílt")

        # --- e-ures: oszlop, sor, fogók, visszavonás ---
        node = "e-ures"
        open_editor("szerkesztes", node)
        acts = []
        for c in "12345": acts += [{"type": "keyDown", "value": c}, {"type": "keyUp", "value": c}, {"type": "pause", "duration": 40}]
        s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": acts}]}); time.sleep(.5)
        start = edges(node)
        last = rect(".tn-colstrip th:last-child")
        frm = (last["r"] - 2, last["t"] + last["h"] / 2)
        r = drag(node, frm, (frm[0] + 90, frm[1]))
        flush(node, r, "utolsó oszlop kifelé (+90)")
        check(r[1]["w"] > start["w"] + 80, "a rács szélesebb lett (%.0f → %.0f)" % (start["w"], r[1]["w"]))
        wide = r[1]["w"]
        r = drag(node, (frm[0] + 90, frm[1]), (frm[0] + 20, frm[1]))
        flush(node, r, "utolsó oszlop befelé (−70)")
        check(r[1]["w"] < wide - 60, "a rács keskenyebb lett (%.0f → %.0f)" % (wide, r[1]["w"]))
        row = s.js(ZOOMED + "return box([...document.querySelectorAll('.tn-rowstrip tr:not(.tn-spacer) th')].at(-1))")
        frm = (row["l"] + row["w"] / 2, row["b"] - 2)
        high = edges(node)["h"]
        r = drag(node, frm, (frm[0], frm[1] + 40))
        flush(node, r, "utolsó sor kifelé (+40)")
        check(r[1]["h"] > high + 30, "a rács magasabb lett (%.0f → %.0f)" % (high, r[1]["h"]))
        r = drag(node, (frm[0], frm[1] + 40), (frm[0], frm[1] - 30))
        flush(node, r, "utolsó sor befelé (a legkisebbig)")
        marks = s.js("return [...document.querySelectorAll('.tn-grow')].map(el => el.textContent)")
        check(len(marks) == 2 and all(m == "◦" for m in marks), "a fogók jele ◦ (%s)" % ", ".join(marks))
        rows_before = edges(node)["rows"]
        grow = rect(".tn-grow-row")
        r = drag(node, (grow["l"] + grow["w"] / 2, grow["t"] + grow["h"] / 2), (grow["l"] + grow["w"] / 2, grow["t"] - 400), 8)
        check(r[1]["rows"] == 2, "a sorfogó csak az üres sorokat törölte (%d → %d)" % (rows_before, r[1]["rows"]))
        flush(node, r, "sorfogó felfelé")
        grow = rect(".tn-grow-col")
        drag(node, (grow["l"] + grow["w"] / 2, grow["t"] + grow["h"] / 2), (grow["l"] - 600, grow["t"] + grow["h"] / 2), 8)
        cols = s.js("return document.querySelectorAll('.tn-colstrip th').length")
        check(cols == 2, "az oszlopfogó csak az üres oszlopokat törölte (5 → %d)" % cols)
        with open(os.path.join(shots, "e-ures-fogok.png"), "wb") as f: f.write(base64.b64decode(s.call("GET", "/screenshot")))
        s.pointer([move(20, 500, 0)])
        undo = [{"type": "keyDown", "value": ""}, {"type": "keyDown", "value": "z"}, {"type": "keyUp", "value": "z"}, {"type": "keyUp", "value": ""}]
        s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": undo}]}); time.sleep(.6)
        cols = s.js("return document.querySelectorAll('.tn-colstrip th').length")
        check(cols == 5, "Cmd + Z visszavonta az oszlopok törlését (2 → %d)" % cols)
        end = edges(node)
        check(abs(end["right"]) <= 1 and abs(end["bottom"]) <= 1, "a végén is a doboz a rács szélén (%s, %s)" % (end["right"], end["bottom"]))
        s.call("POST", "/actions", ESC); time.sleep(.6)

        # --- t-illesztett: oszlophúzás állandó nagyítással ---
        node = "t-illesztett"
        open_editor("tablak", node)
        before = edges(node)
        last = rect(".tn-colstrip th:last-child")
        frm = (last["r"] - 2, last["t"] + last["h"] / 2)
        r = drag(node, frm, (frm[0] + 80, frm[1]))
        flush(node, r, "illesztett: utolsó oszlop kifelé (+80)")
        check(len({e["zoom"] for e in r[0] + [r[1]]} | {before["zoom"]}) == 1, "illesztett: a nagyítás állandó (%s)" % before["zoom"])
        edge = rect(".tn-colstrip th:last-child")["r"]
        check(abs(edge - (frm[0] + 80 + 2)) <= 1.5, "illesztett: az oszlop széle a mutató alatt (%.1f px)" % (edge - frm[0] - 82))
        with open(os.path.join(shots, "t-illesztett-huzva.png"), "wb") as f: f.write(base64.b64decode(s.call("GET", "/screenshot")))
        s.call("POST", "/actions", ESC); time.sleep(.6)
    finally:
        s.close()
    print("\n%d hiba" % len(faults) if faults else "\nMinden rendben.")
    sys.exit(1 if faults else 0)


if __name__ == "__main__":
    main()
