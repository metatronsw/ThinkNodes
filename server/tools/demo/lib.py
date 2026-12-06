"""Közös segédek a bemutató- és tesztprojektek előállításához (tools/demo/make-demo.py).

A munkalap formátuma: docs/node-types.md, Sources/ThinkRender/DrawingModel.swift. A doboz `pos` mezője a doboz KÖZEPE.
"""
import hashlib, json, math, os, shutil, uuid

NS = uuid.UUID("6f1f5c1e-7d1a-4c35-9a3e-2f4f0c0de001")
CREATED = 818000000.0


def asset_uuid(key):
    return str(uuid.uuid5(NS, key))


def text_height(text, w, fs=16, pad=30):
    """Becsült magasság a markdown szöveghez (a doboz ne vágja le)."""
    lines = 0.0
    usable = max(40, w - 28)
    for para in text.split("\n"):
        size = fs
        stripped = para.lstrip()
        if stripped.startswith("# "): size = fs * 1.6
        elif stripped.startswith("## "): size = fs * 1.3
        elif stripped.startswith("### "): size = fs * 1.15
        plain = stripped.lstrip("#>-*0123456789. ").replace("**", "").replace("`", "")
        if not plain:
            lines += 0.6
            continue
        per = max(1, usable / (size * 0.56))
        lines += math.ceil(len(plain) / per) * size / fs
    return round(lines * fs * 1.42 + pad)


class Sheet:
    def __init__(self, name, title, theme=1, palette=1, text=None, background=None):
        self.name, self.title = name, title
        self.appearance = {"theme": theme, "palette": palette}
        self.text, self.background = text, background
        self.nodes, self.edges = [], []
        self._ids = set()
        self._edge = 0

    # --- dobozok ---
    def add(self, node):
        import re
        assert node["id"] not in self._ids, node["id"]
        assert re.fullmatch(r"[a-z0-9-]{1,64}", node["id"]), "érvénytelen azonosító: " + node["id"]
        if node["type"] == "junction": assert 4 <= node["w"] <= 128, node["id"]
        else: assert 64 <= node["w"] <= 4096 and 40 <= node["h"] <= 4096, (node["id"], node["w"], node["h"])
        self._ids.add(node["id"])
        self.nodes.append(node)
        return node["id"]

    def box(self, id, x, y, w, h=None, text="", fill=2, textCol=1, fs=16, shape="rounded", align="center", **kw):
        if h is None:
            h = text_height(text, w, fs)
        node = {"id": id, "type": "box", "text": text, "pos": {"x": x, "y": y}, "w": w, "h": h, "shape": shape,
                "fill": fill, "textCol": textCol, "fontSz": fs, "align": align}
        node.update({k: v for k, v in kw.items() if v is not None})
        return self.add(node)

    def heading(self, id, x, y, w, text, fill=4, textCol=0, fs=18, **kw):
        return self.box(id, x, y, w, None, text, fill=fill, textCol=textCol, fs=fs, elevated=True, **kw)

    def note(self, id, x, y, w, text, targets=(), fill=18, fs=14, h=None, wire="straight", color=3, **kw):
        """Magyarázó cetli: balra zárt szöveg, szaggatott nyíllal a magyarázott elemekre."""
        self.box(id, x, y, w, h, text, fill=fill, fs=fs, align="left", **kw)
        for target in targets:
            if isinstance(target, dict):
                self.edge(id, target, type=wire, appearance="dashed", color=color)
            else:
                self.wire(id, target, type=wire, appearance="dashed", color=color)
        return id

    def junction(self, id, x, y, size=14, fill=3, text="", angle=None):
        node = {"id": id, "type": "junction", "text": text, "pos": {"x": x, "y": y}, "w": size, "h": size,
                "shape": "ellipse", "fill": fill, "textCol": 1, "fontSz": 14, "align": "center"}
        if angle is not None: node["angle"] = angle
        return self.add(node)

    def file(self, id, type, asset, filename, x, y, w, h, show=True, text="", **kw):
        f = {"asset": asset, "filename": filename, "showFilename": show}
        if type in ("image", "audio") and "." in asset:
            f["fileExtension"] = asset.rsplit(".", 1)[1]
            if type == "image": f["filename"] = filename.rsplit(".", 1)[0]
        node = {"id": id, "type": type, "text": text, "file": f, "pos": {"x": x, "y": y}, "w": w, "h": h,
                "shape": "rounded", "fill": 2, "textCol": 1, "fontSz": 13, "align": "center"}
        node.update({k: v for k, v in kw.items() if v is not None})
        return self.add(node)

    def link(self, id, x, y, w, h, kind, target, text="", **kw):
        node = {"id": id, "type": "preview", "text": text, "link": {"kind": kind, "target": target},
                "pos": {"x": x, "y": y}, "w": w, "h": h, "shape": "rectangle", "fill": 2, "textCol": 1, "fontSz": 16,
                "align": "center"}
        node.update({k: v for k, v in kw.items() if v is not None})
        return self.add(node)

    def chart(self, id, x, y, w, h, kind, values=None, labels=None, **kw):
        chart = {"kind": kind}
        if values is not None: chart["values"] = values
        if labels is not None: chart["labels"] = labels
        node = {"id": id, "type": "chart", "text": "", "chart": chart, "pos": {"x": x, "y": y}, "w": w, "h": h,
                "shape": "rounded", "fill": 2, "textCol": 1, "fontSz": 13, "align": "center"}
        node.update(kw)
        return self.add(node)

    # --- vonalak ---
    def edge(self, source, target, **kw):
        """Általános vonal: a forrás és a cél lehet doboz-azonosító vagy {'x':..,'y':..} szabad pont."""
        self._edge += 1
        edge = {"id": "w%03d" % self._edge, "type": "straight", "appearance": "plain", "endArrow": True}
        if isinstance(source, dict): edge["srcPt"] = source
        else: edge["source"] = source
        edge["target"] = {"point": target} if isinstance(target, dict) else {"node": target}
        edge.update({k: v for k, v in kw.items() if v is not None})
        self.edges.append(edge)
        return edge["id"]

    def wire(self, a, b, **kw):
        return self.edge(a, b, **kw)

    def document(self, creator="admin"):
        doc = {"schemaVersion": 3, "revision": 1, "title": self.title, "creator": creator, "appearance": self.appearance,
               "gridStep": 32, "nodes": self.nodes, "edges": self.edges}
        if self.text: doc["text"] = self.text
        if self.background is not None: doc["background"] = self.background
        return doc


