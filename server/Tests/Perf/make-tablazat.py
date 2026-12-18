#!/usr/bin/env python3
"""Próbalap a táblázatdoboz nézeteinek összevetéséhez (projects/test/tablazat-nezet): nyugalmi kép, kijelölt és
szerkesztett állapot képpontra egyezzen, a doboz és a rács között ne legyen hézag. A safari-tablazat.py és a
chrome-tablazat.mjs ezen mér; minden futás a kiinduló állapotot írja vissza.
Futtatás: python3 Tests/Perf/make-tablazat.py
"""
import json, os, uuid

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", "projects", "test", "tablazat-nezet"))
media = {}
letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"


def table(name, height, columns, cells=None, header=1, styles=None, **extra):
    """Egymunkalapos munkafüzet (.table, docs/munkalapok-plan.md); `extra`: a munkalap mezői (cols, rows, grid …)."""
    sheet = {"id": "sh-" + name[:20], "name": "Munka1", "grid": True, "size": {"rows": height, "cols": columns}, "cells": cells or {}}
    if header: sheet["header"] = {"rows": header}
    sheet.update(extra)
    return {"format": "thinknodes-table", "version": 2, "id": "tbl-" + name, "name": name, "styles": styles or [{}], "sheets": [sheet]}


def filled(rows, cols, header=1):
    cells = {}
    for c in range(cols): cells["%s1" % letters[c]] = {"v": "Oszlop %s" % letters[c]}
    for r in range(2, rows + 1):
        for c in range(cols):
            cells["%s%d" % (letters[c], r)] = {"v": "Tétel %d" % r} if c == 0 else {"v": (r * 37 + c * 11) % 1000}
    return cells


# Számok és képletek: összeg, átlag, szorzat; a tárolt érték is megvan (a szerver újraszámolja).
def formulas():
    cells = {"A1": {"v": "Tétel"}, "B1": {"v": "Darab"}, "C1": {"v": "Ár"}, "D1": {"v": "Összeg"}}
    total = 0
    for r in range(2, 7):
        cells["A%d" % r] = {"v": "Tétel %d" % (r - 1)}
        cells["B%d" % r] = {"v": r}
        cells["C%d" % r] = {"v": r * 125}
        cells["D%d" % r] = {"f": "B%d*C%d" % (r, r), "v": r * r * 125}
        total += r * r * 125
    cells["A7"] = {"v": "Összesen"}
    cells["B7"] = {"f": "SUM(B2:B6)", "v": 20}
    cells["D7"] = {"f": "SUM(D2:D6)", "v": total}
    return cells


def formatted():
    styles = [{}, {"b": 1}, {"i": 1, "color": "#c0392b"}, {"fill": "#fde68a"}, {"align": "center", "u": 1},
              {"fmt": {"kind": "currency", "dec": 0, "symbol": "Ft"}}, {"border": {"bottom": {"w": 2, "color": "#1d4ed8", "style": "solid"}}},
              {"o": 1, "fill": "#dbeafe"}]
    cells = {"A1": {"v": "Név"}, "B1": {"v": "Érték"}, "C1": {"v": "Megjegyzés"},
             "A2": {"v": "Félkövér", "s": 1}, "B2": {"v": 1234, "s": 5}, "C2": {"v": "dőlt piros", "s": 2},
             "A3": {"v": "Kitöltve", "s": 3}, "B3": {"v": 98765, "s": 5}, "C3": {"v": "középre", "s": 4},
             "A4": {"v": "Alsó keret", "s": 6}, "B4": {"v": 12.5}, "C4": {"v": "áthúzva", "s": 7},
             "A5": {"v": "Hosszú szöveg, ami nem fér el a cellában"}, "B5": {"v": True}, "C5": {"v": "vége"}}
    return cells, styles


def asset(name, text):
    with open(os.path.join(ROOT, name), "w", encoding="utf8") as f: f.write(text)
    key = "file-" + str(uuid.uuid5(uuid.NAMESPACE_URL, "tablazat-nezet/" + name))
    media[key] = name
    return {"asset": key, "filename": name, "showFilename": True}


