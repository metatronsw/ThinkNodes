#!/usr/bin/env python3
"""Egységes futtató valódi Safarira: a perf.py forgatókönyveit, az összetett pásztázást
(safari-pan.py) és az üresjárati CPU-mérést (safari-idle-wd.py) futtatja a mérőlapokon, és a futások mediánját JSON-ba
írja: .build/perf-results/CÍMKE-safari.json (ugyanaz a forma, mint a bench-all.mjs kimenete; összevetés: compare.mjs).

Használat: python3 -u Tests/Perf/bench-all.py CÍMKE [?query]
    TN_RUNS=2             futások száma (medián; 2 futásnál a kisebb érték)
    TN_SHEETS=p300,tabla  csak ezek a lapok (alapból: p1000, p1000-glass, LiquidGlass, tabla; a p300 csak kérésre)
    TN_ONLY=perf,pan      csak ezek a részek (perf, pan, idle)
    TN_PAN_MAX=12         húzások száma körönként az összetett pásztázásban
Előfeltétel (PERF.md): release szerver tesztmódban a mérő-adatmappával; a Safariban „Távoli automatizálás
engedélyezése”; a vezérelt Safari-ablak elöl (takart ablakban a Safari a CSS-animációt leállítja); a gépen más nem fut.
"""
import importlib.util, json, os, platform, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")   # a vezérelt Safari-ablak minden munkamenet elején előtérbe kerül (perf.Safari)
import perf

def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec); spec.loader.exec_module(module)
    return module
safari_pan, safari_idle = load("safari-pan"), load("safari-idle-wd")

label = sys.argv[1] if len(sys.argv) > 1 else "meres"
query = sys.argv[2] if len(sys.argv) > 2 else ""
runs, pan_max = int(os.environ.get("TN_RUNS", 2)), int(os.environ.get("TN_PAN_MAX", 12))
BASE = "http://localhost:8888"
# A perf.py forgatókönyvei laponként (üres halmaz: mind). A LiquidGlass lapon nincs `n00100` doboz, ott csak a nézet mozog.
VIEW = {"idle", "pan_slow", "pan_fast", "zoom_slow", "zoom_fast"}
PLAN = {
    "p300": {"perf": set(), "pan": True, "idle": True},
    "p1000": {"perf": VIEW | {"select", "move", "rectangle"}, "pan": True, "idle": True},
    "p1000-glass": {"perf": VIEW | {"select", "move", "rectangle"}, "pan": True, "idle": True},
    "LiquidGlass": {"perf": VIEW, "pan": True, "idle": True},
    "tabla": {"perf": {"table"}},
}
sheets = [name for name in (os.environ["TN_SHEETS"].split(",") if os.environ.get("TN_SHEETS") else ["p1000", "p1000-glass", "LiquidGlass", "tabla"]) if name in PLAN]
only = set(os.environ["TN_ONLY"].split(",")) if os.environ.get("TN_ONLY") else None

def flat(results):
    """A perf.py eredménye lapos mutatókká: `forgatókönyv.fps` …; a kijelölésnél a késés mediánja és maximuma."""
    out = {}
    for name, d in results.items():
        if not isinstance(d, dict): continue
        key = name.replace(":", ".")
        if "skipped" in d or "error" in d: out[key + ".skipped"] = d.get("skipped") or d.get("error"); continue
        if "frames" not in d: continue
        # 0 képkocka: a Safari ablaka takarva volt (nem fut a requestAnimationFrame) – ez nem mérés.
        if not d["frames"]: out[key + ".skipped"] = "0 képkocka: a Safari ablaka nem volt elöl"; continue
        for metric in ("fps", "max", "p95", "over25", "over50"): out[key + "." + metric] = d[metric]
        # Húzásnál (node_move, container_move) a késés lista: [lenyomás, elengedés] → következő képkocka, ms.
        lat = d.get("latency")
        if isinstance(lat, list) and len(lat) == 2: out[key + ".press"], out[key + ".release"] = lat
        elif isinstance(lat, dict) and lat: out[key + ".latency"] = lat["p50"]; out[key + ".latencyMax"] = lat["max"]
        if "selected" in d: out[key + ".selected"] = d["selected"]
        if "scrolled" in d: out[key + ".scrolled"] = d["scrolled"]
    return out