class Folder:
    """Projekt vagy almappa: lapok, fájlok (mediaFiles), megjelenített név."""

    def __init__(self, project, path, title):
        self.project, self.path, self.title = project, path, title  # path: a projekt utáni rész ("" = gyökér)
        self.sheets, self.files, self.media = [], {}, {}

    @property
    def directory(self):
        return os.path.join(self.project.root, *([self.path] if self.path else []))

    def sheet(self, *args, **kw):
        s = Sheet(*args, **kw)
        self.sheets.append(s)
        return s

    def add_file(self, filename, data, media=False):
        """Fájl a mappába; a visszaadott azonosító a doboz `file.asset` mezője."""
        if isinstance(data, str): data = data.encode("utf-8")
        self.files[filename] = data
        key = self.project.name + "/" + self.path + "/" + filename
        if media:
            asset = asset_uuid(key) + "." + filename.rsplit(".", 1)[1].lower()
        else:
            asset = "file-" + asset_uuid(key)
        self.media[asset] = filename
        return asset

    def add_web(self, name, files):
        """.web mappa (név.web) a megadott fájlokkal (relatív útvonal → tartalom)."""
        self.files.setdefault("__web__", {})[name] = files
        return (self.path + "/" if self.path else "") + name + ".web"


class Project:
    def __init__(self, root_dir, name, title, owner="admin", guest=True):
        self.root_dir, self.name, self.title, self.owner, self.guest = root_dir, name, title, owner, guest
        self.folders = []
        self.main = {}

    @property
    def root(self):
        return os.path.join(self.root_dir, self.name)

    def folder(self, path, title):
        f = Folder(self, path, title)
        self.folders.append(f)
        return f

    def kept_folders(self):
        """A projekt nem generált, témánkénti próbamappái (pl. test/gorgetes): az újraírás megtartja őket."""
        generated = {f.path.split("/")[0] for f in self.folders if f.path}
        if not os.path.isdir(self.root): return []
        return sorted(e for e in os.listdir(self.root) if not e.startswith(".") and not e.endswith(".web")
                      and e not in generated and os.path.isdir(os.path.join(self.root, e)))

    def write(self):
        kept, kept_pages, kept_main, parked = self.kept_folders(), {}, {}, None
        if kept:
            try:
                old = json.load(open(os.path.join(self.root, ".settings.json"), encoding="utf-8"))
            except Exception:
                old = {}
            inside = lambda key: key.split("/")[0] in kept
            kept_pages = {k: v for k, v in (old.get("worksheets") or {}).items() if "/" in k and inside(k)}
            kept_main = {k: v for k, v in (old.get("mainSheets") or {}).items() if k and inside(k)}
            parked = self.root + ".kept"
            if os.path.exists(parked): shutil.rmtree(parked)
            os.makedirs(parked)
            for name in kept: shutil.move(os.path.join(self.root, name), os.path.join(parked, name))
        if os.path.exists(self.root):
            shutil.rmtree(self.root)
        worksheets = {}
        order = 0
        for folder in self.folders:
            os.makedirs(folder.directory, exist_ok=True)
            for sheet in folder.sheets:
                with open(os.path.join(folder.directory, sheet.name + ".thnode"), "w", encoding="utf-8") as h:
                    json.dump(sheet.document(), h, ensure_ascii=False, indent=1)
                key = (folder.path + "/" if folder.path else "") + sheet.name + ".thnode"
                worksheets[key] = {"created": CREATED + order, "hidden": False}
                order += 1
            for filename, data in folder.files.items():
                if filename == "__web__":
                    for web, files in data.items():
                        for rel, content in files.items():
                            target = os.path.join(folder.directory, web + ".web", rel)
                            os.makedirs(os.path.dirname(target), exist_ok=True)
                            with open(target, "wb") as h:
                                h.write(content.encode("utf-8") if isinstance(content, str) else content)
                    continue
                with open(os.path.join(folder.directory, filename), "wb") as h:
                    h.write(data)
            if folder.path:
                settings = {"title": folder.title}
                if folder.media: settings["mediaFiles"] = folder.media
                with open(os.path.join(folder.directory, ".settings.json"), "w", encoding="utf-8") as h:
                    json.dump(settings, h, ensure_ascii=False, indent=1)
        if parked:
            for name in kept: shutil.move(os.path.join(parked, name), os.path.join(self.root, name))
            os.rmdir(parked)
            worksheets.update(kept_pages)
            self.main.update(kept_main)
        root = self.folders[0]
        settings = {"owner": self.owner, "guestReadable": self.guest, "title": self.title, "worksheets": worksheets}
        if self.main: settings["mainSheets"] = self.main
        if root.media: settings["mediaFiles"] = root.media
        with open(os.path.join(self.root, ".settings.json"), "w", encoding="utf-8") as h:
            json.dump(settings, h, ensure_ascii=False, indent=1)


