// Nagy csoport és konténer húzása valódi Chrome-ban (docs/csoport-huzasa-plan.md): a teljes nézetben (H) a konténer a
// tartalmával, majd a konténer dobozainak nagy része téglalappal kijelölve, a csoport húzása. Képkockák, lenyomás → első mozduló képkocka és
// elengedés → következő képkocka; a módosítások visszavonva (Ctrl+Z).
// Használat: node Tests/Perf/chrome-group.mjs [LAP=test/kontener/alap] [?query]
// TN_PROFILE=1: a konténer húzása alatt JS-profil (a legtöbb saját időt vivő függvények).
import {launch, sleep, input, openEditor, recorded, metrics, isMain} from "./chrome.mjs";

export async function run(sheet = "test/kontener/alap", query = "") {
  const chrome = await launch();
  const {js} = chrome;
  try {
    const io = input(chrome);
    await openEditor(chrome, sheet, query);
    const out = {};
    const there = (a, dx, dy) => [[a.x, a.y], [a.x + dx, a.y + dy], [a.x, a.y]];
    const profileStart = async () => { if (!process.env.TN_PROFILE) return; await chrome.send("Profiler.enable"); await chrome.send("Profiler.setSamplingInterval", {interval: 200}); await chrome.send("Profiler.start"); };
    const profileStop = async key => {
      if (!process.env.TN_PROFILE) return;
      const {result: {profile}} = await chrome.send("Profiler.stop");
      const self = new Map(), byId = new Map(profile.nodes.map(n => [n.id, n]));
      for (let i = 0; i < profile.samples.length; i++) {
        const f = byId.get(profile.samples[i]).callFrame, name = (f.functionName || "(anon)") + " " + f.url.split("/").pop() + ":" + (f.lineNumber + 1);
        self.set(name, (self.get(name) ?? 0) + (profile.timeDeltas[i] ?? 0) / 1000);
      }
      out[key] = [...self].sort((a, b) => b[1] - a[1]).slice(0, 25).map(([k, v]) => v.toFixed(1) + " ms  " + k).join("\n  ");
    };
    await io.key("h"); await sleep(1500);
    out.zoom = +(await js("__perf.view()")).k.toFixed(3);
    const grip = await js("__perf.container()");
    if (grip?.hit) {
      await profileStart();
      Object.assign(out, metrics("container", await recorded(chrome, () => io.drag(there(grip, 160, 90), 30), {latency: ["pointerdown", "pointerup"]}), {ends: true}));
      await profileStop("container.profile");
      await sleep(800); await io.key("z", ["ctrl"]); await sleep(800);
    } else out["container.skipped"] = "nincs fogható konténer";
    // Üres pont a vásznon (a teljes nézetben a konténer fölött), hogy a billentyűzet a vásznon legyen.
    const area = await js("__perf.area()");
    const empty = (await js("__perf.emptyPoint()")) ?? {x: area.left + 40, y: area.top + 120};
    await io.click(empty.x, empty.y); await sleep(300);
    // Téglalapos kijelölés (Alt + húzás) a konténer fölötti üres pontból a konténer tartalmának nagy részén át.
    const box = await js("__perf.container()");
    if (box) {
      const from = [box.cx - box.w / 2 + 10, box.cy - box.h / 2 - 20], to = [box.cx + box.w * .3, box.cy + box.h / 2 - 20];
      await io.down("Alt"); await io.drag([from, to], 20); await io.up("Alt"); await sleep(600);
    }
    out["group.selected"] = await js("__perf.selectedCount()");
    const point = await js("__perf.selectedPoint()");
    if (point && out["group.selected"] > 1) {
      await profileStart();
      Object.assign(out, metrics("group", await recorded(chrome, () => io.drag(there(point, 160, 90), 30), {latency: ["pointerdown", "pointerup"]}), {ends: true}));
      await profileStop("group.profile");
      await sleep(800); await io.key("z", ["ctrl"]); await sleep(800);
    } else out["group.skipped"] = "nincs kijelölt csoport";
    await io.key("Escape");
    return out;
  } finally {
    await chrome.close();
  }
}

if (isMain(import.meta)) {
  const [sheet, query] = process.argv.slice(2);
  const out = await run(sheet, query);
  for (const [key, value] of Object.entries(out)) console.log(key.padEnd(28), value);
}
