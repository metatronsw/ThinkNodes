#!/usr/bin/env python3
"""Élő .web doboz Safariban: a szórványos, hosszú megállások okának keresése. Mérés: előtte szólni kell.
A lap órája szerint kiírja a 100 ms-nál hosszabb szüneteket és az utánuk vagy előttük lévő műveletet; közben a Safari
lapfolyamatából mintát vesz (`sample`), hogy látszódjon, mi futott a főszálon.
    TN_FRONT=1 python3 -u Tests/Perf/safari-web-stall.py nyugalom|jobb|bal [mp=40] ['tnPerf JSON'] [MINTA FÁJL]
"""
import os, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ.setdefault("TN_FRONT", "1")
from perf import Safari, editor_url, move, DOWN, UP, RIGHT_DOWN, RIGHT_UP, pause   # noqa: E402

def contents():
    rows = subprocess.run(["ps", "-axo", "pid=,time=,comm="], capture_output=True, text=True).stdout.splitlines()
    out = {}
    for row in rows:
        pid, used, name = row.split(None, 2)
        if "WebKit.WebContent" in name:
            parts = used.replace("-", ":").split(":"); out[int(pid)] = float(parts[-1]) + 60 * float(parts[-2])
    return out

def main():
    mode, seconds, options, sampled = (sys.argv[1:] + [None] * 4)[:4]
    seconds = float(seconds or 40)
    s = Safari()
    try:
        s.call("POST", "/window/rect", {"x": 20, "y": 30, "width": 1800, "height": 1100})
        s.open(editor_url(os.environ.get("TN_BASE", "http://localhost:8888"), os.environ.get("TN_SHEET", "test/flexpont/kezelo_felulet")), options)
        time.sleep(12)
        s.js("window.__t = []; (function tick(t) { __t.push(t); requestAnimationFrame(tick); })(performance.now()); return 1")
        before = contents(); time.sleep(2); after = contents()
        pid = max(after, key=lambda p: after[p] - before.get(p, 0))
        if sampled: subprocess.Popen(["/usr/bin/sample", str(pid), str(int(seconds)), "5", "-file", sampled], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        marks, start, end = [], s.js("return performance.now()"), time.time() + seconds
        right = [move(400, 860, 30), RIGHT_DOWN, pause(60), RIGHT_UP]; left = [move(400, 860, 30), DOWN, pause(60), UP]
        while time.time() < end:
            if mode == "nyugalom": time.sleep(1); continue
            for name, actions in ((("jobb", right), ("bezárás", left)) if mode == "jobb" else (("bal", left),)):
                marks.append((s.js("return performance.now()"), name)); s.pointer(actions); time.sleep(1.2)
        gaps = s.js("const t = __t; return t.slice(1).map((v, i) => [t[i], v - t[i]]).filter(g => g[0] > arguments[0] && g[1] > 100)", start)
        print("%s  %s  %d mp  lapfolyamat %d  műveletek %d  100 ms fölötti megállás %d, összesen %d ms  fókusz %s" % (mode, options or "(alap)", seconds, pid, len(marks), len(gaps), sum(g for _, g in gaps), s.js("return document.hasFocus()")), flush=True)
        for at, gap in gaps:
            last = [m for m in marks if m[0] <= at + gap]
            print("    %7.1f mp: %5d ms%s" % ((at - start) / 1000, gap, "  (%s után %d ms)" % (last[-1][1], at - last[-1][0]) if last else ""), flush=True)
        if sampled: time.sleep(6)
    finally: s.close()

if __name__ == "__main__": main()
