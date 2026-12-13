// Az élő mozgás kereteinek ellenőrzése futó szerveren, böngésző nélkül (docs/szinkron-modositasok-plan.md, 5–6. fázis):
// két virtuális résztvevő; az egyik keretei közül melyik ér át a másikhoz. A szerver tesztmódban fusson
// (`run.sh --debug --port:8888 --test`).
//   node Tests/Perf/live-frames-check.mjs [SZERVER] [LAP]
import assert from "node:assert/strict";
import {VirtualClient} from "./virtual-client.mjs";
import {printHash} from "../../Public/sheet-patch.js";
import {longFrame, shortFrame} from "../../Public/frame-keys.js";

const base = process.argv[2] ?? "http://localhost:8888", sheet = process.argv[3] ?? "test/szinkron/doboz-300";
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const a = await new VirtualClient(base, sheet).open(), b = await new VirtualClient(base, sheet).open();
for (let i = 0; i < 100 && (a.socket?.readyState !== 1 || b.socket?.readyState !== 1); i++) await sleep(50);
assert.equal(a.socket?.readyState, 1, "a küldő WebSocketje nyitva");
const seen = [];
// A keretek rövid kulcsokkal mennek (frame-keys.js); az ellenőrzések a beszédes neveket használják. `raw`: a kapott szöveg.
const raw = [];
b.socket.addEventListener("message", event => { raw.push(event.data); seen.push(longFrame(JSON.parse(event.data))); });
await sleep(200);   // a csatlakozás (attach) a szerveren is megtörtént
// A `frame` elküldése után megérkezik-e a fogadóhoz olyan keret, amelyre a `match` igaz.
async function relayed(frame, match) {
  const from = seen.length;
  a.socket.send(JSON.stringify(shortFrame(frame)));
  for (let i = 0; i < 12; i++) { await sleep(25); if (seen.slice(from).some(match)) return true; }
  return false;
}
const [one, two, three] = a.baseline.nodes.filter(node => node.type !== "junction").map(node => node.id);
const revision = a.baseline.revision;
let failed = 0;
const check = (ok, text) => { console.log((ok ? "✓ " : "✘ ") + text); if (!ok) failed++; };

assert.ok(await a.select(one), "a küldő kijelölte az első dobozt");
check(await relayed({node: one, revision: revision - 1, delta: {x: 16, y: 0}}, f => f.node === one && f.delta?.x === 16 && f.revision === revision - 1),
  "a fogott doboz eltolása átmegy (régebbi lapsorszámmal is)");
check(await relayed({node: one, revision, rect: [10, 20, 200, 120]}, f => f.node === one && f.rect?.join() === "10,20,200,120"),
  "a fogott doboz átméretezése (rect) átmegy");
check(!await relayed({node: two, revision, rect: [10, 20, 200, 120]}, f => f.rect), "nem fogott doboz mérete nem megy át");
check(!await relayed({node: one, revision, rect: [10, 20, -5, 120]}, f => f.rect), "érvénytelen méret nem megy át");
check(!await relayed({grab: true, revision, delta: {x: 5, y: 5}}, f => f.grab && !f.hold), "csoporteltolás csoportzár nélkül nem megy át");

const grab = nodes => a.presence("grab", {nodes});
const before = seen.length;
assert.equal((await grab([two, three])).status, 200, "a csoportzár megvan");
for (let i = 0; i < 12 && !seen.slice(before).some(f => f.hold && f.grab); i++) await sleep(25);
const hold = seen.slice(before).find(f => f.hold && f.grab);
check(!!hold && [...hold.grab].sort().join() === [two, three].sort().join(), "a csoportzár foglalás-keretként megérkezik a tagokkal");
check(await relayed({grab: true, revision, delta: {x: 5, y: 5}}, f => f.grab === hold?.hold && f.delta?.x === 5),
  "a csoport közös eltolása átmegy, a küldő azonosítójával");
check(await relayed({grab: true, revision, delta: {x: 5.123456, y: -2.06}}, f => f.grab === hold?.hold && f.delta?.x === 5.1 && f.delta?.y === -2.1),
  "a közös eltolás tizedre kerekítve megy tovább");
check(!await b.select(two), "a csoport tagját más nem jelölheti ki");
check((await b.presence("grab", {nodes: [three]})).status === 423, "és nem foghatja meg (423)");
assert.equal((await grab([])).status, 200);
check(await b.select(two), "elengedés után kijelölhető");
await b.select(null);

