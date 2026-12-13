// Két valódi Chrome ugyanazon a lapon: a módosításalapú szinkron (docs/szinkron-modositasok-plan.md) böngészős próbája.
// A az egyik, B a másik szerkesztő. Ellenőrzi: a mentés különbségként megy (nem a teljes lap), más mentése után nincs
// teljes letöltés; a húzás, a csoportos húzás és az átméretezés a másiknál menet közben látszik; a csoport tagja a
// húzás alatt nem jelölhető ki; megszakított átméretezés a másiknál visszaáll; a gépelt szöveg a szerkesztés közben (mentés nélkül, élő keretből)
// megjelenik; egyszerre húzott két doboz mindkettője megmarad; a mesterségesen elrontott lap magától helyreáll
// (szinkronellenőrzés); újratöltve (szerver) ugyanaz az állapot; nincs JS-hiba.
// Használat: node Tests/Perf/chrome-sync-peer.mjs [LAP]
// Lap nélkül a saját próbalapján fut (test/szinkron-chrome/doboz-300: a test/perf/doboz-300 friss másolata, a mappa
// egyetlen lapja – így a mappa címe mindig ezt nyitja). A lap dobozai elmozdulnak: csak próbalapon futtasd. Tesztmódú
// szerver kell (két külön résztvevő).
import {copyFileSync, mkdirSync} from "node:fs";
import {launch, sleep, input, openEditor, focusNode} from "./chrome.mjs";
process.env.TN_MULTI = "1";
const sheet = process.argv[2] ?? "test/szinkron-chrome/doboz-300";
if (!process.argv[2]) {
  const projects = new URL("../../../projects/test/", import.meta.url);
  mkdirSync(new URL("szinkron-chrome/", projects), {recursive: true});
  copyFileSync(new URL("perf/doboz-300.thnode", projects), new URL("szinkron-chrome/doboz-300.thnode", projects));
}
const A = await launch({width: 1400, height: 900}), B = await launch({width: 1400, height: 900});
let failures = 0;
const check = (label, ok, detail = "") => { console.log((ok ? "  ✓ " : "  ✗ ") + label + (detail !== "" ? " — " + detail : "")); if (!ok) failures++; };
const note = text => console.log("    " + text);

// Hálózati napló és hibák résztvevőnként (CDP): kérések (módszer + útvonal eleje), állapotkódok, WebSocket-keretek fajtái.
function watch(chrome) {
  const log = {requests: [], statuses: [], frames: [], sent: [], errors: []};
  const urls = new Map();
  chrome.listeners.push(message => {
    const p = message.params;
    if (message.method === "Network.requestWillBeSent") {
      const url = new URL(p.request.url), name = p.request.method + " " + url.pathname.split("/").slice(0, 3).join("/");
      urls.set(p.requestId, name);
      log.requests.push({name, bytes: p.request.postData?.length ?? 0});
    } else if (message.method === "Network.responseReceived") log.statuses.push({name: urls.get(p.requestId) ?? "?", status: p.response.status});
    else if (message.method === "Network.webSocketFrameReceived" || message.method === "Network.webSocketFrameSent") {
      let kind = "?";
      try { const frame = JSON.parse(p.response.payloadData); kind = frame.patch ? "patch" : frame.hold ? "hold" : frame.rect ? "rect" : (frame.grab || frame.g) ? "grab" : frame.ping ? "ping" : frame.node ? "motion" : Object.keys(frame)[0] ?? "?"; } catch {}
      (message.method.endsWith("Sent") ? log.sent : log.frames).push({kind, bytes: p.response.payloadData.length});
    } else if (message.method === "Runtime.exceptionThrown") log.errors.push(p.exceptionDetails.exception?.description ?? p.exceptionDetails.text);
    else if (message.method === "Runtime.consoleAPICalled" && p.type === "error") log.errors.push("console.error: " + p.args.map(a => a.value ?? a.description ?? "").join(" ").slice(0, 300));
  });
  const mark = () => ({requests: log.requests.length, statuses: log.statuses.length, frames: log.frames.length, sent: log.sent.length});
  const since = (at, list, match) => log[list].slice(at[list]).filter(match);
  return {log, mark, since,
    count: (at, name) => since(at, "requests", r => r.name.startsWith(name)).length,
    bytes: (at, name) => since(at, "requests", r => r.name.startsWith(name)).reduce((sum, r) => sum + r.bytes, 0),
    frames: (at, kind) => since(at, "frames", f => f.kind === kind).length,
    sent: (at, kind) => since(at, "sent", f => f.kind === kind).length,
    refused: at => since(at, "statuses", s => s.status >= 400).map(s => s.status + " " + s.name)};
}

