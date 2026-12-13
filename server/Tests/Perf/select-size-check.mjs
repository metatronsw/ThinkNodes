// A kijelölés válaszának mérete a teljes és a szűkített (`slim`) formában, N résztvevő mellett (virtuális résztvevők).
// A szerver tesztmódban fusson (`run.sh --port:8888 --test`). Használat: node Tests/Perf/select-size-check.mjs [LAP] [N=5,10]
import {VirtualClient} from "./virtual-client.mjs";
const [sheet = "test/szinkron/doboz-300", counts = "5,10"] = process.argv.slice(2);
const base = process.env.TN_BASE ?? "http://localhost:8888";
for (const count of counts.split(",").map(Number)) {
  const clients = [];
  for (let i = 0; i < count; i++) { const client = new VirtualClient(base, sheet, {}); await client.open(); clients.push(client); }
  const ids = clients[0].baseline.nodes.slice(0, count + 2).map(node => node.id);
  for (let i = 1; i < count; i++) await clients[i].presence("select", {node: ids[i]});
  const size = value => Buffer.byteLength(JSON.stringify(value));
  const full = size((await clients[0].presence("select", {node: ids[0]})).json);
  const slim = size((await clients[0].presence("select", {node: ids[count], slim: true})).json);
  console.log(`${count} résztvevő: teljes válasz ${full} bájt, szűkített ${slim} bájt`);
  for (const client of clients) await client.close();
}
