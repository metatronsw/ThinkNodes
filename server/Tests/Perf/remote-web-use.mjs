// Második résztvevő a több felhasználós méréshez: valódi Chrome megnyitja a lapot, a legelső élő .web dobozba kattint, és a
// megadott ideig 400 ms-onként kattintgat benne (a közös használat a kattintásokat a többi nézőhöz is átviszi).
//   node Tests/Perf/remote-web-use.mjs LAP [MÁSODPERC=30]      (kész: „kattintgat” sor a kimeneten)
import {launch, sleep, openEditor, input} from "./chrome.mjs";
const [sheet, seconds = "30"] = process.argv.slice(2);
const chrome = await launch(), io = input(chrome);
try {
  await openEditor(chrome, sheet, "", 6000);
  const b = await chrome.js("(() => { const b = document.querySelector('.web-live[data-live]').getBoundingClientRect(); return {x: b.left + b.width / 2, y: b.top + b.height / 2}; })()");
  await io.click(b.x, b.y); await sleep(1000);
  console.log("kattintgat");
  for (const end = Date.now() + Number(seconds) * 1000; Date.now() < end;) { await io.click(b.x, b.y); await sleep(400); }
} catch (error) { console.log("HIBA:", error.message); } finally { await chrome.close(); }