def node(i, kind, x, y, w, h, **extra):
    made = {"id": i, "type": kind, "text": "", "shape": "rounded", "fill": 2, "textCol": 1, "fontSz": 13, "align": "center",
            "pos": {"x": x, "y": y}, "w": w, "h": h}
    made.update(extra)
    return made


def save(name, title, nodes, theme=1):
    data = {"schemaVersion": 3, "revision": 1, "title": title, "nodes": nodes, "edges": [], "appearance": {"theme": theme, "palette": 1}, "gridStep": 32}
    with open(os.path.join(ROOT, name + ".thnode"), "w", encoding="utf8") as f: json.dump(data, f, ensure_ascii=False, indent=1, sort_keys=True)
    print("%s: %d doboz" % (name, len(nodes)))


def main():
    os.makedirs(ROOT, exist_ok=True)
    cells, styles = formatted()
    # (azonosító, táblázat, doboz szélessége, magassága, további mezők); a méret None: a táblázat saját mérete.
    tables = [
        ("t-alap", table("alap", 6, 5, filled(6, 5)), 401, 145, {}),
        # Az új táblázat dobozának régi mérete 20-as betűvel (tableBoxProperties: sorszám × 29 + 1): hézag maradt alatta.
        ("t-uj20", table("uj20", 10, 5), 401, 291, {"fontSz": 20}),
        ("t-20", table("t20", 6, 4, filled(6, 4)), 321, 172, {"fontSz": 20}),
        ("t-gorgo", table("gorgo", 40, 9, filled(40, 9)), 400, 260, {}),
        ("t-gorgo-xy", table("gorgoxy", 40, 9, filled(40, 9)), 400, 260, {"scroll": {"x": 120, "y": 200}}),
        ("t-formazott", table("formazott", 5, 3, cells, styles=styles, cols={"A": {"w": 120}, "C": {"w": 110}}), 311, 130, {"fontSz": 16}),
        ("t-keplet", table("keplet", 7, 4, formulas()), 321, 169, {}),
        # A doboz nagyobb a táblázatnál (régi mentés): kijelöléskor a táblázat méretére kell zsugorodnia.
        ("t-tagas", table("tagas", 3, 3, filled(3, 3)), 400, 220, {}),
        ("t-sorok", table("sorok", 5, 4, filled(5, 4), rows={"2": {"h": 40}, "4": {"h": 33}}, cols={"A": {"w": 130}, "D": {"w": 57}}), 337, 170, {"fontSz": 14}),
        ("t-racs-nelkul", table("racsnelkul", 5, 3, filled(5, 3), grid=False), 241, 121, {}),
        ("t-illesztett", table("illesztett", 8, 5, filled(8, 5)), 300, 145, {"contentFit": True}),
        ("t-11", table("t11", 8, 4, filled(8, 4)), 321, 193, {"fontSz": 11}),
        # Régi mentés 16 px-es oszloppal: legalább 28 px-re rajzolódik, a tartalma („1…”) látszik.
        ("t-keskeny", table("keskeny", 4, 3, filled(4, 3), cols={"B": {"w": 16}}), 189, 97, {}),
    ]
    nodes = []
    for n, (i, doc, w, h, extra) in enumerate(tables):
        nodes.append(node(i, "table", (n % 4) * 560, (n // 4) * 480, w, h, file=asset(i + ".table", json.dumps(doc, ensure_ascii=False)), **extra))
    save("tablak", "Táblázatok nézete", nodes)
    # 200 sor fölötti táblázat (TN_SHEETS=nagy): a nyugalmi kép és a kijelölt nézet is minden sort mutat, mint a szerkesztő;
    # 300 sor fölött a kijelölt nézet csak a látható sorokat rajzolja (editor.js renderGridWindow). Eltérő sormagasságokkal.
    tall = {str(r): {"h": 40} for r in range(9, 401, 7)}
    bigs = [
        ("t-250", table("t250", 250, 4, filled(250, 4)), 400, 300, {"scroll": {"x": 0, "y": 4000}}),
        ("t-400", table("t400", 400, 4, filled(400, 4), rows=tall), 400, 300, {"scroll": {"x": 0, "y": 6000}}),
        ("t-400-20", table("t40020", 400, 4, filled(400, 4), rows=tall), 520, 400, {"fontSz": 20, "scroll": {"x": 0, "y": 9000}}),
    ]
    save("nagy", "Nagy táblázatok", [node(i, "table", n * 700, 0, w, h, file=asset(i + ".table", json.dumps(doc, ensure_ascii=False)), **extra)
         for n, (i, doc, w, h, extra) in enumerate(bigs)])
    # Kis nagyítás (TN_SHEETS=tavol, editor.js farGrid): a tartalom a betű képernyőn látszó mérete szerint tűnik el (13-as betű
    # 25%-on), helyette keret, ikon és fájlnév. A dobozok szétszórva, hogy a lap 10%-ig kicsinyíthető legyen.
    fars = [("f-08", 8), ("f-13", 13), ("f-20", 20), ("f-40", 40)]
    save("tavol", "Táblázat messziről", [node(i, "table", (n % 2) * 13000, (n // 2) * 8000, 480, 300, fontSz=size,
         file=asset(i + "-merleg-" + str(size) + ".table", json.dumps(table(i, 12, 4, filled(12, 4)), ensure_ascii=False)))
         for n, (i, size) in enumerate(fars)] + [node("f-csv", "csv", 6500, 4000, 480, 300, fontSz=13, file=asset("f-csv-lista.csv", "név,érték\nalma,1\nkörte,2\n"))])
    # Szerkesztési próbák: üres és kitöltött táblázat, ebbe gépel a safari-tablazat.py.
    edits = [
        ("e-ures", table("ures", 8, 5), 401, 193, {}),
        ("e-ures20", table("ures20", 8, 4), 321, 228, {"fontSz": 20}),
        ("e-keplet", table("ekeplet", 7, 4, formulas()), 321, 169, {}),
    ]
    save("szerkesztes", "Táblázat szerkesztése", [node(i, "table", n * 560, 0, w, h, file=asset(i + ".table", json.dumps(doc, ensure_ascii=False)), **extra)
         for n, (i, doc, w, h, extra) in enumerate(edits)])
    # CSV: az oszlopszélesség a betűk számából és a doboz betűméretéből (Rendering.swift csvGridDocument, editor.js csvDocument).
    text = "név,érték,megjegyzés\nalma,1,piros\nkörte,22,sárga\nszilva,333,kék és hosszabb szöveg\nbarack,4,\nmeggy,55555,x\n"
    csvs = [
        ("c-csv", 13, 240, 150, {}),
        ("c-csv16", 16, 300, 180, {}),
        ("c-csv-ill", 13, 300, 160, {"contentFit": True}),
        # 300 sor fölött a nyugalmi nézet külön ágon rajzolódik (editor.js csvVirtualFrom), de még szerkeszthető.
        ("c-csv400", 13, 300, 200, {}),
        # A felhasználó 420 soros, 11 oszlopos fájlja (projects/publik/report.csv) a saját dobozának betűjével, görgetve;
        # a teljes magasságú (4096) doboz is.
        ("c-report", 20, 1493, 700, {"scroll": {"x": 0, "y": 8085}}),
        ("c-report-teljes", 20, 1493, 4096, {"scroll": {"x": 0, "y": 8085}}),
    ]
    big = "név,érték,megjegyzés\n" + "".join("sor %d,%d,%s\n" % (n, n * 7, "hosszabb megjegyzés" if n % 5 == 0 else "x") for n in range(1, 401))
    report = open(os.path.join(ROOT, "..", "..", "publik", "report.csv"), encoding="utf8").read()
    save("csv", "CSV táblázat", [node(i, "csv", *({"c-report": (750, 800), "c-report-teljes": (2400, 2500)}.get(i) or (n * 560, 0)), w, h, fontSz=size, file=asset(i + ".csv", big if i == "c-csv400" else report if i.startswith("c-report") else text), **extra)
         for n, (i, size, w, h, extra) in enumerate(csvs)])
    with open(os.path.join(ROOT, ".settings.json"), "w", encoding="utf8") as f: json.dump({"title": "Táblázat nézete", "mediaFiles": media}, f, ensure_ascii=False, indent=1)


if __name__ == "__main__": main()
