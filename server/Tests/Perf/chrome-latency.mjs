// Közös szerkesztés késleltetett hálózaton, két valódi Chrome-mal (CDP): egy helyi TCP-proxy (alapból 80 ± 40 ms
// irányonként, a sorrend megmarad) áll a szerver elé, mindkét böngésző ezen át nyitja a lapot. A küldő egyenletesen
// húz egy dobozt (oda-vissza), a fogadó képkockánként rögzíti a doboz helyét. Mutatók a fogadón: a mozdulatok
// érkezési közei (amikor a hely változik), a legnagyobb ugrás, és a visszaugrások (a mozgás irányával szembeni lépés –
// pl. egy késve érkezett régebbi helyzet). A doboz a végén a helyére kerül.
// Használat: node Tests/Perf/chrome-latency.mjs [LAP=test/perf/doboz-300] [késés=80] [szórás=40] [körök=3]
import net from "node:net";
import {launch, sleep, input, openEditor, isMain} from "./chrome.mjs";

const TARGET = Number(process.env.TN_PORT ?? 8888);

// Késleltető proxy: minden adatdarab `delay ± jitter` ms múlva megy tovább, de a sorrend megmarad (egy darab sem
// előzheti meg az előzőt) – mint egy lassú, ingadozó, de megbízható (TCP) kapcsolat.
function proxy(port, delay, jitter) {
  // Irányonként egy sor és egy időzítő: darabonkénti időzítőknél a milliszekundumra kerekítés felcserélhetné a
  // sorrendet (az elrontaná a HTTP- és WebSocket-folyamot).
  const pipe = (from, to) => {
    const queue = [];
    let last = 0, timer = null, ended = false;
    const pump = () => {
      timer = null;
      while (queue.length && queue[0].at <= Date.now()) { const {chunk} = queue.shift(); if (!to.destroyed) to.write(chunk); }
      if (queue.length) timer = setTimeout(pump, Math.max(0, queue[0].at - Date.now()));
      else if (ended && !to.destroyed) to.end();
    };
    from.on("data", chunk => {
      last = Math.max(last, Date.now() + delay + (Math.random() * 2 - 1) * jitter);
      queue.push({chunk, at: last});
      if (!timer) timer = setTimeout(pump, Math.max(0, queue[0].at - Date.now()));
    });
    from.on("end", () => { ended = true; if (!timer) pump(); });
    from.on("error", () => to.destroy());
  };
  const server = net.createServer(client => {
    const upstream = net.connect(TARGET, "127.0.0.1");
    pipe(client, upstream);
    pipe(upstream, client);
  });
  return new Promise(resolve => server.listen(port, "127.0.0.1", () => resolve(server)));
}

export async function run(sheet = "test/perf/doboz-300", delay = 80, jitter = 40, rounds = 3) {
  const port = 8890 + (process.pid % 50);
  const server = await proxy(port, delay, jitter);
  process.env.TN_BASE = "http://localhost:" + port;
  const base = "http://localhost:" + port;
  const sender = await launch(), receiver = await launch({width: 1400, height: 900});
  try {
    // A címet a proxyra irányítjuk (a chrome.mjs BASE-e a modul betöltésekor rögzült: itt közvetlenül nyitunk).
    for (const c of [sender, receiver]) {
      await c.open(base + "/open?path=" + sheet.split("/").map(encodeURIComponent).join("/"));
      await c.js((await import("node:fs")).readFileSync(new URL("./recorder.js", import.meta.url), "utf8") + "; 1");
    }
    // Késleltetett hálózaton a lap lassabban áll össze: a dobozokra várunk (legfeljebb 30 mp).
    let boxes = null;
    for (let i = 0; i < 60 && !(boxes?.length); i++) { await sleep(500); boxes = await sender.js("__perf.nodes('box', 20)"); }
    await sleep(3000);
    boxes = await sender.js("__perf.nodes('box', 20)");
    const io = input(sender);
    const box = boxes?.[Math.floor(boxes.length / 2)];
    if (!box) return {"latency.skipped": "nincs látható doboz"};
    // A fogadó képkockánként feljegyzi a doboz helyét (a doboz csoportjának transzformációja / képernyőhelye).
    await receiver.js(`window.__track = []; (function loop() { const g = document.querySelector('[data-node="${box.id}"]');
      if (g) { const b = g.getBoundingClientRect(); __track.push([performance.now(), b.left + b.width / 2, b.top + b.height / 2]); }
      if (window.__track) requestAnimationFrame(loop); })(); 1`);
    for (let r = 0; r < rounds; r++) {
      await io.drag([[box.x, box.y], [box.x + 260, box.y + 120], [box.x, box.y]], 60, {hold: 120});
      await sleep(600);
    }
    await sleep(1500);
    const track = await receiver.js("const t = window.__track; window.__track = null; t");
    // Elmozdulások (ahol a hely változott) és közeik; a mozgás iránya a küldő útjának szakaszai szerint (oda: +x, vissza: −x).
    const changes = [];
    for (let i = 1; i < track.length; i++) {
      const dx = track[i][1] - track[i - 1][1], dy = track[i][2] - track[i - 1][2];
      if (Math.abs(dx) > .5 || Math.abs(dy) > .5) changes.push({t: track[i][0], dx, dy, x: track[i][1]});
    }
    const gaps = changes.slice(1).map((c, i) => c.t - changes[i].t).filter(g => g < 1000).sort((a, b) => a - b);
    const jumps = changes.map(c => Math.hypot(c.dx, c.dy)).sort((a, b) => a - b);
    // Visszaugrás: az előző két elmozdulás irányával szembeni (x szerint) lépés, ami nem fordulópont (a következő lépés
    // újra az eredeti irányba megy).
    let back = 0;
    for (let i = 1; i < changes.length - 1; i++) {
      const before = Math.sign(changes[i - 1].dx), now = Math.sign(changes[i].dx), after = Math.sign(changes[i + 1].dx);
      if (before && now && after && now !== before && after === before && Math.abs(changes[i].dx) > 2) back++;
    }
    const pick = (list, q) => list.length ? Math.round(list[Math.min(list.length - 1, Math.floor(list.length * q))]) : null;
    return {
      "latency.network": delay + " ± " + jitter + " ms",
      "latency.moves": changes.length,
      "latency.gapMedian": pick(gaps, .5),
      "latency.gapP95": pick(gaps, .95),
      "latency.gapMax": gaps.length ? Math.round(gaps.at(-1)) : null,
      "latency.jumpMedian": pick(jumps, .5),
      "latency.jumpMax": jumps.length ? Math.round(jumps.at(-1)) : null,
      "latency.backJumps": back,
    };
  } finally {
    await receiver.close();
    await sender.close();
    server.close();
  }
}

if (isMain(import.meta)) {
  const [sheet, delay = "80", jitter = "40", rounds = "3"] = process.argv.slice(2);
  try { for (const [k, v] of Object.entries(await run(sheet, Number(delay), Number(jitter), Number(rounds)))) console.log(k.padEnd(26), v); } catch (error) { console.log("HIBA:", error.message); }
}
