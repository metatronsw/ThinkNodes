#!/usr/bin/env python3
"""Safari: téglalappal kijelölt csoport húzása. Húzásonként: fps, p50 / p95 / leghosszabb képkocka, indulás (lenyomás →
elmozdulás; 120 ms szándékos lenyomva tartással együtt), a húzókép megjelenése, rajzolásszámlálók.
Használat (tesztmódú szerver): TN_FRONT=1 python3 -u Tests/Perf/safari-group.py LAP 'tnPerf JSON' NAGYÍTÁS HÚZÁSOK
TN_SAMPLE=fájl: a második húzás alatt `sample` a WebContent folyamatról. docs/csoport-huzasa-plan.md (2026-12-15)."""
import sys, time, os, subprocess, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import perf
sheet, opt, stop, count = sys.argv[1], sys.argv[2], float(sys.argv[3]), int(sys.argv[4]); sample = os.environ.get("TN_SAMPLE")
ZOOM = """const h=document.querySelector('.canvas-area').getBoundingClientRect(), target=arguments[0], d=arguments[1]; return (async()=>{ for(let i=0;i<80;i++){ const k=document.querySelector('.canvas-area').__zoom.k; if(d<0?k>=target:k<=target) break; __perf.wheel(h.left+h.width/2,h.top+h.height/2,d,false); await new Promise(requestAnimationFrame);} return document.querySelector('.canvas-area').__zoom.k })()"""
ARM = """const id=arguments[0], g=document.querySelector('[data-node="'+CSS.escape(id)+'"]'), z=window.__z={press:null,moved:null,max:0}; let last=performance.now(), start=null;
addEventListener('pointerdown',()=>{z.press=performance.now(); const b=g.getBoundingClientRect(); start=[b.left,b.top];},{capture:true,once:true});
const tick=()=>{const n=performance.now(); if(z.press!==null){ z.max=Math.max(z.max,n-last); const b=g.getBoundingClientRect(); if(!z.ghost&&document.querySelector('.drag-ghost')) z.ghost=n-z.press; if(z.moved===null&&z.ghost) z.moved=n-z.press; if(z.moved===null&&Math.hypot(b.left-start[0],b.top-start[1])>=2) z.moved=n-z.press;} last=n; if(!z.done) requestAnimationFrame(tick)}; requestAnimationFrame(tick); return 1"""
def webpid(s):
    s.js("const e=performance.now()+1200; while(performance.now()<e); return 1")
    rows = [l.split(None, 2) for l in subprocess.run(["ps", "-axo", "pid,pcpu,comm"], capture_output=True, text=True).stdout.splitlines() if "com.apple.WebKit.WebContent" in l]
    return max(rows, key=lambda r: float(r[1]))[0]
s = perf.Safari()
try:
    s.call("POST", "/window/rect", {"x": 20, "y": 30, "width": 2520, "height": 1380})
    s.open(perf.editor_url("http://localhost:8888", sheet), opt); time.sleep(2)
    s.wait(ZOOM, stop, -30); s.wait(ZOOM, stop, 12); time.sleep(1.5)
    a = s.js("const b=document.querySelector('.canvas-area').getBoundingClientRect(); return [b.left,b.top,b.right,b.bottom]")
    p = s.js("return __perf.emptyPoint()"); end = (a[2]-60, a[3]-60)
    perf.drag(s, [(p["x"], p["y"]), end], 15, perf.ALT); time.sleep(1.2)
    info = s.js("return {k: document.querySelector('.canvas-area').__zoom.k, db: document.querySelectorAll('[data-node].own-selected').length, vonal: document.querySelectorAll('g.wire.own-selected, g.wire.selected').length}")
    print("kijelölt", info, flush=True)
    for i in range(count):
        n = s.js("""const c=document.querySelector('.canvas-area').getBoundingClientRect(); for(const g of document.querySelectorAll('[data-node][data-type="box"].own-selected')){const b=(g.querySelector('.node-surface')??g).getBoundingClientRect(),x=b.left+b.width/2,y=b.top+b.height/2; if(x<c.left+300||x>c.right-700||y<c.top+200||y>c.bottom-400)continue; if(__perf.ownerId(document.elementFromPoint(x,y))===g.dataset.node) return {id:g.dataset.node,x:Math.round(x),y:Math.round(y)}} return null""")
        if not n: print("nincs fogható tag"); break
        s.js(ARM, n["id"]); proc = None
        if sample and i == 1: proc = subprocess.Popen(["sample", webpid(s), "6", "1", "-file", sample], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); time.sleep(1.5)
        r = perf.recorded(s, lambda: perf.drag(s, [(n["x"], n["y"]), (n["x"]+300, n["y"]+180), (n["x"], n["y"])], 60), 1.0)
        z = s.js("__z.done=true; return __z")
        if i == 0 and os.environ.get("TN_RAW"): print(json.dumps(r)[:1500])
        print("  fps", r.get("fps"), "p50", r.get("p50"), "p95", r.get("p95"), "max", r.get("max"), "indulás", round(z["moved"]) if z["moved"] else None, "húzókép", round(z["ghost"]) if z.get("ghost") else None, {k: v for k, v in (r.get("counters") or r.get("counts") or {}).items()}, flush=True)
        if proc: proc.wait()
        time.sleep(.8)
finally: s.close()
