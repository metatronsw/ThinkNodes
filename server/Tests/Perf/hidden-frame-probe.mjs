// Rejtett generáló iframe (Public/web-snapshot.js capturePage): melyik elrejtési módban fut teljes ütemben a .web oldal
// képkockája (rAF) Chrome-ban. Futtatás a server/ mappából, tesztmódú szerverrel: node Tests/Perf/hidden-frame-probe.mjs
import {launch, sleep, openEditor} from "./chrome.mjs";
const chrome = await launch();
const js = chrome.js;
try {
  await openEditor(chrome, "web-live", `?tnPerf={"renderer":"dom"}`, 1000);
  await js(`(() => { window.__src = new Map(); addEventListener("message", e => { if (e.data?.probe) __src.set(e.source, e.data); });
    window.__hidden = {};
    const make = (name, style, own = false) => { const f = document.createElement("iframe"); f.setAttribute("sandbox", "allow-scripts"); f.src = "/web-live/animalt.web/";
      Object.assign(f.style, {width: "360px", height: "240px", border: "0", pointerEvents: "none"}); const box = document.createElement("div");
      Object.assign(box.style, {position: "fixed", left: "200px", top: "200px", pointerEvents: "none", ...style}); box.appendChild(f);
      if (own) Object.assign(f.style, {position: "fixed", left: "200px", top: "200px", opacity: "0", zIndex: "-1"}); document.body.appendChild(box); __hidden[name] = f; };
    make("opacity 0, z -1 (mostani)", {opacity: "0", zIndex: "-1"});
    make("opacity 0", {opacity: "0"});
    make("opacity 0.01, z -1", {opacity: "0.01", zIndex: "-1"});
    make("z -1, átlátszatlan (takarva)", {zIndex: "-1"});
    make("clip-path inset 100%", {clipPath: "inset(0 0 100% 0)"});
    make("1×1 px ablak, overflow hidden", {width: "1px", height: "1px", overflow: "hidden", opacity: "0.01"});
    make("iframe saját opacity 0, z -1 (a web-snapshot.js változata)", {}, true);
    make("látható (összevetés)", {left: "900px", zIndex: "2147483647"});
    return 1; })()`);
  await sleep(3000);
  const sample = () => js(`Object.fromEntries(Object.entries(__hidden).map(([n, f]) => { const d = __src.get(f.contentWindow); return [n, d ? d.frames : null]; }))`);
  const a = await sample(); await sleep(3000); const b = await sample();
  for (const name of Object.keys(a)) console.log("  " + name.padEnd(34), a[name] === null || b[name] === null ? "nem jelentett" : Math.round((b[name] - a[name]) / 3) + " képkocka / mp");
} finally { await chrome.close?.(); }
