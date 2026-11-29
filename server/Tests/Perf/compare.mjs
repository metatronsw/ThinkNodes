// Két mérés összevetése (docs/render-plan.md 0. fázis): Markdown-táblázat lapok szerint (érték, változás %-ban).
// Használat: node Tests/Perf/compare.mjs RÉGI ÚJ [chrome|safari] [szűrő]
//   pl. node Tests/Perf/compare.mjs baseline f2            (mindkét böngésző, ha van eredmény)
//       node Tests/Perf/compare.mjs baseline f2 chrome pan (csak a `pan` kezdetű mutatók)
// Egy címkével a mérés önmagában jelenik meg: node Tests/Perf/compare.mjs baseline
import {existsSync, readFileSync} from "node:fs";

const args = process.argv.slice(2);
const browsers = args.filter(a => a === "chrome" || a === "safari");
const [first, second, filter] = [...args.filter(a => !browsers.includes(a)), undefined, undefined];
const folder = new URL("../../.build/perf-results/", import.meta.url);
const read = (label, browser) => { const file = new URL(label + "-" + browser + ".json", folder); return existsSync(file) ? JSON.parse(readFileSync(file, "utf8")) : null; };
// Mutatók, amelyeknél a nagyobb a jobb; a többinél a kisebb (idő, akadás, CPU, memória).
const higher = key => /\.fps$/.test(key);
// Nem teljesítménymutató (darabszám, ellenőrző érték): változás nélkül jelenik meg.
const neutral = key => /\.(drags|selected|scrolled|typed|created|zoom|start|requests|nodes|edges|elements|canvas|longTasks)$|^dom\./.test(key);
const show = v => v == null ? "–" : typeof v === "number" ? String(Math.round(v * 10) / 10).replace(".", ",") : String(v);
const change = (key, a, b) => {
  if (typeof a !== "number" || typeof b !== "number" || neutral(key)) return "";
  if (a === b) return "0%";
  if (!a) return "új";
  const percent = (b - a) / Math.abs(a) * 100, better = higher(key) ? percent > 0 : percent < 0;
  return (percent > 0 ? "+" : "−") + Math.abs(percent).toFixed(0) + "%" + (Math.abs(percent) >= 10 ? (better ? " ✓" : " ✗") : "");
};

for (const browser of browsers.length ? browsers : ["chrome", "safari"]) {
  const a = read(first, browser), b = second ? read(second, browser) : null;
  if (!a || (second && !b)) { if (browsers.length) console.log(`Nincs eredmény: ${!a ? first : second}-${browser}.json`); continue; }
  console.log(`## ${browser === "chrome" ? "Chrome" : "Safari"}: ${first}${b ? " → " + second : ""}\n`);
  for (const [label, run] of [[first, a], ...(b ? [[second, b]] : [])])
    console.log(`- ${label}: ${run.date?.slice(0, 16).replace("T", " ")}, ${run.branch ?? ""} ${run.commit ?? ""}${run.dirty ? " (+ nem commitolt változás)" : ""}, ${run.environment?.browser ?? run.environment?.userAgent ?? ""}, ${run.runs} futás mediánja${run.query ? ", " + run.query : ""}${Object.entries(run.settings ?? {}).filter(([, v]) => v.runs !== run.runs || v.panMax !== run.panMax).map(([sheet, v]) => `; ${sheet}: ${v.runs} futás, ${v.panMax} húzás`).join("")}`);
  console.log("");
  const groups = [...Object.entries(a.sheets ?? {}).map(([sheet, values]) => [sheet, values, b?.sheets?.[sheet] ?? {}]), ...(a.server ? [["szerver", a.server, b?.server ?? {}]] : [])];
  for (const [title, before, after] of groups) {
    const keys = [...new Set([...Object.keys(before), ...Object.keys(after)])].filter(key => !filter || key.startsWith(filter));
    if (!keys.length) continue;
    console.log(`### ${title}\n`);
    console.log(b ? `| Mutató | ${first} | ${second} | Változás |\n|---|---:|---:|---:|` : `| Mutató | ${first} |\n|---|---:|`);
    for (const key of keys) console.log(b ? `| ${key} | ${show(before[key])} | ${show(after[key])} | ${change(key, before[key], after[key])} |` : `| ${key} | ${show(before[key])} |`);
    console.log("");
  }
  for (const [label, run] of [[first, a], ...(b ? [[second, b]] : [])]) {
    const skipped = Object.entries(run.skipped ?? {}).flatMap(([sheet, steps]) => Object.entries(steps).map(([step, why]) => `${sheet} · ${step}: ${why}`));
    if (skipped.length) console.log(`Kihagyva (${label}): ${skipped.join("; ")}\n`);
    if (run.errors?.length) console.log(`Hibák (${label}): ${run.errors.map(e => JSON.stringify(e)).join("; ")}\n`);
  }
}
