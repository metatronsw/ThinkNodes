#!/usr/bin/env python3
"""Próbalapok a dobozok szövegének és görgetősávjának összevetéséhez (projects/test/dobozszoveg): `fajlok` (minden
szöveges fájltípus, rövid és görgethető, mentett görgetéssel is) és `dobozok` (sima doboz, minden igazítással és
Markdownnal). A chrome-doboz-szoveg.mjs és a safari-doboz-szoveg.py ezeken mér; minden futás a kiinduló állapotot írja vissza.
Futtatás: python3 Tests/Perf/make-dobozszoveg.py
"""
import json, os, uuid

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", "projects", "test", "dobozszoveg"))
media = {}

MD = """# Főcím a lapon

Rövid bevezető **félkövér**, *dőlt* és `kód` résszel, amely biztosan több sorba tördelődik a doboz szélességében.

## Második szint

- első pont
- második pont, hosszabb szöveggel, hogy a sor végén tördelődjön
  - beágyazott pont
1. számozott
2. sor

> Idézet egy sorban.

```swift
let ertek = 42
print(ertek)
```

| Név | Érték |
|---|---|
| alfa | 1 |
| béta | 2 |

Záró bekezdés a végén.
"""
MD_SHORT = "# Cím\n\nEgy rövid bekezdés **kiemeléssel**.\n\n- egy\n- kettő\n"
MD_PLAIN = "Sima szöveg jelölés nélkül, amely két sorban fér el a doboz szélességében.\n\nMásodik bekezdés.\n"
JSON_SHORT = json.dumps({"nev": "ThinkNodes", "port": 8888, "aktiv": True}, ensure_ascii=False, indent=2) + "\n"
JSON_LONG = json.dumps({"projekt": "Próba", "elemek": [{"id": i, "nev": "Elem %d" % i, "leiras": "Hosszabb leírás a(z) %d. elemhez, hogy a sor a dobozban tördelődjön" % i, "aktiv": i % 2 == 0, "ertek": i * 1.5} for i in range(1, 25)]}, ensure_ascii=False, indent=2) + "\n"
SWIFT = "import Foundation\n\n/// Próbatípus.\nstruct Proba {\n    let nev: String\n    var ertek = 42\n\n    func leiras() -> String {\n        // megjegyzés\n        return \"\\(nev): \\(ertek)\"\n    }\n}\n\n" * 5
TXT_SHORT = "Egyszerű szövegfájl.\nKét sorral.\n"
TXT_LONG = "\n".join("%d. sor: az egyszerű szövegfájl hosszabb sora, amely a doboz szélén tördelődik." % i for i in range(1, 41)) + "\n"
CSV_SHORT = "Név,Érték\nalfa,1\nbéta,2\n"
CSV_LONG = "Nap,Hőmérséklet,Szél,Megjegyzés\n" + "".join("%d,%d,%d,borult idő\n" % (i, 10 + i % 9, i % 7) for i in range(1, 41))

CSV_HUGE = "Azonosító,Név,Érték\n" + "".join("%d,Elem %d,%d\n" % (i, i, i * 37 % 1000) for i in range(1, 2001))
MD_RICH = """Első bekezdés *dőlt szavakkal az egész sorban, hogy a tördelés is látszódjon*, majd **félkövér szavakkal az egész sorban, hogy látszódjon**.

- [x] kész feladat
- [ ] nyitott feladat ***félkövér dőlt*** szóval

1. első
   1. beágyazott
   2. második
2. utolsó

### Harmadik *dőlt* szint

Link: [ThinkNodes](https://example.com) és ~~áthúzott~~ szó.[^1]

---

#### Negyedik szint
##### Ötödik szint

> Idézet
> > beágyazott idézet **félkövérrel**

| Balra | Középre | Jobbra |
|:--|:-:|--:|
| egy | `kettő` | 3 |

    behúzott kód

[^1]: Lábjegyzet szövege.
"""
SHEET = {"id": "sh-proba", "name": "Munka1", "grid": True, "size": {"rows": 12, "cols": 4}, "header": {"rows": 1}, "cells": {}}
TABLE = {"format": "thinknodes-table", "version": 2, "id": "tbl-proba", "name": "Próba", "styles": [{}], "sheets": [SHEET]}
for c, name in enumerate(("Tétel", "Darab", "Ár", "Összeg")): SHEET["cells"]["ABCD"[c] + "1"] = {"v": name}
for r in range(2, 13): SHEET["cells"].update({"A%d" % r: {"v": "Tétel %d" % r}, "B%d" % r: {"v": r}, "C%d" % r: {"v": r * 111}, "D%d" % r: {"v": r * r * 111}})


def asset(name, text):
    with open(os.path.join(ROOT, name), "w", encoding="utf8") as f: f.write(text)
    key = "file-" + str(uuid.uuid5(uuid.NAMESPACE_URL, "dobozszoveg/" + name))
    media[key] = name
    return {"asset": key, "filename": name, "showFilename": True}


