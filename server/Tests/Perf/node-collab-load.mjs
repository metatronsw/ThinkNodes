// Terheléses és konvergencia-próba a közös szerkesztéshez, böngésző nélkül (docs/szinkron-modositasok-plan.md, 0. fázis).
// N virtuális résztvevő (virtual-client.mjs) nyitja meg ugyanazt a lapot, és a megadott ideig véletlen dobozokat fog
// meg, húz és ment. Kimenet: forgalom fajtánként (bájt), a kijelölés és a mentés körútideje (átlag, 95%, legnagyobb),
// ütközések, és a végén a KONVERGENCIA: a szerver lapja és minden résztvevő lapja megegyezik-e.
// A szerver tesztmódban fusson (`run.sh --port:8888 --test`), vagy TN_USER / TN_PASSWORD fiókkal.
//
//   node Tests/Perf/node-collab-load.mjs [LAP=test/szinkron/doboz-300] [RÉSZTVEVŐK=5] [MÁSODPERC=20] [kapcsolók]
//     --full              a régi út: a teljes lap megy fel, és minden változásnál teljes letöltés (összevetéshez)
//     --upload-full       csak a feltöltés megy a régi úton (a 2. fázis állapota)
//     --lag=80,40         rossz hálózat proxyn át: késés ± szórás ms (net-proxy.mjs)
//     --stall=8000,2500   véletlen megakadás: átlagosan ennyi ms-onként, legfeljebb ennyi ms-ig
//     --drop=10000        a WebSocket bontása átlagosan ennyi ms-onként
//     --drop-any          távoli HTTPS-célnál a --drop bármelyik kapcsolatot bonthatja (titkosítva a WebSocket nem ismerhető
//                         fel; nélküle ott nincs bontás). A virtuális résztvevő a megszakadt HTTP-kérést még nem tűri.
//     --pause=400         szünet egy résztvevő két mozdulata között (ms, átlag)
//     --type=3            az első ennyi résztvevő húzás helyett gépel: egy fogott doboz szövegét fél másodpercenként élő
//                         keretként küldi, és a szöveg végén (10 keret után) menti; --type-save: a régi út (minden ütem mentés)
//     --corrupt           a végén az első résztvevő nyugtázott lapja mesterségesen elromlik (egy doboz elmozdul): a
//                         szinkronellenőrzésnek észre kell vennie, és a résztvevőnek magától helyre kell állnia
//     --seed=1            a véletlen választások (doboz, elmozdulás, szünet) magja: azonos maggal hasonló terhelés
//     --json              a végén egy „JSON {…}” sor az összesítéssel (sync-measure.mjs olvassa)
//   A cél: TN_BASE (alapból http://localhost:8888); távoli szerverhez pl. TN_BASE=https://példa.hu (a rontó proxy
//   távoli HTTPS-cél előtt is megy: a titkosított forgalmat késlelteti, a szerver neve a helyi proxyra oldódik fel).
// A lap dobozai elmozdulnak: csak próbalapon futtasd (test/szinkron alatt).
import dns from "node:dns";
import {startProxy} from "./net-proxy.mjs";
import {VirtualClient, timing} from "./virtual-client.mjs";

const args = process.argv.slice(2), positional = args.filter(arg => !arg.startsWith("--"));
const flag = name => args.find(arg => arg === "--" + name || arg.startsWith("--" + name + "="));
const numbers = name => (flag(name)?.split("=")[1] ?? "").split(",").filter(Boolean).map(Number);
const [sheet = "test/szinkron/doboz-300", count = "5", seconds = "20"] = positional;
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const pause = numbers("pause")[0] ?? 400;
// --type=N: az első N résztvevő húzás helyett gépel (élő keret fél másodpercenként, mentés a szöveg végén).
const typists = numbers("type")[0] ?? 0;
// Magozott véletlen (mulberry32): a terhelés futásról futásra hasonló (az időzítés miatt nem azonos).
let seed = (numbers("seed")[0] ?? Math.floor(Math.random() * 2 ** 31)) >>> 0;
const random = () => {
  let t = seed += 0x6D2B79F5;
  t = Math.imul(t ^ t >>> 15, t | 1);
  t ^= t + Math.imul(t ^ t >>> 7, t | 61);
  return ((t ^ t >>> 14) >>> 0) / 4294967296;
};

