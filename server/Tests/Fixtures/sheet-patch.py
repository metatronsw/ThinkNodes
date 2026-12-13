# A közös tesztesetek előállítása: python3 Tests/Fixtures/sheet-patch.py Tests/Fixtures/sheet-patch.json
# Lap előtte / utána és a várt különbség; a várt különbséget ez a szkript a két megvalósítástól (WorksheetPatch.swift,
# Public/sheet-patch.js) függetlenül számolja.
import json, copy, sys

def box(id, x, y, text="Doboz", **more):
    node = {"id": id, "type": "box", "text": text, "pos": {"x": x, "y": y}, "w": 176, "h": 80, "shape": "rounded",
            "fill": 4, "textCol": 0, "fontSz": 16, "align": "center"}
    node.update(more)
    return node

def wire(id, source, target, **more):
    edge = {"id": id, "type": "straight", "appearance": "plain", "endArrow": True, "source": source, "target": {"node": target}}
    edge.update(more)
    return edge

def sheet(nodes, edges, **more):
    result = {"appearance": {"palette": 1, "theme": 1}, "gridStep": 32, "revision": 7, "schemaVersion": 3, "title": "Lap",
              "nodes": nodes, "edges": edges}
    result.update(more)
    return result

RESERVED = {"nodes", "edges", "revision", "resetRevision", "schemaVersion", "creator", "instances"}

def expand(document):
    """A példányok kibontása (a lapfájlban a közös rész egyszer áll)."""
    own = ["id", "pos", "parent", "locked", "elevated", "tags", "comment", "instance", "no"]
    groups = {item["id"]: {k: v for k, v in item.items() if k not in own} for item in document.get("instances", [])}
    nodes = []
    for node in document["nodes"]:
        if "instance" not in node: nodes.append(node); continue
        full = copy.deepcopy(groups[node["instance"]])
        for key in own:
            if key in node: full[key] = node[key]
        nodes.append(full)
    return nodes

def changes(old, new):
    before = {item["id"]: item for item in old}
    order = [item["id"] for item in new]
    changed = [item for item in new if before.get(item["id"]) != item]
    removed = [item["id"] for item in old if item["id"] not in order]
    implied = [item["id"] for item in old if item["id"] in order] + [id for id in order if id not in before]
    return changed, removed, (None if implied == order else order)

def diff(old, new):
    patch = {}
    header = lambda s: {k: v for k, v in s.items() if k not in RESERVED}
    if header(old) != header(new): patch["sheet"] = header(new)
    for kind, removedKey, orderKey, a, b in (("nodes", "removedNodes", "nodeOrder", expand(old), expand(new)),
                                             ("edges", "removedEdges", "edgeOrder", old["edges"], new["edges"])):
        changed, removed, order = changes(a, b)
        if changed: patch[kind] = changed
        if removed: patch[removedKey] = removed
        if order: patch[orderKey] = order
    return patch

A, B, C = box("a", 0, 0, "Első"), box("b", 320, 0, "Második"), box("c", 640, 0, "Harmadik")
E1, E2 = wire("e1", "a", "b", label="felirat"), wire("e2", "b", "c", color=4)
base = sheet([A, B, C], [E1, E2])
cases = []
def case(name, after):
    cases.append({"name": name, "before": base, "after": after, "patch": diff(base, after)})

case("nincs változás", copy.deepcopy(base))
case("egy doboz elmozdult", sheet([A, box("b", 352, 96, "Második"), C], [E1, E2]))
case("doboz szövege és mérete változott", sheet([box("a", 0, 0, "# Cím\n\nÚj **szöveg**", w=240, h=120), B, C], [E1, E2]))
case("doboz és vonala törölve", sheet([A, B], [E1]))
case("új doboz és új vonal a végére", sheet([A, B, C, box("d", 960, 0, "Negyedik")], [E1, E2, wire("e3", "c", "d")]))
case("a lap címe és háttere", sheet([A, B, C], [E1, E2], title="Új cím", background="#101820"))
case("a lap szövege", sheet([A, B, C], [E1, E2], text="A lap leírása.", textJustified=True))
case("megjelenés és rács", {**sheet([A, B, C], [E1, E2]), "appearance": {"palette": 2, "theme": 1}, "gridStep": 16})
case("dobozok sorrendje változott", sheet([A, C, B], [E1, E2]))
case("vonalak sorrendje változott", sheet([A, B, C], [E2, E1]))
case("új doboz a sor közepére", sheet([A, box("d", 160, 160, "Közé"), B, C], [E1, E2]))
case("vonal átkötve és átszínezve", sheet([A, B, C], [E1, wire("e2", "a", "c", color=2, startArrow=True)]))
case("vegyes: módosítás, törlés, új elem", sheet([box("a", 16, 16, "Első"), C, box("d", 0, 320, "Új")],
                                                   [wire("e4", "a", "d"), wire("e5", "d", "c", type="arc")]))
case("minden törölve", sheet([], []))
# Példányok: a lapfájlban a közös rész egyszer áll, a módosításban minden doboz teljes.
shared = {"type": "box", "text": "Szerver", "w": 176, "h": 80, "shape": "rounded", "fill": 4, "textCol": 0, "fontSz": 16, "align": "center"}
def instanced(text, x2):
    return sheet([{"type": "box", "id": "p1", "pos": {"x": 0, "y": 200}, "instance": "g1", "no": 1},
                  {"type": "box", "id": "p2", "pos": {"x": x2, "y": 200}, "instance": "g1", "no": 2}, A], [],
                 instances=[{**shared, "text": text, "id": "g1", "pos": {"x": 0, "y": 0}}])
cases.append({"name": "példányok közös szövege változott", "before": instanced("Szerver", 300), "after": instanced("Kiszolgáló", 300),
              "patch": diff(instanced("Szerver", 300), instanced("Kiszolgáló", 300))})
cases.append({"name": "egy példány elmozdult", "before": instanced("Szerver", 300), "after": instanced("Szerver", 420),
              "patch": diff(instanced("Szerver", 300), instanced("Szerver", 420))})
json.dump(cases, open(sys.argv[1], "w", encoding="utf8"), ensure_ascii=False, indent=1)
print(len(cases), "eset")
