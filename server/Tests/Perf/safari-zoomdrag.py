#!/usr/bin/env python3
"""Safari: a doboz húzásának indulása közvetlenül kicsinyítés után (vagy `VÁRAKOZÁS` mp nyugalom után, összevetési alapnak).
6 húzás: 100%-ról a megadott nagyításig kicsinyít, majd azonnal megfog és húz egy dobozt. Húzásonként: lenyomás → első
képkocka, amelyen a doboz legalább 2 képponttal elmozdult / a leghosszabb képkocka (ms); „-”: a doboz nem mozdult.
Használat (tesztmódú szerver): TN_FRONT=1 python3 -u Tests/Perf/safari-zoomdrag.py LAP 'tnPerf JSON' NAGYÍTÁS VÁRAKOZÁS
PERF.md fontossági sorrend; docs/kicsinyites-akadas-plan.md „Húzás közvetlenül kicsinyítés után”."""
import os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import perf
sheet, opt, stop = sys.argv[1], sys.argv[2], float(sys.argv[3])
ZOOM = """const h=document.querySelector('.canvas-area').getBoundingClientRect(), target=arguments[0], d=arguments[1]; return (async()=>{ for(let i=0;i<80;i++){ const k=document.querySelector('.canvas-area').__zoom.k; if(d<0?k>=target:k<=target) break; __perf.wheel(h.left+h.width/2,h.top+h.height/2,d,false); await new Promise(requestAnimationFrame);} return document.querySelector('.canvas-area').__zoom.k })()"""
ARM = """const id=arguments[0], g=document.querySelector('[data-node="'+CSS.escape(id)+'"]'), z=window.__z={press:null,moved:null,max:0}; let last=performance.now(), start=null;
addEventListener('pointerdown',()=>{z.press=performance.now(); const b=g.getBoundingClientRect(); start=[b.left,b.top];},{capture:true,once:true});
const tick=()=>{const n=performance.now(); if(z.press!==null){ z.max=Math.max(z.max,n-last); const b=g.getBoundingClientRect(); if(z.moved===null&&Math.hypot(b.left-start[0],b.top-start[1])>=2) z.moved=n-z.press;} last=n; if(!z.done) requestAnimationFrame(tick)}; requestAnimationFrame(tick); return 1"""
s = perf.Safari()
try:
    s.call("POST", "/window/rect", {"x": 20, "y": 30, "width": 2520, "height": 1380})
    s.open(perf.editor_url("http://localhost:8888", sheet), opt); time.sleep(2)
    out = []
    for run in range(6):
        s.wait(ZOOM, 1.0, -30); time.sleep(1.5)
        k = s.wait(ZOOM, stop, 12)
        time.sleep(float(sys.argv[4]))
        n = s.js("return __perf.nodes('box', 12)")
        n = n[min(run + 2, len(n) - 1)]
        s.js(ARM, n["id"])
        perf.drag(s, [(n["x"], n["y"]), (n["x"] + 90, n["y"] + 60), (n["x"], n["y"])], 20, hold=0)
        time.sleep(.9)
        z = s.js("__z.done=true; return __z")
        out.append("%s/%s" % (round(z["moved"]) if z["moved"] else "-", round(z["max"])))
    print("k %.2f  indulás/leghosszabb kocka ms: %s" % (k, "  ".join(out)))
finally: s.close()