# --- .web jóváhagyás (Sources/ThinkCore/WebScripts.swift ujjlenyomata) ---

def web_fingerprint(directory):
    entries = []
    for base, dirs, files in os.walk(directory):
        dirs[:] = [d for d in dirs if not d.startswith(".")]
        for name in files:
            if name.startswith("."): continue
            full = os.path.join(base, name)
            entries.append((os.path.relpath(full, directory).replace(os.sep, "/"), full))
    entries.sort()
    digest = hashlib.sha256()
    for rel, full in entries:
        digest.update((rel + "\0" + hashlib.sha256(open(full, "rb").read()).hexdigest() + "\n").encode("utf-8"))
    return digest.hexdigest()


def approve_webs(data_root, paths, by="admin", date=1796400000.0):
    """A .web mappák jóváhagyása (a szerver leállított állapotában írandó: a szerver memóriában tartja)."""
    file = os.path.join(data_root, ".web-approvals.json")
    try:
        saved = json.load(open(file))
    except Exception:
        saved = {"approved": [], "pending": []}
    # A már nem létező mappák jóváhagyása kikerül (törölt projektek).
    saved["approved"] = [a for a in saved["approved"] if os.path.isdir(os.path.join(data_root, a["path"]))]
    saved["pending"] = [p for p in saved["pending"] if os.path.isdir(os.path.join(data_root, p["path"]))]
    for path in paths:
        fp = web_fingerprint(os.path.join(data_root, path))
        saved["approved"] = [a for a in saved["approved"] if a["path"] != path and a["fingerprint"] != fp]
        saved["approved"].append({"by": by, "date": date, "fingerprint": fp, "path": path})
        saved["pending"] = [p for p in saved["pending"] if p["path"] != path]
    with open(file, "w") as h:
        json.dump(saved, h, indent=2, sort_keys=True)


# --- táblázat ---

def col_name(c):
    s = ""
    n = c + 1
    while n > 0:
        n, r = divmod(n - 1, 26)
        s = chr(65 + r) + s
    return s


def table(id, name, rows, styles=None, widths=None, header_rows=1, cells_extra=None):
    """rows: soronként a cellák listája; cella: érték, vagy {"v":..,"f":..,"s":..}."""
    cells = {}
    for r, row in enumerate(rows):
        for c, value in enumerate(row):
            if value is None or value == "": continue
            key = col_name(c) + str(r + 1)
            cells[key] = value if isinstance(value, dict) else {"v": value}
    if cells_extra: cells.update(cells_extra)
    doc = {"format": "thinknodes-table", "version": 1, "id": id, "name": name,
           "size": {"rows": len(rows), "cols": max(len(r) for r in rows)}, "grid": True,
           "header": {"rows": header_rows, "cols": 0}, "styles": styles or [{}], "cells": cells}
    if widths: doc["cols"] = {col_name(i): {"w": w} for i, w in enumerate(widths) if w}
    return json.dumps(doc, ensure_ascii=False, indent=1)


def prune_web_state(data_root):
    """A törölt projektekre mutató .web függőségek és bérletek kitakarítása (leállított szervernél)."""
    deps = os.path.join(data_root, ".web-dependencies.json")
    if os.path.exists(deps):
        data = json.load(open(deps))
        data = {k: v for k, v in data.items() if os.path.isdir(os.path.join(data_root, k))}
        json.dump(data, open(deps, "w"))
    leases = os.path.join(data_root, ".web-leases.json")
    if os.path.exists(leases):
        json.dump([], open(leases, "w"))