def node(i, kind, x, y, w, h, **extra):
    made = {"id": i, "type": kind, "text": "", "shape": "rounded", "fill": 2, "textCol": 1, "fontSz": 13 if kind != "box" else 16, "align": "center",
            "pos": {"x": x, "y": y}, "w": w, "h": h}
    made.update(extra)
    return made


def save(name, title, nodes, theme=1):
    data = {"schemaVersion": 3, "revision": 1, "title": title, "nodes": nodes, "edges": [], "appearance": {"theme": theme, "palette": 1}, "gridStep": 32}
    with open(os.path.join(ROOT, name + ".thnode"), "w", encoding="utf8") as f: json.dump(data, f, ensure_ascii=False, indent=1, sort_keys=True)
    print("%s: %d doboz" % (name, len(nodes)))


def main():
    os.makedirs(ROOT, exist_ok=True)
    files = [
        ("md-short", "text", "rovid.md", MD_SHORT, 320, 200, {}), ("md-plain", "text", "sima.md", MD_PLAIN, 320, 200, {}),
        ("md-long", "text", "hosszu.md", MD, 360, 260, {}), ("md-scrolled", "text", "gorgetett.md", MD, 360, 260, {"scroll": {"x": 0, "y": 180}}),
        ("md-big", "text", "nagybetus.md", MD, 420, 300, {"fontSz": 18}), ("md-full", "text", "teljes.md", MD, 420, 720, {}),
        ("json-short", "code", "rovid.json", JSON_SHORT, 320, 160, {}), ("json-long", "code", "hosszu.json", JSON_LONG, 360, 260, {}),
        ("json-scrolled", "code", "gorgetett.json", JSON_LONG, 360, 260, {"scroll": {"x": 0, "y": 300}}),
        ("swift-long", "code", "hosszu.swift", SWIFT, 400, 260, {"fontSz": 15}),
        ("swift-short", "code", "rovid.swift", "let a = 1\nprint(a)\n", 320, 120, {}),
        ("txt-short", "text", "rovid.txt", TXT_SHORT, 320, 120, {}), ("txt-long", "text", "hosszu.txt", TXT_LONG, 360, 260, {}),
        ("txt-scrolled", "text", "gorgetett.txt", TXT_LONG, 360, 260, {"scroll": {"x": 0, "y": 200}}),
        ("csv-short", "csv", "rovid.csv", CSV_SHORT, 320, 120, {}), ("csv-long", "csv", "hosszu.csv", CSV_LONG, 360, 220, {}),
    ]
    nodes = [node(i, kind, (n % 5) * 500, (n // 5) * 560 + (200 if n == 5 else 260 if n > 9 else 0), w, h, file=asset(name, text), **extra)
             for n, (i, kind, name, text, w, h, extra) in enumerate(files)]
    save("fajlok", "Fájldobozok", nodes)
    more = [
        ("rich-full", "text", "gazdag.md", MD_RICH, 420, 760, {}), ("rich-just", "text", "sorkizart.md", MD_RICH, 380, 300, {"justified": True}),
        ("rich-11", "text", "kisbetus.md", MD_RICH, 360, 300, {"fontSz": 11}), ("rich-16", "text", "nagyobb.md", MD_RICH, 460, 300, {"fontSz": 16}),
        ("raw-long", "text", "nyers.md", MD, 360, 260, {"rawText": True}), ("raw-scrolled", "text", "nyersgorg.md", MD, 360, 260, {"rawText": True, "scroll": {"x": 0, "y": 120}}),
        ("csv-huge", "csv", "oriasi.csv", CSV_HUGE, 360, 240, {}), ("csv-scrolled", "csv", "gorgetett.csv", CSV_LONG, 360, 220, {"scroll": {"x": 0, "y": 300}}),
        ("csv-wide", "csv", "szeles.csv", CSV_LONG, 220, 180, {}), ("table", "table", "tabla.table", json.dumps(TABLE, ensure_ascii=False), 380, 220, {}),
        ("txt-upper", "text", "nagy.txt", TXT_LONG, 360, 220, {"uppercase": True}), ("txt-11", "text", "kicsi.txt", TXT_LONG, 360, 220, {"fontSz": 11}),
    ]
    save("ritkabb", "Ritkább fájldobozok", [node(i, kind, (n % 4) * 560, (n // 4) * 560 + (240 if n > 3 else 0), w, h, file=asset(name, text), **extra)
         for n, (i, kind, name, text, w, h, extra) in enumerate(more)])
    # „Disable Wrap” (`noWrap`): hosszú sorok egy sorban, vízszintes sávval; mentett görgetéssel (a jobb szélen is), sáv nélkül, tabulátorral.
    wide = "\n".join("%d. sor: %s" % (i, "tördelés nélküli, ékezetes hosszú sor – " * (1 + i % 5) + "vége") for i in range(1, 41)) + "\n"
    tabs = "oszlop\tkettő\thárom\n\tbehúzva\n\t\tkétszer behúzva, hosszabb sorral, amely tördelve több sorba kerül a dobozban\nab\tcd\tef\n"
    free = [
        ("nw-txt", "text", "nw.txt", wide, 360, 260, {}), ("nw-txt-xy", "text", "nw-xy.txt", wide, 360, 260, {"scroll": {"x": 150, "y": 200}}),
        ("nw-txt-jobb", "text", "nw-jobb.txt", wide, 360, 260, {"scroll": {"x": 1400, "y": 0}}), ("nw-kicsi", "text", "nw-kicsi.txt", TXT_SHORT, 320, 120, {}),
        ("nw-csak-x", "text", "nw-csak-x.txt", wide.split("\n")[3] + "\n" + wide.split("\n")[0] + "\n", 360, 120, {"scroll": {"x": 90, "y": 0}}),
        ("nw-csak-y", "text", "nw-csak-y.txt", "rövid sor\n" * 40, 360, 200, {"scroll": {"x": 0, "y": 120}}),
        ("nw-json", "code", "nw.json", JSON_LONG, 360, 260, {"scroll": {"x": 120, "y": 300}}), ("nw-swift", "code", "nw.swift", SWIFT, 260, 260, {"fontSz": 15, "scroll": {"x": 40, "y": 60}}),
        ("nw-md", "text", "nw-nyers.md", MD, 360, 260, {"rawText": True, "scroll": {"x": 100, "y": 80}}), ("nw-md-form", "text", "nw-form.md", MD, 360, 260, {}),
        ("nw-20", "text", "nw-20.txt", wide, 420, 300, {"fontSz": 20, "scroll": {"x": 333, "y": 111}}), ("nw-11", "text", "nw-11.txt", wide, 360, 220, {"fontSz": 11, "scroll": {"x": 500, "y": 50}}),
        ("nw-tab", "text", "nw-tab.txt", tabs, 360, 160, {}), ("tab-tordelt", "text", "tab.txt", tabs, 360, 160, {"noWrap": False}),
    ]
    save("tordeles", "Tördelés nélkül", [node(i, kind, (n % 4) * 560, (n // 4) * 420, w, h, file=asset(name, text), **{"noWrap": True, **extra})
         for n, (i, kind, name, text, w, h, extra) in enumerate(free)])
    # Formázott .md tördelés nélkül, és ugyanez füzetlapon (6-os téma: WhiteBoard) a tördelt és az egyenközű szöveggel együtt.
    wide_md = MD + "\nHosszú bekezdés " + "szavakkal, **kiemeléssel** és `kóddal` " * 6 + "vége.\n\n- " + "hosszú listaelem " * 8 + "\n\n```\n" + "hosszú kódsor " * 10 + "\n```\n"
    flat = [
        ("mdnw", "text", "mdnw.md", wide_md, 360, 260, {}), ("mdnw-y", "text", "mdnw-y.md", wide_md, 360, 260, {"scroll": {"x": 0, "y": 180}}),
        ("mdnw-xy", "text", "mdnw-xy.md", wide_md, 360, 260, {"scroll": {"x": 150, "y": 420}}), ("mdnw-x", "text", "mdnw-x.md", wide_md, 360, 260, {"scroll": {"x": 220, "y": 0}}),
        ("mdnw-jobb", "text", "mdnw-jobb.md", wide_md, 360, 260, {"scroll": {"x": 5000, "y": 5000}}), ("mdnw-20", "text", "mdnw-20.md", wide_md, 420, 300, {"fontSz": 20, "scroll": {"x": 90, "y": 300}}),
        ("mdnw-rovid", "text", "mdnw-rovid.md", MD_SHORT, 320, 200, {}), ("mdnw-gazdag", "text", "mdnw-gazdag.md", MD_RICH, 420, 760, {}),
    ]
    place = lambda rows, **all: [node(i, kind, (n % 4) * 560, (n // 4) * 560, w, h, file=asset(name, text), **{**all, **extra}) for n, (i, kind, name, text, w, h, extra) in enumerate(rows)]
    save("tordeles_md", "Formázott .md tördelés nélkül", place(flat, noWrap=True))
    save("fuzet", "Füzetlap", place([
        ("f-txt", "text", "f.txt", TXT_LONG, 360, 260, {}), ("f-txt-y", "text", "f-y.txt", TXT_LONG, 360, 260, {"scroll": {"x": 0, "y": 200}}), ("f-json", "code", "f.json", JSON_LONG, 360, 260, {}),
        ("f-md", "text", "f.md", MD, 360, 260, {}), ("f-txt-20", "text", "f-20.txt", TXT_SHORT, 360, 160, {"fontSz": 20}), ("f-nw", "text", "f-nw.txt", wide, 360, 260, {"noWrap": True}),
        ("f-nw-xy", "text", "f-nw-xy.txt", wide, 360, 260, {"noWrap": True, "scroll": {"x": 150, "y": 200}}), ("f-mdnw", "text", "f-mdnw.md", wide_md, 360, 260, {"noWrap": True}),
        ("f-mdnw-xy", "text", "f-mdnw-xy.md", wide_md, 360, 260, {"noWrap": True, "scroll": {"x": 120, "y": 150}}),
    ]), theme=6)
    upper = "Nagybetűs félkövér szöveg, amely a doboz szélességében több sorba tördelődik.\n\nÁrvíztűrő tükörfúrógép."
    save("nagybetus", "Nagybetűs dobozok", [node("u-%d" % n, "box", (n % 4) * 400, (n // 4) * 320, w, h, text=upper, uppercase=True, **extra) for n, (w, h, extra) in enumerate((
        (300, 200, {}), (300, 200, {"align": "left"}), (300, 200, {"align": "right", "fontSz": 13}), (300, 240, {"align": "left", "justified": True}),
        (300, 200, {"fitText": True}), (300, 240, {"fontSz": 20}), (260, 240, {"font": 2}), (300, 240, {"font": 3})))])
    # Betűméretek: az alapvonal minden méretnél ugyanott legyen a nyugalmi képen és az élő szövegben.
    save("meretek", "Betűméretek", [node("m-%d" % size, "text", (n % 5) * 460, (n // 5) * 260, 320, 160, file=asset("m-%d.txt" % size, TXT_SHORT), fontSz=size)
         for n, size in enumerate((10, 11, 12, 13, 14, 15, 16, 17, 18, 20, 22, 24, 28, 32, 40))])
    # Gépelési próba (safari-md-gepeles.py, chrome-md-gepeles.mjs): minden feladat a saját dobozában, saját fájllal.
    typed = [("g-ures", ""), ("g-bekezdes", "Első bekezdés.\n\nMásodik **félkövér** bekezdés.\n\nHarmadik bekezdés.\n"), ("g-szokoz", "Első bekezdés.\n\nalma körte\n\nUtolsó bekezdés.\n"),
             ("g-lista", "Előtte.\n\n- első\n- második\n\nUtána.\n"), ("g-torles", "# Cím\n\nElső **félkövér** szó.\n\nMásodik bekezdés.\n"), ("g-hosszu", MD)]
    save("gepeles", "Gépelés .md dobozban", [node(i, "text", (n % 3) * 560, (n // 3) * 460, 360, 260, file=asset(i + ".md", text), fontSz=20 if i in ("g-lista", "g-szokoz") else 13) for n, (i, text) in enumerate(typed)])
    box_md = "# Címsor\nBekezdés **félkövér** és *dőlt* szóval, amely tördelődik.\n- első\n- második\n\nZárósor `kód` résszel."
    plain = "Egyszerű szöveg, amely a doboz szélességében több sorba tördelődik."
    nodes, n = [], 0
    for label, text in (("sima", plain), ("md", box_md)):
        for align in ("left", "center", "right"):
            nodes.append(node("%s-%s" % (label, align), "box", (n % 5) * 400, (n // 5) * 360, 300, 240, text=text, align=align)); n += 1
    for i, extra in (("md-just", {"justified": True, "align": "left"}), ("md-top", {"vAlign": "top"}), ("md-bottom", {"vAlign": "bottom"}),
                     ("md-fit", {"fitText": True}), ("md-github", {"github": True, "align": "left"}), ("md-github-c", {"github": True}),
                     ("md-over", {"h": 110}), ("md-upper", {"uppercase": True}), ("md-ellipse", {"shape": "ellipse"})):
        nodes.append(node(i, "box", (n % 5) * 400, (n // 5) * 360, 300, 240, text=box_md, **{k: v for k, v in extra.items() if k != "h"})); n += 1
        nodes[-1]["h"] = extra.get("h", 240)
    for i, w, h, text in (("sima-over", 300, 96, plain + " " + plain), ("egysoros-over", 200, 40, plain), ("sorok", 300, 200, "Első sor\nMásodik sor, kicsit hosszabb\n\n  behúzott sor\nUtolsó")):
        nodes.append(node(i, "box", (n % 5) * 400, (n // 5) * 360, w, h, text=text)); n += 1
    save("dobozok", "Dobozok", nodes)
    with open(os.path.join(ROOT, ".settings.json"), "w", encoding="utf8") as f: json.dump({"title": "Doboz szövege", "mediaFiles": media}, f, ensure_ascii=False, indent=1)


if __name__ == "__main__": main()