try {
  const ia = input(A), ib = input(B);
  for (const chrome of [A, B]) { await chrome.send("Network.enable"); await chrome.send("Runtime.enable"); }
  const wa = watch(A), wb = watch(B);
  // `syncProbe`: a szinkronellenőrzés mérőfelülete (window.__syncProbe: állapot, mesterséges eltérés).
  const probe = 'tnPerf={"syncProbe":true}';
  await openEditor(A, sheet, probe, 3000); await openEditor(B, sheet, probe, 3000);
  const at = (c, id) => c.js(`__perf.node(${JSON.stringify(id)})`);
  // A doboz szövege szóközök nélkül (a megjelenített szöveg soronként külön elem: a sorvégi szóköz nem látszik).
  const text = async (c, id) => (await c.js(`__perf.nodeText(${JSON.stringify(id)})`))?.replace(/\s+/g, "") ?? null;
  const mine = (c, id) => c.js(`!!document.querySelector('[data-node="${id}"].own-selected')`);
  const selected = c => c.js(`[...document.querySelectorAll("[data-node].own-selected")].map(g => g.dataset.node)`);
  const empty = async (c, io) => { const p = await c.js("__perf.emptyPoint()"); if (p) { await io.click(p.x, p.y); await sleep(500); } return p; };
  // Lenyomás és húzás elengedés nélkül (a mozdulat közepén a másik oldal megnézhető), majd külön az elengedés.
  const pull = async (io, from, dx, dy, steps = 20) => {
    await io.mouse("mouseMoved", from.x, from.y); await io.mouse("mousePressed", from.x, from.y, 1); await sleep(120);
    for (let i = 1; i <= steps; i++) { await io.mouse("mouseMoved", from.x + dx * i / steps, from.y + dy * i / steps, 1); await sleep(16); }
  };
  const release = (io, from, dx, dy) => io.mouse("mouseReleased", from.x + dx, from.y + dy, 0);
  const near = (a, b, slack = 2) => Math.abs(a - b) <= slack;

  // Mindkét ablak ugyanarra a dobozra közelít (100%), a próba dobozai a mindkét oldalon látható, fogható dobozok.
  const area = await A.js("__perf.area()"), all = await A.js("__perf.nodes('box', 400)");
  const middle = all.reduce((best, n) => !best || Math.hypot(n.x - area.cx, n.y - area.cy) < Math.hypot(best.x - area.cx, best.y - area.cy) ? n : best, null);
  await focusNode(A, ia, middle.id, 1); await focusNode(B, ib, middle.id, 1);
  const seenA = await A.js("__perf.nodes('box', 60)"), seenB = new Map((await B.js("__perf.nodes('box', 60)")).map(n => [n.id, n]));
  const both = seenA.filter(n => seenB.has(n.id));
  check("két szerkesztő ugyanazon a lapon, közös látható dobozokkal", both.length >= 5, both.length + " doboz");
  const [one, two, g1, g2, g3] = both.map(n => n.id);
  let typedBox = null;
  const peers = await B.js(`document.querySelectorAll(".participant, .presence-user, [data-participant]").length`);
  note("résztvevő-jelölők B-n: " + peers);

  // 1. Egy doboz húzása: B-n menet közben mozog, a mentés különbség, B nem tölt le teljes lapot.
  console.log("1. Egy doboz húzása");
  {
    const a0 = await at(A, one), b0 = await at(B, one), ma = wa.mark(), mb = wb.mark();
    await pull(ia, a0, 140, 90); await sleep(700);
    const live = await at(B, one);
    check("B-n a doboz a húzás közben (elengedés előtt) már mozog", Math.abs(live.x - b0.x) > 60, `B eltolás: ${live.x - b0.x}, ${live.y - b0.y}`);
    check("elengedés előtt nincs mentés", wa.count(ma, "POST /api/worksheet-patch") === 0 && wa.count(ma, "PUT /api/worksheet") === 0);
    await release(ia, a0, 140, 90); await sleep(1500);
    const a1 = await at(A, one), b1 = await at(B, one);
    check("elengedés után mindkét oldalon ugyanott", a1.x !== a0.x && near(a1.x - a0.x, b1.x - b0.x) && near(a1.y - a0.y, b1.y - b0.y), `A: ${a1.x - a0.x}, ${a1.y - a0.y}  B: ${b1.x - b0.x}, ${b1.y - b0.y}`);
    check("A mentése különbség (POST worksheet-patch), nem a teljes lap", wa.count(ma, "POST /api/worksheet-patch") >= 1 && wa.count(ma, "PUT /api/worksheet") === 0,
      `${wa.count(ma, "POST /api/worksheet-patch")} mentés, ${wa.bytes(ma, "POST /api/worksheet-patch")} bájt fel`);
    check("B különbséget kapott a WebSocketen, teljes lapot nem töltött le", wb.frames(mb, "patch") >= 1 && wb.count(mb, "GET /api/worksheet") === 0,
      `${wb.frames(mb, "patch")} különbség, ${wb.frames(mb, "motion")} mozgáskeret, ${wb.frames(mb, "hold")} foglalás; teljes letöltés: ${wb.count(mb, "GET /api/worksheet")}`);
    check("nincs elutasított kérés", !wa.refused(ma).length && !wb.refused(mb).length, [...wa.refused(ma), ...wb.refused(mb)].join(", "));
  }

  // 2. Két doboz egyszerre húzva: mindkettő megmarad (objektumonként az első nyer, nincs sorszám-ütközés).
  console.log("2. Két résztvevő egyszerre húz két dobozt");
  {
    await empty(A, ia);
    const a1 = await at(A, one), b2 = await at(B, two), a2 = await at(A, two), b1 = await at(B, one), ma = wa.mark(), mb = wb.mark();
    await Promise.all([
      (async () => { await pull(ia, a1, -60, 70); await release(ia, a1, -60, 70); })(),
      (async () => { await pull(ib, b2, 80, -50); await release(ib, b2, 80, -50); })()]);
    await sleep(2000);
    const na1 = await at(A, one), nb1 = await at(B, one), na2 = await at(A, two), nb2 = await at(B, two);
    check("A doboza mindkét oldalon az új helyen", na1.x !== a1.x && near(na1.x - a1.x, nb1.x - b1.x) && near(na1.y - a1.y, nb1.y - b1.y), `${na1.x - a1.x}, ${na1.y - a1.y} / ${nb1.x - b1.x}, ${nb1.y - b1.y}`);
    check("B doboza mindkét oldalon az új helyen", nb2.x !== b2.x && near(na2.x - a2.x, nb2.x - b2.x) && near(na2.y - a2.y, nb2.y - b2.y), `${na2.x - a2.x}, ${na2.y - a2.y} / ${nb2.x - b2.x}, ${nb2.y - b2.y}`);
    check("nincs elutasított kérés (412 / 423)", !wa.refused(ma).length && !wb.refused(mb).length, [...wa.refused(ma), ...wb.refused(mb)].join(", "));
    check("egyik oldal sem töltött le teljes lapot", wa.count(ma, "GET /api/worksheet") === 0 && wb.count(mb, "GET /api/worksheet") === 0);
    await empty(B, ib);
  }

  // 3. Csoportos húzás: B-n menet közben mozog, a tag közben nem jelölhető ki, utána igen.
  console.log("3. Csoportos húzás (csoportzár)");
  {
    await empty(A, ia);
    const first = await at(A, g1);
    await ia.click(first.x, first.y); await sleep(500);
    await ia.down("Shift");
    for (const id of [g2, g3]) { const p = await at(A, id); await ia.click(p.x, p.y); await sleep(400); }
    await ia.up("Shift"); await sleep(400);
    const group = await selected(A);
    check("A három dobozt jelölt ki", group.length === 3, group.join(", "));
    const a0 = await Promise.all(group.map(id => at(A, id))), b0 = await Promise.all(group.map(id => at(B, id)));
    const ma = wa.mark(), mb = wb.mark(), grip = a0[0];
    await pull(ia, grip, 110, 120); await sleep(800);
    const live = await Promise.all(group.map(id => at(B, id)));
    check("B-n a csoport minden tagja mozog a húzás közben", live.every((p, i) => Math.abs(p.y - b0[i].y) > 50), live.map((p, i) => `${p.x - b0[i].x},${p.y - b0[i].y}`).join("  "));
    check("A csoportzárat kért (grab), a szerver elfogadta", wa.count(ma, "POST /api/presence") >= 1 && !wa.refused(ma).length, wa.refused(ma).join(", "));
    note(`A küldött: ${wa.sent(ma, "grab")} csoportkeret, ${wa.sent(ma, "motion")} mozgáskeret; B kapott: ${wb.frames(mb, "grab")} csoportkeret, ${wb.frames(mb, "hold")} foglalás`);
    // B a húzás alatt megpróbálja kijelölni a csoport egyik tagját (a mostani helyén).
    const target = live[2];
    await ib.click(target.x, target.y); await sleep(900);
    check("B a húzás alatt nem tudja kijelölni a csoport tagját", !(await mine(B, group[2])), "kijelölve B-n: " + (await selected(B)).join(", "));
    await release(ia, grip, 110, 120); await sleep(1800);
    const a1 = await Promise.all(group.map(id => at(A, id))), b1 = await Promise.all(group.map(id => at(B, id)));
    check("elengedés után minden tag ugyanott mindkét oldalon", group.every((_, i) => a1[i].x !== a0[i].x && near(a1[i].x - a0[i].x, b1[i].x - b0[i].x) && near(a1[i].y - a0[i].y, b1[i].y - b0[i].y)),
      group.map((_, i) => `${a1[i].x - a0[i].x},${a1[i].y - a0[i].y} / ${b1[i].x - b0[i].x},${b1[i].y - b0[i].y}`).join("  "));
    check("a csoport mentése egy különbség, teljes letöltés nélkül", wa.count(ma, "PUT /api/worksheet") === 0 && wb.count(mb, "GET /api/worksheet") === 0,
      `${wa.count(ma, "POST /api/worksheet-patch")} mentés, ${wa.bytes(ma, "POST /api/worksheet-patch")} bájt`);
    await empty(A, ia); await sleep(600);
    const free = await at(B, group[2]);
    await ib.click(free.x, free.y); await sleep(900);
    check("elengedés (és A kijelölésének megszűnése) után B kijelölheti", await mine(B, group[2]));
    await empty(B, ib);
  }

  // 4. Átméretezés: B-n menet közben látszik; megszakítva (Esc) visszaáll.
  console.log("4. Átméretezés");
  {
    await empty(A, ia);
    let a0 = await at(A, one);
    await ia.click(a0.x, a0.y); await sleep(700);
    a0 = await at(A, one);
    const b0 = await at(B, one), ma = wa.mark(), mb = wb.mark();
    const corner = {x: a0.x + a0.w / 2 + 3, y: a0.y + a0.h / 2 + 3};
    await ia.mouse("mouseMoved", corner.x - 8, corner.y - 8); await sleep(150);
    note("A: kijelölve " + (await selected(A)).join(", ") + "; a sarok alatt: " + await A.js(`(el => el ? el.tagName + "." + (el.className.baseVal ?? el.className) + " / " + (__perf.ownerId(el) ?? "–") : "semmi")(document.elementFromPoint(${corner.x}, ${corner.y}))`));
    await pull(ia, corner, 64, 48); await sleep(800);
    const growing = await at(A, one), live = await at(B, one);
    check("A doboza nő a húzás közben", growing.w > a0.w + 20, `${a0.w}×${a0.h} → ${growing.w}×${growing.h}`);
    check("B-n a méret a húzás közben (elengedés előtt) már változik", live.w > b0.w + 20, `${b0.w}×${b0.h} → ${live.w}×${live.h}`);
    note(`A küldött: ${wa.sent(ma, "rect")} méretkeret; B kapott: ${wb.frames(mb, "rect")}`);
    await release(ia, corner, 64, 48); await sleep(1500);
    const a1 = await at(A, one), b1 = await at(B, one);
    check("elengedés után mindkét oldalon ugyanaz a méret", a1.w > a0.w && near(a1.w, b1.w) && near(a1.h, b1.h), `A ${a1.w}×${a1.h}, B ${b1.w}×${b1.h}`);
    check("az átméretezés mentése különbség", wa.count(ma, "POST /api/worksheet-patch") >= 1 && wa.count(ma, "PUT /api/worksheet") === 0 && wb.count(mb, "GET /api/worksheet") === 0);
    // Megszakítás: újabb átméretezés, a közepén Esc.
    const again = await at(A, one), corner2 = {x: again.x + again.w / 2 + 3, y: again.y + again.h / 2 + 3}, mc = wa.mark();
    await ia.mouse("mouseMoved", corner2.x - 8, corner2.y - 8); await sleep(150);
    await pull(ia, corner2, 80, 64); await sleep(700);
    const mid = await at(B, one);
    await ia.key("Escape"); await sleep(300);
    await release(ia, corner2, 80, 64); await sleep(1500);
    const a2 = await at(A, one), b2 = await at(B, one);
    check("megszakítás előtt B-n látszott a nagyobb méret", mid.w > b1.w + 20, `${b1.w} → ${mid.w}`);
    check("megszakítva (Esc) mindkét oldalon az előző méret", near(a2.w, a1.w) && near(a2.h, a1.h) && near(b2.w, b1.w) && near(b2.h, b1.h), `A ${a2.w}×${a2.h}, B ${b2.w}×${b2.h} (előtte ${a1.w}×${a1.h})`);
    check("a megszakított átméretezés nem mentett", wa.count(mc, "POST /api/worksheet-patch") === 0, wa.count(mc, "POST /api/worksheet-patch") + " mentés");
    await empty(A, ia);
  }

  // 5. Gépelés: a szöveg a szerkesztés közben megjelenik B-n (élő keret fél másodpercenként, mentés nélkül); a mentés a
  // szövegszerkesztés végén megy, egyszer.
  console.log("5. Gépelés");
  {
    // Olyan doboz, amelyhez a próba eddig nem nyúlt, és a közepén valóban ő van felül (a mozgatott dobozok takarhatnak).
    let two = null, p = null;
    for (const candidate of both.slice(5)) { const spot = await at(A, candidate.id); if (spot?.hit && spot.visible) { two = candidate.id; p = spot; break; } }
    check("van érintetlen, fogható doboz a gépeléshez", !!two, two ?? "");
    if (!two) throw new Error("nincs doboz a gépeléshez");
    typedBox = two;
    const ma = wa.mark(), mb = wb.mark();
    await ia.down("Alt"); await ia.click(p.x, p.y, {count: 2}); await ia.up("Alt"); await sleep(900);
    const field = await A.js("__perf.editable()");
    check("A-n megnyílt a doboz szövegmezője", !!field, field ? field.tag + "." + field.cls : "");
    if (field) {
      const first = "szinkron", second = "probakesz";
      const started = Date.now();
      for (const ch of first) { await ia.key(ch); await sleep(120); }
      // A gépelés folytatódik; közben B-n az első rész megjelenése (legfeljebb 2 mp-ig figyelve).
      let shown = null;
      const typing = (async () => { for (const ch of second + "abcdefghijklmnopqrstuvwxyz") { await ia.key(ch); await sleep(120); } })();
      for (let i = 0; i < 40 && shown === null; i++) { if ((await text(B, two))?.includes(first)) shown = Date.now() - started; else await sleep(50); }
      await typing;
      check("B-n a szöveg eleje megjelent, miközben A még gépel", shown !== null, shown !== null ? `${shown} ms az első leütéstől (a szó ${first.length * 120} ms alatt készült el)` : "");
      const saves = wa.count(ma, "POST /api/worksheet-patch"), seconds = (Date.now() - started) / 1000;
      check("gépelés közben nem megy mentés (csak élő keret)", saves === 0, `${saves} mentés ${seconds.toFixed(1)} mp alatt`);
      await sleep(900);
      check("a teljes szöveg megjelent B-n (A még szerkeszt, mentés még nem volt)", (await text(B, two))?.includes(first + second)
        && wa.count(ma, "POST /api/worksheet-patch") === 0, (await text(B, two))?.slice(0, 80));
      check("gépelés közben sincs teljes lap", wa.count(ma, "PUT /api/worksheet") === 0 && wb.count(mb, "GET /api/worksheet") === 0 && !wa.refused(ma).length, wa.refused(ma).join(", "));
      // A mező elhagyása (kattintás üres pontra) lezárja a szerkesztést; a gépelés egyetlen visszavonási lépés.
      await empty(A, ia); await sleep(1200);
      check("a szöveg végén egyetlen mentés megy, B nem ment semmit", wa.count(ma, "POST /api/worksheet-patch") === 1 && wb.count(mb, "POST /api/worksheet-patch") === 0,
        `${wa.count(ma, "POST /api/worksheet-patch")} mentés A-tól (${wa.bytes(ma, "POST /api/worksheet-patch")} bájt), ${wb.count(mb, "POST /api/worksheet-patch")} B-től`);
      const done = await text(A, two);
      check("a szerkesztés végén mindkét oldalon ugyanaz a szöveg", done?.includes(first + second) && done === await text(B, two), done?.slice(0, 60));
      await ia.key("z", ["ctrl"]); await sleep(1500);
      const undone = await text(A, two);
      check("egy visszavonás az egész gépelést visszaveszi, mindkét oldalon", !undone?.includes(first) && undone === await text(B, two), undone?.slice(0, 60));
      await ia.key("y", ["ctrl"]); await sleep(1500);
      check("újra: a szöveg visszajön mindkét oldalon", (await text(A, two))?.includes(first + second) && (await text(B, two))?.includes(first + second));
    }
  }

  // 6. Szinkronellenőrzés: a lapkód egyezik; a mesterségesen elrontott lap magától helyreáll, mentés nélkül.
  console.log("6. Szinkronellenőrzés");
  {
    const state = c => c.js("__syncProbe.state()");
    // A kód a hosszú lekérdezéssel megy (legfeljebb 12 mp-enként): az egyezés megérkezéséig várunk.
    const until = async (c, done, seconds = 40) => { for (let i = 0; i < seconds * 2; i++) { const now = await state(c); if (done(now)) return now; await sleep(500); } return state(c); };
    const sa = await until(A, now => now.current), sb = await until(B, now => now.current);
    check("mindkét szerkesztő lapkódját a szerver egyezőnek találta", sa.current && sb.current && !sa.off && !sb.off,
      `A: ${sa.verified} / ${sa.revision}, B: ${sb.verified} / ${sb.revision}; javítás eddig: ${sa.healed} + ${sb.healed}`);
    check("a két szerkesztő kódja azonos", sa.code === sb.code && sa.revision === sb.revision, `${sa.code} / ${sb.code}`);
    check("a próba eddigi része alatt nem volt eltérés", sa.healed === 0 && sb.healed === 0);
    // Mesterséges eltérés A-n: egy doboz elmozdul a nyugtázott lapon (mintha egy különbség hibásan lett volna alkalmazva).
    const a0 = await at(A, g1), b0 = await at(B, g1), ma = wa.mark(), mb = wb.mark();
    await A.js(`__syncProbe.corrupt(${JSON.stringify(g1)}, 48)`); await sleep(400);
    const broken = await at(A, g1);
    check("az elrontott doboz A-n máshol látszik", broken.x - a0.x === 48, `${broken.x - a0.x}`);
    const started = Date.now();
    const healed = await until(A, now => now.healed > sa.healed);
    await sleep(600);
    const a1 = await at(A, g1), b1 = await at(B, g1);
    check("A magától helyreállt (csendes újratöltés)", healed.healed === sa.healed + 1 && a1.x === a0.x && a1.y === a0.y, `${((Date.now() - started) / 1000).toFixed(1)} mp alatt; eltolás: ${a1.x - a0.x}`);
    check("a javítás egy teljes letöltés, mentés nélkül; B-t nem érinti", wa.count(ma, "GET /api/worksheet") === 1 && wa.count(ma, "POST /api/worksheet-patch") === 0
      && b1.x === b0.x && wb.count(mb, "GET /api/worksheet") === 0, `A letöltés: ${wa.count(ma, "GET /api/worksheet")}, mentés: ${wa.count(ma, "POST /api/worksheet-patch")}`);
    const after = await until(A, now => now.current);
    check("javítás után a kód újra egyezik, az ellenőrzés bekapcsolva maradt", after.current && !after.off && after.code === sb.code);
  }

  // 7. Újratöltve (a szerver állapota) ugyanaz, mint A-n.
  console.log("7. A szerver állapota");
  {
    const ids = [one, two, g1, g2, g3, typedBox].filter(Boolean);
    const before = await Promise.all(ids.map(async id => ({...(await at(B, id)), text: await text(B, id)})));
    await sleep(1500);
    await openEditor(B, sheet, "", 3000);
    await focusNode(B, ib, middle.id, 1);
    const after = await Promise.all(ids.map(async id => ({...(await at(B, id)), text: await text(B, id)})));
    // Az újratöltés után a nézet más lehet: a dobozok egymáshoz viszonyított helye, mérete és szövege számít.
    const shape = list => list.map(n => `${n.x - list[0].x},${n.y - list[0].y} ${n.w}×${n.h} ${n.text}`).join(" | ");
    check("újratöltve a dobozok helye, mérete és szövege egyezik", shape(before) === shape(after), shape(before) === shape(after) ? "" : shape(before) + "  ≠  " + shape(after));
  }

  check("nincs JS-hiba A-n", !wa.log.errors.length, wa.log.errors.slice(0, 3).join(" ¦ "));
  check("nincs JS-hiba B-n", !wb.log.errors.length, wb.log.errors.slice(0, 3).join(" ¦ "));
  const total = w => { const by = {}; for (const r of w.log.requests) if (r.name.includes("/api/")) by[r.name] = (by[r.name] ?? 0) + 1; return Object.entries(by).map(([k, v]) => `${k}: ${v}`).join(", "); };
  note("A kérései: " + total(wa));
  note("B kérései: " + total(wb));
} catch (e) { console.log("HIBA", e.stack); failures++; } finally { await A.close(); await B.close(); }
console.log(failures ? failures + " hiba" : "Rendben.");
process.exit(failures ? 1 : 0);
