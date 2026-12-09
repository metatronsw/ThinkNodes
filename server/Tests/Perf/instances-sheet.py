"""A példány-próbák lapja (test/peldany) kiinduló állapotban. A szerver közben ne fusson (a lapot a memóriájában tartja).
Használat: python3 Tests/Perf/instances-sheet.py [ADATMAPPA=../projects]"""
import json, os, sys
root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "projects")
folder = os.path.join(root, "test", "peldany")
os.makedirs(folder, exist_ok=True)
def box(id, x, y, text, **more):
    return {"id": id, "type": "box", "pos": {"x": x, "y": y}, "w": 176, "h": 80, "shape": "rounded", "fill": 2, "textCol": 1, "fontSz": 16, "align": "center", "text": text, **more}
group = "a" * 32
sheet = {"schemaVersion": 3, "revision": 1, "title": "Példány", "appearance": {"theme": 1, "palette": 1},
    "instances": [{**box(group, 0, 0, "Közös doboz", name="Szerver"), "fill": 9}],
    "nodes": [
        {"id": "p1", "type": "box", "instance": group, "no": 1, "pos": {"x": -400, "y": -250}},
        {"id": "p2", "type": "box", "instance": group, "no": 2, "pos": {"x": -100, "y": -250}, "comment": "tartalék gép"},
        box("sima", -400, 20, "Sima doboz"),
        box("megj", -400, 260, "Megjegyzéses", comment="ez a megjegyzés a doboz alatt"),
        box("cel", 350, 20, "Vonal célja"),
    ],
    "edges": [{"id": "e1", "source": "p2", "target": {"node": "cel"}, "type": "straight", "appearance": "plain"},
              {"id": "e2", "source": "sima", "target": {"node": "cel"}, "type": "straight", "appearance": "plain"}]}
json.dump(sheet, open(os.path.join(folder, "peldany.thnode"), "w"), ensure_ascii=False, indent=2)
settings = os.path.join(folder, ".settings.json")
if not os.path.exists(settings): json.dump({"title": "Példány dobozok"}, open(settings, "w"), ensure_ascii=False, indent=2)
print("Megírva:", os.path.normpath(folder))
