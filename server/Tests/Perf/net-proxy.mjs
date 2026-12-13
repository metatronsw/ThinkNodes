// „Rossz hálózat” proxy a közös szerkesztés próbáihoz (docs/szinkron-modositasok-plan.md, 11. szakasz): egy helyi
// TCP-proxy a szerver előtt. Minden adatdarab `delay ± jitter` ms múlva megy tovább, a sorrend megmarad (mint egy lassú,
// ingadozó, de megbízható kapcsolat); ezen felül véletlen megakadások (`stallEvery` ms-onként átlagosan, legfeljebb
// `stallMax` ms-ig semmi nem megy át) és a WebSocket-kapcsolatok időnkénti bontása (`dropEvery` ms-onként átlagosan egy).
// A böngésző nélküli virtuális résztvevők (virtual-client.mjs) és a valódi böngészők is ezen át nyithatják a lapot.
// Önállóan: node Tests/Perf/net-proxy.mjs [port=8899] [késés=80] [szórás=40] [megakadás=8000] [leghosszabb=2500] [bontás=0]
//   (a cél a TN_PORT, alapból 8888; 0 = kikapcsolva). Kilépés: Ctrl+C.
import net from "node:net";
import {pathToFileURL} from "node:url";

export function startProxy({port = 8899, listen = "127.0.0.1", target = Number(process.env.TN_PORT ?? 8888), host = "127.0.0.1", delay = 80, jitter = 40,
                            stallEvery = 0, stallMax = 2500, dropEvery = 0, dropAny = false} = {}) {
  const stats = {connections: 0, stalls: 0, stalled: 0, drops: 0};
  const sockets = new Set();   // élő WebSocket-kapcsolatok (kliens oldali csatlakozó)
  let stallUntil = 0, closed = false;
  const timers = new Set();
  const spread = average => average * (0.5 + Math.random());
  const later = (ms, task) => { const timer = setTimeout(() => { timers.delete(timer); if (!closed) task(); }, ms); timers.add(timer); };
  if (stallEvery > 0) (function stall() {
    later(spread(stallEvery), () => {
      const length = 300 + Math.random() * Math.max(0, stallMax - 300);
      stallUntil = Date.now() + length;
      stats.stalls++; stats.stalled += length;
      stall();
    });
  })();
  if (dropEvery > 0) (function drop() {
    later(spread(dropEvery), () => {
      const list = [...sockets];
      if (list.length) { list[Math.floor(Math.random() * list.length)].destroy(); stats.drops++; }
      drop();
    });
  })();
  // Irányonként egy sor és egy időzítő: darabonkénti időzítőknél a milliszekundumra kerekítés felcserélhetné a sorrendet.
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
      last = Math.max(last, stallUntil, Date.now() + Math.max(0, delay + (Math.random() * 2 - 1) * jitter));
      queue.push({chunk, at: last});
      if (!timer) timer = setTimeout(pump, Math.max(0, queue[0].at - Date.now()));
    });
    from.on("end", () => { ended = true; if (!timer) pump(); });
    from.on("error", () => to.destroy());
    from.on("close", () => { if (!ended) to.destroy(); });
  };
  const server = net.createServer(client => {
    stats.connections++;
    const upstream = net.connect(target, host);
    // A WebSocket a kézfogás kéréséből ismerhető fel (a Node egy már nyitott, életben tartott HTTP-kapcsolaton is
    // felépítheti, ezért minden kérés eleje számít): csak ezek bonthatók (a félbeszakított HTTP-mentés más próba).
    const spot = chunk => {
      if (chunk.length < 4 || chunk[0] !== 71 || !/^GET [^\r\n]*\r\n[^]*?upgrade:\s*websocket/i.test(chunk.toString("latin1", 0, 2048))) return;
      client.off("data", spot);
      sockets.add(client);
      client.on("close", () => sockets.delete(client));
    };
    // Titkosított forgalomban (távoli HTTPS-cél) a WebSocket nem ismerhető fel: `dropAny` mellett bármelyik kapcsolat
    // bontható – a hosszú lekérdezésé és a folyamatban lévő mentésé is (ez keményebb próba).
    if (dropAny) { sockets.add(client); client.on("close", () => sockets.delete(client)); }
    else client.on("data", spot);
    pipe(client, upstream);
    pipe(upstream, client);
    upstream.on("error", () => client.destroy());
  });
  const close = () => new Promise(resolve => {
    closed = true;
    for (const timer of timers) clearTimeout(timer);
    server.close(() => resolve(stats));
    server.closeAllConnections?.();
    for (const socket of sockets) socket.destroy();
  });
  return new Promise((resolve, reject) => {
    server.once("error", reject);
    server.listen(port, listen, () => resolve({port, base: "http://localhost:" + port, stats, close}));
  });
}

if (process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url) {
  const [port = 8899, delay = 80, jitter = 40, stallEvery = 8000, stallMax = 2500, dropEvery = 0] = process.argv.slice(2).map(Number);
  const proxy = await startProxy({port, delay, jitter, stallEvery, stallMax, dropEvery});
  console.log(`Rossz hálózat: ${proxy.base} → ${process.env.TN_PORT ?? 8888} (késés ${delay} ± ${jitter} ms, megakadás ~${stallEvery} ms-onként ≤ ${stallMax} ms, WebSocket-bontás ~${dropEvery} ms-onként)`);
  process.on("SIGINT", async () => { console.log(JSON.stringify(await proxy.close())); process.exit(0); });
}