def median(values):
    numbers = sorted(v for v in values if isinstance(v, (int, float)) and not isinstance(v, bool))
    return numbers[(len(numbers) - 1) // 2] if numbers else None

def git(*args):
    try: return subprocess.run(["git", *args], capture_output=True, text=True, cwd=HERE).stdout.strip() or None
    except Exception: return None

result = {"label": label, "browser": "safari", "date": time.strftime("%Y-%m-%dT%H:%M:%S"), "query": query, "runs": runs, "panMax": pan_max,
          "commit": git("rev-parse", "--short", "HEAD"), "branch": git("rev-parse", "--abbrev-ref", "HEAD"), "dirty": bool(git("status", "--porcelain")),
          "environment": {"os": "macOS " + platform.mac_ver()[0]}, "sheets": {}, "raw": {}, "skipped": {}, "errors": []}
out_folder = os.path.join(HERE, "../../.build/perf-results")
os.makedirs(out_folder, exist_ok=True)
def save():
    with open(os.path.join(out_folder, label + "-safari.json"), "w", encoding="utf-8") as f: json.dump(result, f, ensure_ascii=False, indent=1)

started = time.time()
quiet = lambda *a, **k: None
for sheet in sheets:
    raw = result["raw"].setdefault(sheet, {})
    parts = []
    if "perf" in PLAN[sheet]: parts.append(("perf", lambda sheet=sheet: flat(perf.run(label + "-safari", BASE, sheet, set(PLAN[sheet]["perf"]), None, query))))
    if PLAN[sheet].get("pan"): parts.append(("pan", lambda sheet=sheet: safari_pan.run(sheet, 2, query, pan_max, quiet)))
    if PLAN[sheet].get("idle"): parts.append(("idle", lambda sheet=sheet: safari_idle.run(sheet, "alap,animaciok_ki", 8, 4, BASE, query.replace("?", "&", 1), quiet)))
    for name, scenario in parts:
        if only and name not in only: continue
        for run in range(1, runs + 1):
            t0 = time.time()
            try: values = scenario()
            except Exception as error:
                result["errors"].append({"sheet": sheet, "scenario": name, "run": run, "error": str(error)[:300]}); values = {}
            for key, value in values.items(): raw.setdefault(key, []).append(value)
            if name == "perf" and not result["environment"].get("userAgent"):
                try: result["environment"]["userAgent"] = json.load(open(os.path.join(out_folder, label + "-safari-" + sheet + ".json"), encoding="utf-8")).get("agent")
                except Exception: pass
            print("%s · %s · %d/%d · %.0f mp%s" % (sheet, name, run, runs, time.time() - t0, "" if values else " · HIBA"), flush=True)
            # Takart Safari-ablak: nincs képkocka, a további futás csak időtúllépésekre várna. Azonnal megáll.
            if any(isinstance(v, str) and v.startswith("0 képkocka") for v in values.values()):
                result["errors"].append({"sheet": sheet, "scenario": name, "run": run, "error": "0 képkocka: a Safari ablaka nem volt elöl"}); save()
                sys.exit("MEGSZAKÍTVA: a Safari nem rajzol képkockát (az ablaka takarva van, másik Space-en áll, vagy a kijelző alszik). Hozd előre a Safari ablakát, és indítsd újra.")
            time.sleep(2)
        sheet_out = result["sheets"].setdefault(sheet, {})
        for key, values in raw.items():
            if key.endswith(".skipped"): result["skipped"].setdefault(sheet, {})[key[:-8]] = values[0]
            else: sheet_out[key] = median(values)
        save()
result["minutes"] = round((time.time() - started) / 60, 1)
save()
print("Kész: %s-safari.json, %s perc%s" % (label, result["minutes"], ", hibák: %d" % len(result["errors"]) if result["errors"] else ""), flush=True)