let base = process.env.TN_BASE ?? "http://localhost:8888", proxy = null;
if (flag("lag") || flag("stall") || flag("drop")) {
  const [delay = 0, jitter = 0] = numbers("lag"), [stallEvery = 0, stallMax = 2500] = numbers("stall"), [dropEvery = 0] = numbers("drop");
  const target = new URL(base);
  const remote = !["localhost", "127.0.0.1", "[::1]"].includes(target.hostname);
  if (remote) {
    // Távoli cél (HTTPS mögötti szerver, előtte névalapú fordított proxyval): a résztvevőknek a szerver SAJÁT nevén és
    // alapportján kell kérniük (a titkosítás neve, a tanúsítvány és a port nélküli Host fejléc így a valódi). Ezért a
    // rontó proxy a helyi gép azonos portján figyel, a szerver neve pedig ebben a folyamatban a helyi gépre oldódik
    // fel; a proxy a szerver IP-címére csatlakozik, és a titkosított forgalmat késlelteti. (macOS-en 1024 alatti
    // portot rendszergazdai jog nélkül csak minden címen figyelve lehet nyitni.)
    const port = Number(target.port || (target.protocol === "https:" ? 443 : 80));
    const address = (await dns.promises.lookup(target.hostname, {family: 4})).address;
    proxy = await startProxy({port, listen: port < 1024 ? "0.0.0.0" : "127.0.0.1", target: port, host: address, delay, jitter, stallEvery, stallMax, dropEvery, dropAny: !!flag("drop-any")});
    const lookup = dns.lookup;
    dns.lookup = (name, options, callback) => {
      if (name !== target.hostname) return lookup(name, options, callback);
      if (typeof options === "function") { callback = options; options = {}; }
      return options?.all ? callback(null, [{address: "127.0.0.1", family: 4}]) : callback(null, "127.0.0.1", 4);
    };
  } else {
    proxy = await startProxy({port: 8890 + (process.pid % 50), target: Number(target.port || 80), host: target.hostname, delay, jitter, stallEvery, stallMax, dropEvery});
    base = proxy.base;
  }
}