// Megosztott mutató (2026-12-14): az első keret a megjelenítés adataival, a többi tömören (azonosító és pont), a
// koordináták tizedre kerekítve; a résztvevő azonosítója rövid.
check(await relayed({mouse: true, point: {x: 10.123456, y: 20.98765}}, f => f.cursor && f.color && f.point?.x === 10.1 && f.point?.y === 21),
  "a mutató első kerete a színnel és kerekített ponttal megy");
check(await relayed({mouse: true, point: {x: 11.04, y: 21}}, f => f.cursor && f.color === undefined && f.name === undefined && f.point?.x === 11),
  "a további mutatókeret tömör (szín, név nélkül)");
check(await relayed({mouse: true, point: {x: 30, y: 40}, marquee: [1.234, 2.06, 1]},
  f => f.cursor && f.marquee?.join() === "1.2,2.1,1" && f.point?.x === 30), "a kijelölő téglalap a mutatóval egy keretben megy (kerekítve)");
check(!await relayed({mouse: true, point: {x: 31, y: 40}, follow: "box", marquee: [1, 2]}, f => f.cursor && f.marquee),
  "húzáshoz kötött mutatónál nincs téglalap");
check(!await relayed({mouse: true, point: {x: 32, y: 40}, marquee: [1, 2, 5]}, f => f.cursor && f.marquee),
  "érvénytelen téglalap nem megy át");
check(seen.some(f => f.cursor && f.cursor.length <= 8), "a résztvevő azonosítója rövid");
check(raw.some(text => text.startsWith('{"c":')) && !raw.some(text => /"(cursor|revision|delta|hold|point)":/.test(text)),
  "a gyakori keretek rövid kulcsokkal jönnek");
await relayed({mouse: true, point: null}, f => f.cursor && !f.point);

// Gépelt szöveg élő kerete (nem mentés): csak a fogott doboz megengedett szövegmezőjére megy át, változatlan tartalommal.
assert.ok(await a.select(one), "a küldő újra kijelölte az első dobozt");
const stored = a.baseline.nodes.find(node => node.id === one).text ?? "";
const typed = extra => ({typing: true, node: one, key: "text", at: stored.length, cut: 0, add: " gépelve", size: stored.length, sum: printHash(stored), ...extra});
const revisionBefore = (await a.presence("poll")).json?.revision;
check(await relayed(typed(), f => f.typing === true && f.node === one && f.key === "text" && f.add === " gépelve" && f.at === stored.length
  && f.size === stored.length && f.sum === printHash(stored)), "a fogott doboz gépelt szövege (typing) átmegy");
check(await relayed(typed({add: "é🙂".repeat(900)}), f => f.typing && f.add === "é🙂".repeat(900)), "512 bájtnál nagyobb gépelt keret is átmegy (ékezet, emoji)");
check(await relayed(typed({key: "comment"}), f => f.typing && f.key === "comment"), "a megjegyzés mezője is");
check(await relayed(typed({key: "name"}), f => f.typing && f.key === "name"), "a doboz neve is");
check(!await relayed(typed({node: two}), f => f.typing), "nem fogott doboz gépelt szövege nem megy át");
check(!await relayed(typed({key: "type"}), f => f.typing), "nem szövegmező nem megy át");
check(!await relayed(typed({at: stored.length + 5}), f => f.typing), "a szövegen túli hely nem megy át");
check(!await relayed({...typed(), node: undefined, edge: "nincs"}, f => f.typing), "nem kijelölt vonal felirata nem megy át");
check((await a.presence("poll")).json?.revision === revisionBefore, "a gépelt keret nem változtat a lap sorszámán (nem mentés)");
check(a.socket?.readyState === 1, "a kapcsolat a nagy keret után is él");
await a.select(null);

// A kapcsolat bezárása felszabadítja a csoportzárat.
assert.equal((await grab([two, three])).status, 200);
const closing = seen.length;
a.socket.close();
for (let i = 0; i < 40 && !seen.slice(closing).some(f => f.hold && !f.grab); i++) await sleep(25);
check(seen.slice(closing).some(f => f.hold === hold?.hold && !f.grab), "a kapcsolat bezárása felszabadítja a csoportzárat");

await a.close();
await b.close();
console.log(failed ? failed + " sikertelen ellenőrzés" : "Rendben: az élő mozgás és a gépelés keretei.");
process.exit(failed ? 1 : 0);
