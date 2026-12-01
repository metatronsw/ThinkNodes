#!/usr/bin/env python3
"""Szerkezeti mérő-adatmappa a szerver oldalkészítéséhez (főoldal, oldaltérkép, lapfeloldás; PERF.md).

Sok projekt, mappa, lap és fájl – a lapok kicsik (a rajzolás itt nem számít, csak a fájlrendszer bejárása).
Használat: python3 Tests/Perf/make-structure.py CÉLMAPPA JELSZÓHASH
  - JELSZÓHASH: az „admin” fiók bcrypt hash-e (pl. `htpasswd -bnBC 4 x JELSZÓ | cut -d: -f2`).
Tartalom: `p01` … `p60` (projektenként 3 almappa × 4 lap + főlap, 10 fájl), és `nagy` (20 almappa × 19 lap +
főlap, mappánként 10 fájl: 400 lap, 200 fájl). A lapok egymásra mutató laplinkeket is kapnak.
"""
import json, os, sys, random

if len(sys.argv) != 3:
    sys.exit(__doc__)
root, password_hash = sys.argv[1], sys.argv[2]
random.seed(7)
os.makedirs(root, exist_ok=True)
json.dump({"requireLogin": False, "users": [{"name": "admin", "passwordHash": password_hash, "role": "admin"}]},
          open(os.path.join(root, ".settings.json"), "w"))

def sheet(title, links=()):
    nodes = [{"id": "n%03d" % i, "type": "box", "text": "Doboz %d" % i, "pos": {"x": (i % 6) * 220, "y": (i // 6) * 140},
              "w": 176, "h": 80, "fill": 2, "shape": "rounded"} for i in range(20)]
    for i, target in enumerate(links):
        nodes.append({"id": "l%02d" % i, "type": "box", "text": "Link", "pos": {"x": i * 220, "y": 800}, "w": 176, "h": 80,
                      "link": {"kind": "sheet", "target": target}})
    return {"schemaVersion": 3, "revision": 1, "title": title, "creator": "admin", "nodes": nodes, "edges": []}

def write_sheet(folder, name, title, links=()):
    json.dump(sheet(title, links), open(os.path.join(folder, name + ".thnode"), "w"))

def files(folder, count):
    for i in range(count):
        with open(os.path.join(folder, "fajl%02d.txt" % i), "w") as handle:
            handle.write("tartalom %d\n" % i * 20)

def project(name, folders, sheets_per_folder, files_per_folder):
    base = os.path.join(root, name)
    os.makedirs(base, exist_ok=True)
    pages, created = {}, 800000000.0
    write_sheet(base, name, name.upper(), links=["al%02d/lap01" % f for f in range(min(folders, 3))])
    pages[name + ".thnode"] = {"created": created, "hidden": False}
    files(base, files_per_folder)
    for f in range(folders):
        sub = os.path.join(base, "al%02d" % f)
        os.makedirs(sub, exist_ok=True)
        write_sheet(sub, "al%02d" % f, "Almappa %d" % f)
        pages["al%02d/al%02d.thnode" % (f, f)] = {"created": created + f, "hidden": False}
        for s in range(1, sheets_per_folder + 1):
            write_sheet(sub, "lap%02d" % s, "Lap %d.%d" % (f, s), links=["../al%02d/lap01" % ((f + 1) % folders)])
            pages["al%02d/lap%02d.thnode" % (f, s)] = {"created": created + 1000 + s, "hidden": False}
        files(sub, files_per_folder)
    json.dump({"owner": "admin", "guestReadable": True, "worksheets": pages}, open(os.path.join(base, ".settings.json"), "w"))

for p in range(1, 61):
    project("p%02d" % p, folders=3, sheets_per_folder=3, files_per_folder=10)
project("nagy", folders=20, sheets_per_folder=18, files_per_folder=10)
print("Kész:", root)