const clients = [];
let failed = false;
try {
  for (let i = 0; i < Number(count); i++) clients.push(await new VirtualClient(base, sheet, {sync: flag("full") ? "full" : "patch", ...(flag("upload-full") ? {upload: "full"} : {})}).open());
  const startRevision = clients[0].baseline.revision, size = Buffer.byteLength(JSON.stringify(clients[0].baseline));
  console.log(`${sheet}: ${clients[0].baseline.nodes.length} doboz, ${clients[0].baseline.edges.length} vonal, ${(size / 1024).toFixed(0)} KB; ` +
    `${clients.length} résztvevő, ${seconds} mp, ${flag("full") ? "teljes letöltés" : "különbségek"}` + (proxy ? ", rossz hálózat: " + (args.filter(a => a.startsWith("--")).join(" ")) : ""));
  const until = Date.now() + Number(seconds) * 1000;
  let moves = 0;
  await Promise.all(clients.map(async (client, index) => {
    await sleep(index * 50);
    if (index < typists) {
      // Gépelés: a résztvevő megfog egy dobozt; a gépelt szöveg fél másodpercenként élő keretként megy (nem mentés), a
      // szöveg végén (10 ütem, kb. 5 mp) egy mentés. `--type-save`: a 7. fázis útja, minden ütem mentés.
      let node = null, typed = 0;
      const text = () => "Gépelt szöveg " + "abcdefghij".repeat(3).slice(0, typed % 30);
      const store = () => client.save(board => {
        const target = board.nodes.find(item => item.id === node);
        if (!target) return false;
        target.text = text();
      });
      while (Date.now() < until) {
        if (!node) {
          const free = client.freeNodes(), pick = free[Math.floor(random() * free.length)];
          if (pick && await client.select(pick.id)) node = pick.id;
          else { await sleep(200); continue; }
        }
        typed++;
        try {
          if (flag("type-save") || typed % 10 === 0) { if (await store()) moves++; }
          else if (client.typing(node, "text", text())) client.count("gépelt keret");
        } catch (error) { client.count("hiba: " + (error.name ?? "ismeretlen")); }
        await sleep(500);
      }
      // A szöveg befejezése: a még nem mentett gépelés mentése.
      if (node && typed % 10) { try { if (await store()) moves++; } catch (error) { client.count("hiba: " + (error.name ?? "ismeretlen")); } }
      return;
    }
    while (Date.now() < until) {
      const free = client.freeNodes();
      if (free.length) {
        const node = free[Math.floor(random() * free.length)];
        // Kis, visszatérő elmozdulás: a lap nem csúszik szét sok futás után sem.
        const dx = (Math.round(random() * 6) - 3) * 16, dy = (Math.round(random() * 6) - 3) * 16;
        try { if (await client.drag(node.id, dx, dy, 3)) moves++; } catch (error) { client.count("hiba: " + (error.name ?? "ismeretlen")); }
      }
      await sleep(pause * (0.5 + random()));
    }
  }));
  // Mesterséges eltérés (--corrupt): az első résztvevő nyugtázott lapján egy doboz elmozdul, sorszámváltozás nélkül.
  let corrupted = null;
  if (flag("corrupt")) {
    await sleep(500);
    const client = clients[0];
    await client.settle();
    const target = client.baseline.nodes[0];
    client.baseline = {...client.baseline, nodes: client.baseline.nodes.map(node => node === target ? {...node, position: {x: node.position.x + 48, y: node.position.y}} : node)};
    const verdict = await client.verify();
    corrupted = {verdict, healed: client.lastHealed ?? null, node: target.id};
  }
  // Konvergencia: a szerver lapja frissen letöltve, és minden résztvevő utoléri.
  await sleep(500);
  const reference = new VirtualClient(base, sheet);
  await reference.open();
  await reference.settle();
  const settled = await Promise.all(clients.map(client => client.settle(reference.baseline.revision)));
  const server = reference.baseline;
  const equal = clients.map((client, index) => settled[index] && client.matches(server));
  // Szinkronellenőrzés (8. fázis): a szerver ítélete minden résztvevő lapkódjáról, a konvergencia után.
  const verdicts = flag("full") ? [] : await Promise.all(clients.map(client => client.verify()));
  await reference.close();

  const total = {sent: {}, received: {}, count: {}};
  for (const client of clients) for (const part of ["sent", "received", "count"]) {
    for (const [kind, value] of Object.entries(client.stats[part])) total[part][kind] = (total[part][kind] ?? 0) + value;
  }
  const kb = value => (value / 1024).toFixed(1).padStart(9) + " KB";
  const sum = table => Object.values(table).reduce((a, b) => a + b, 0);
  console.log(`\nMentett mozdulat: ${moves} (lapsorszám ${startRevision} → ${server.revision})`);
  console.log("\nForgalom (minden résztvevő együtt):");
  for (const kind of [...new Set([...Object.keys(total.sent), ...Object.keys(total.received)])].sort()) {
    console.log(`  ${kind.padEnd(24)} fel ${kb(total.sent[kind] ?? 0)}   le ${kb(total.received[kind] ?? 0)}   ${String(total.count[kind] ?? "").padStart(6)} db`);
  }
  const all = sum(total.sent) + sum(total.received);
  console.log(`  ${"összesen".padEnd(24)} fel ${kb(sum(total.sent))}   le ${kb(sum(total.received))}` + (moves ? `   → ${(all / 1024 / moves).toFixed(1)} KB / mentett mozdulat` : ""));
  console.log("\nEsemények:");
  for (const [kind, value] of Object.entries(total.count).sort()) if (!(kind in total.sent) && !(kind in total.received)) console.log(`  ${kind.padEnd(32)} ${value}`);
  const line = (name, values) => { const t = timing(values); console.log(`  ${name.padEnd(12)} ${t.count} db` + (t.count ? `, átlag ${t.avg} ms, 95%: ${t.p95} ms, legnagyobb ${t.max} ms` : "")); };
  console.log("\nKörútidők:");
  line("kijelölés", clients.flatMap(client => client.stats.times.select));
  line("mentés", clients.flatMap(client => client.stats.times.save));
  if (proxy) console.log("\nProxy:", JSON.stringify(proxy.stats));
  failed = equal.includes(false) || verdicts.includes("drift") || (corrupted !== null && !(corrupted.verdict === "drift" && corrupted.healed?.kind === "drift"));
  if (corrupted) console.log(`\nMesterséges eltérés (${corrupted.node}): a szerver ítélete „${corrupted.verdict}”, a javítás: ${JSON.stringify(corrupted.healed)}`);
  if (verdicts.length) console.log("\nSzinkronellenőrzés (a szerver ítélete): " + verdicts.filter(v => v === "synced").length + " / " + verdicts.length + " egyezik"
    + (verdicts.includes("drift") ? " – ELTÉRÉS: " + verdicts.map((v, i) => v === "drift" ? (i + 1) + ". résztvevő" : null).filter(Boolean).join(", ") : "")
    + (verdicts.includes("unknown") ? " (" + verdicts.filter(v => v === "unknown").length + " ítélet nélkül)" : ""));
  console.log("\nKonvergencia: " + (failed ? "ELTÉRÉS – " + equal.map((ok, index) => ok ? null : `${index + 1}. résztvevő (sorszám ${clients[index].baseline.revision}, szerver ${server.revision})`).filter(Boolean).join(", ")
    : `rendben, mind a ${clients.length} résztvevő lapja egyezik a szerverével (sorszám ${server.revision})`));
  if (flag("json")) console.log("JSON " + JSON.stringify({sheet, clients: clients.length, seconds: Number(seconds), moves, sent: total.sent, received: total.received,
    count: total.count, select: timing(clients.flatMap(client => client.stats.times.select)), save: timing(clients.flatMap(client => client.stats.times.save)),
    proxy: proxy?.stats ?? null, converged: !equal.includes(false), verified: verdicts.filter(v => v === "synced").length, drifted: verdicts.filter(v => v === "drift").length}));
} catch (error) {
  failed = true;
  console.error("Hiba: " + (error.cause?.code === "ECONNREFUSED" ? "a szerver nem érhető el (" + base + ")" : error.message));
} finally {
  await Promise.all(clients.map(client => client.close()));
  await proxy?.close();
}
process.exit(failed ? 1 : 0);
