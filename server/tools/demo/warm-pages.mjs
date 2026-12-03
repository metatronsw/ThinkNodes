// A make-demo.py után: a megadott projektek minden lapját megnyitja a szerkesztőben (Chrome, CDP), hogy elkészüljenek
// az előnézeti képek (oldaltérkép bélyegképei), a .web dobozok pillanatképei és a struktúra-konténerek tartalma.
// Előfeltétel: futó szerver a 8888-as porton (tesztmódban: a látogató admin).
// Használat (a server/ mappából): node tools/demo/warm-pages.mjs [projekt1,projekt2…]   (alapból: test,thinkdemo)
import {launch, sleep, BASE, input} from "../../Tests/Perf/chrome.mjs";
import {existsSync, readdirSync, statSync, writeFileSync} from "node:fs";

const ROOT = new URL("../../../projects/", import.meta.url).pathname;
const projects = (process.argv[2] ?? "test,thinkdemo").split(",");
// Lassabban kész lapok (élő .web, struktúra, sok doboz): tovább várunk rajtuk.
const SLOW = /liveweb|programozas|doboz-1000|animalt|liquidglass/;

function sheets(project, sub = "") {
  const dir = ROOT + project + (sub ? "/" + sub : "");
  const out = [];
  for (const name of readdirSync(dir)) {
    if (name.startsWith(".") || name.endsWith(".web")) continue;
    const full = dir + "/" + name;
    if (statSync(full).isDirectory()) out.push(...sheets(project, (sub ? sub + "/" : "") + name));
    else if (name.endsWith(".thnode")) out.push({url: `/${project}/${sub ? sub + "/" : ""}?page=${encodeURIComponent(name.slice(0, -7))}`,
      preview: mode => dir + "/." + name.slice(0, -7) + (mode === "dark" ? ".preview-dark.svg" : ".preview.svg")});
  }
  return out;
}

// .web képek. Szkript nélküli .web mappa: a valódi oldalról Chrome-képernyőkép kerül a mappába (preview.png – a szerver
// ezt mutatja a dobozon és az exportban). Élő .web doboz: pillanatkép (a panel fényképezőgép gombjának megfelelője),
// a doboz `webSnapshot` mezőjébe; a mérőfelülettel (`tnPerf.webProbe`) hívva.
const LIVE = [{url: "/test/?page=liveweb", ids: ["web-live"]}];
function webFolders(project, sub = "") {
  const dir = ROOT + project + (sub ? "/" + sub : ""), out = [];
  for (const name of readdirSync(dir)) {
    if (name.startsWith(".") || !statSync(dir + "/" + name).isDirectory()) continue;
    const rel = (sub ? sub + "/" : "") + name;
    if (name.endsWith(".web")) out.push({dir: dir + "/" + name, url: `/${project}/${rel}/index.html`});
    else out.push(...webFolders(project, rel));
  }
  return out;
}
async function webImages(chrome) {
  await chrome.send("Emulation.setEmulatedMedia", {features: [{name: "prefers-color-scheme", value: "light"}]});
  for (const project of projects) for (const web of webFolders(project)) {
    const files = readdirSync(web.dir);
    if (files.some(f => f.endsWith(".js")) || files.some(f => /^preview\./.test(f))) continue;
    await chrome.send("Emulation.setDeviceMetricsOverride", {width: 920, height: 800, deviceScaleFactor: 1, mobile: false});
    await chrome.open(BASE + web.url, "document.readyState === 'complete'");
    await sleep(800);
    const data = (await chrome.send("Page.captureScreenshot", {format: "png"})).result?.data;
    writeFileSync(web.dir + "/preview.png", Buffer.from(data, "base64"));
    console.log("előnézeti kép:", web.url);
  }
  await chrome.send("Emulation.clearDeviceMetricsOverride");
  // A próba-Chrome alapból kikapcsolja a CSP-t; az élő ablak homokozója (CSP sandbox) nélküle nem indul.
  await chrome.send("Page.setBypassCSP", {enabled: false});
  for (const page of LIVE) {
    await chrome.open(BASE + page.url + "&tnPerf=" + encodeURIComponent('{"webProbe":true}'), "!!window.__webProbe");
    for (const id of page.ids) {
      // Az élő ablak csak a kijelölt (vagy aktív) dobozon indul: kattintás a doboz közepére.
      const at = await chrome.js(`(r => r && {x: r.x + r.width / 2, y: r.y + r.height / 2})(document.querySelector('g[data-node=${JSON.stringify(id)}] rect.node-surface')?.getBoundingClientRect())`);
      if (at) { await input(chrome).click(at.x, at.y); }
      let state = null;
      for (let i = 0; i < 40 && state !== "ready"; i++) { await sleep(500); state = await chrome.js(`window.__webProbe.states()[${JSON.stringify(id)}]?.state ?? null`); }
      const version = state === "ready" ? await chrome.js(`window.__webProbe.takeSnapshot(${JSON.stringify(id)})`) : null;
      console.log("pillanatkép:", page.url, id, version ?? "nem készült el (" + state + ")");
      // A doboz új mezőjét (`webSnapshot`) a szerkesztő késleltetve menti: a lap bezárása előtt kivárjuk.
      if (version) await sleep(5000);
    }
  }
}

// Az előnézet a megnyitó böngésző módjában (világos / sötét) készül: mindkét módban végigmegy, de csak ott, ahol még hiányzik.
const chrome = await launch({width: 1440, height: 900});
try {
  for (const mode of ["light", "dark"]) {
  await chrome.send("Emulation.setEmulatedMedia", {features: [{name: "prefers-color-scheme", value: mode}]});
  for (const project of projects) for (const {url, preview} of sheets(project)) {
    if (existsSync(preview(mode))) continue;
    const t0 = Date.now();
    await chrome.open(BASE + url, "document.querySelectorAll('[data-node]').length > 0");
    await sleep(SLOW.test(url) ? 9000 : Number(process.env.TN_WAIT ?? 3500));
    console.log(mode, url, Math.round((Date.now() - t0) / 100) / 10 + " s");
  }
  }
  await webImages(chrome);
} finally {
  await chrome.close();
}
