// Sima doboz szövegének kifutása (fejlesztői próba, 2026-12-19): a `test/szoveg-meret` lap dobozaiban a kirajzolt sorok
// szélessége a doboz szélességéhez képest, betűméretenként. Fej nélküli WebKit (Safari motorja) vagy Chromium.
// Használat: node Tests/Perf/zz-szoveg-kifutas.mjs webkit|chromium [lap]   (tesztmódú szerverrel; PLAYWRIGHT_BROWSERS_PATH
// a WebKithez: ~/X-Code/RunTime/WebKit/browsers; a Chromiumhoz TN_CHROME = a chrome-headless-shell útvonala)
import {createRequire} from "node:module";

const require = createRequire(process.env.HOME + "/X-Code/RunTime/WebKit/package.json");
const playwright = require("playwright-core");
const engine = process.argv[2] ?? "webkit", sheet = process.argv[3] ?? "test/szoveg-meret/szoveg-meret";
const browser = engine === "webkit" ? await playwright.webkit.launch({headless: true})
  : await playwright.chromium.launch({headless: true, executablePath: process.env.TN_CHROME});
try {
  const page = await browser.newPage({viewport: {width: 1500, height: 950}, deviceScaleFactor: 2});
  // TN_MINFONT=N: a legkisebb betűméret kikényszerítve (font-zoom.js `tnPerf.minFont`): a doboz szövege felnagyítva rajzolódik.
  await page.goto("http://localhost:8888/login");
  await page.evaluate(min => { if (min) localStorage.setItem("tnPerf", JSON.stringify({minFont: min})); else localStorage.removeItem("tnPerf"); }, Number(process.env.TN_MINFONT ?? 0));
  await page.goto("http://localhost:8888/open?path=" + sheet.split("/").map(encodeURIComponent).join("/"));
  await page.waitForSelector("[data-node]", {timeout: 20000});
  await page.waitForTimeout(3000);
  const rows = await page.evaluate(() => [...document.querySelectorAll("[data-node]")].filter(g => /^b\d/.test(g.dataset.node)).map(g => {
    const surface = g.querySelector(".node-surface")?.getBoundingClientRect();
    const k = g.getScreenCTM()?.a ?? 1;
    const lines = [...g.querySelectorAll("text tspan, text")].filter(t => t.textContent.trim() && (t.tagName === "tspan" || !t.querySelector("tspan")));
    let worst = 0, outside = 0;
    for (const line of lines) {
      const b = line.getBoundingClientRect();
      worst = Math.max(worst, b.width / surface.width);
      outside = Math.max(outside, (surface.left - b.left) / k, (b.right - surface.right) / k);
    }
    const text = g.querySelector("text");
    return {id: g.dataset.node, font: text ? (text.getAttribute("transform") ?? "-") + " " + text.querySelector("tspan")?.getAttribute("font-size") : null, lines: lines.length, worst: +worst.toFixed(3), outside: +outside.toFixed(1)};
  }));
  console.log(engine + ": doboz | számított betű | sorok | a legszélesebb sor / doboz | kilógás (px)");
  for (const row of rows) console.log(row.id.padEnd(7), String(row.font).padEnd(22), String(row.lines).padStart(3), String(row.worst).padStart(6), String(row.outside).padStart(7) + (row.outside > 0.5 ? "  ← KIFUT" : ""));
  await page.screenshot({path: (process.env.TN_SHOT ?? "/tmp") + "/szoveg-" + engine + (process.env.TN_MINFONT ? "-min" + process.env.TN_MINFONT : "") + ".png"});
} finally { await browser.close(); }
