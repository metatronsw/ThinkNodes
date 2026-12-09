// Példány dobozok – működési próba két valódi Chrome-mal (két felhasználó ugyanazon a lapon; nem mérés), a Test projekt
// `test/peldany` próbalapján. Előtte: a szerver leállítva `python3 Tests/Perf/instances-sheet.py`, majd a szerver
// tesztmódban (`run.sh --port:8888 --test`). A lapot módosítja.
// Használat: node Tests/Perf/chrome-instances.mjs
import {launch, sleep, input, openEditor} from "./chrome.mjs";
process.env.TN_MULTI = "1";
const SHEET = process.argv[2] ?? "test/peldany";
const A = await launch({width: 1500, height: 950}), B = await launch({width: 1500, height: 950});
let failures = 0;
const check = (label, ok, detail = "") => { console.log((ok ? "  ✓ " : "  ✗ ") + label + (detail ? " — " + detail : "")); if (!ok) failures++; };
const errors = [];
for (const [name, c] of [["A", A], ["B", B]]) {
  c.listeners.push(m => {
    if (m.method === "Runtime.exceptionThrown") errors.push(name + ": " + (m.params.exceptionDetails?.exception?.description ?? m.params.exceptionDetails?.text));
    if (m.method === "Runtime.consoleAPICalled" && m.params.type === "error") errors.push(name + ": " + m.params.args.map(a => a.value ?? a.description).join(" "));
  });
  await c.send("Runtime.enable");
}
const boxes = c => c.js(`[...document.querySelectorAll('g[data-node]')].map(g => { const r = (g.querySelector('.node-surface') ?? g).getBoundingClientRect();
  return {id: g.dataset.node, x: Math.round(r.x + r.width / 2), y: Math.round(r.y + r.height / 2), w: Math.round(r.width), h: Math.round(r.height),
    name: g.querySelector('.node-name')?.textContent ?? null, comment: g.querySelector('.node-comment-text')?.textContent ?? null,
    text: g.querySelector('.node-text')?.textContent ?? null}; })`);
const by = async (c, id) => (await boxes(c)).find(b => b.id === id);
const names = async (c, ids) => { const all = await boxes(c); return ids.map(id => all.find(b => b.id === id)?.name ?? "–").join(" | "); };
const wires = c => c.js(`document.querySelectorAll('[data-edge].wire').length`);
const problem = c => c.js(`document.querySelector('.canvas-status')?.textContent ?? ""`);
try {
  const ia = input(A), ib = input(B);
  const empty = async (c, io) => { const p = await c.js("__perf.emptyPoint()"); if (p) { await io.click(p.x, p.y); await sleep(500); } };
  const tool = async (c, io, box, name) => {
    await io.click(box.x, box.y); await sleep(500);
    await io.drag([[box.x, box.y]], 1, {button: "right"}); await sleep(600);
    const at = await c.js(`(b => b && !b.disabled ? (r => ({x: r.x + r.width / 2, y: r.y + r.height / 2}))(b.getBoundingClientRect()) : null)(document.querySelector('[data-tool="${name}"] button, button[data-tool="${name}"], [data-tool="${name}"]'))`);
    if (!at) { await io.key("Escape"); return false; }
    await io.click(at.x, at.y); await sleep(700);
    return true;
  };
  const write = async (c, io, id, text) => {
    const b = await by(c, id);
    await io.down("Alt"); await io.click(b.x, b.y, {count: 2}); await io.up("Alt"); await sleep(800);
    await io.key("a", ["ctrl"]); await sleep(100);
    await c.send("Input.insertText", {text}); await sleep(300);
    await io.key("Enter"); await sleep(400); await empty(c, io); await sleep(1500);
  };
  const remove = async (c, io, id) => {
    const b = await by(c, id);
    await io.click(b.x, b.y); await sleep(600);
    for (const type of ["rawKeyDown", "keyUp"]) await c.send("Input.dispatchKeyEvent", {type, key: "Delete", code: "Delete", windowsVirtualKeyCode: 46});
    await sleep(1800);
  };
  const undo = async (c, io) => { await io.down("Control"); await sleep(150); await io.key("z", ["ctrl"]); await sleep(150); await io.up("Control"); await sleep(1800); };
  const added = async (c, known) => (await boxes(c)).filter(b => !known.includes(b.id));
  await openEditor(A, SHEET, "", 2500); await openEditor(B, SHEET, "", 2500);
  let known = ["p1", "p2", "sima", "megj", "cel"];

  console.log("Betöltés (mindkét felhasználónál):");
  for (const [name, c] of [["A", A], ["B", B]]) {
    check(name + ": öt doboz, a példányok neve sorszámmal", (await boxes(c)).length === 5 && await names(c, ["p1", "p2"]) === "Szerver (1) | Szerver (2)", await names(c, ["p1", "p2"]));
    check(name + ": közös szöveg, saját megjegyzés", (await by(c, "p1")).text === "Közös doboz" && (await by(c, "p2")).text === "Közös doboz" && (await by(c, "p1")).comment === null && (await by(c, "p2")).comment === "tartalék gép");
  }
  const wires0 = await wires(A);

  console.log("Shift + Alt + húzás: példánymásolat (A):");
  let s = await by(A, "sima");
  await ia.down("Alt"); await ia.down("Shift");
  await ia.drag([[s.x, s.y], [s.x + 260, s.y + 20]], 14);
  await ia.up("Shift"); await ia.up("Alt"); await sleep(600);
  await ia.key("Escape"); await sleep(300); await empty(A, ia); await sleep(1500);
  let fresh = await added(A, known);
  const i2 = fresh[0]?.id;
  check("egy új doboz jött létre", fresh.length === 1, fresh.map(b => b.id).join(","));
  check("az eredeti (1), a másolat (2), a szöveg közös", await names(A, ["sima", i2]) === "(1) | (2)" && fresh[0]?.text === "Sima doboz", await names(A, ["sima", i2]) + " / " + fresh[0]?.text);
  check("a másolat az elengedés helyén van", Math.abs(fresh[0]?.x - s.x - 260) < 14 && Math.abs(fresh[0]?.y - s.y - 20) < 14, fresh[0]?.x + "," + fresh[0]?.y);
  check("nincs új vonal (sem bekötés az eredetiből, sem másolt vonal)", await wires(A) === wires0, wires0 + " → " + await wires(A));
  check("B is látja: új doboz a sorszámokkal", (await boxes(B)).length === 6 && await names(B, ["sima", i2]) === "(1) | (2)", await names(B, ["sima", i2]));
  known.push(i2);

  console.log("Alt + húzás: sima másolat (A, példányról):");
  let p2 = await by(A, "p2");
  await ia.down("Alt");
  await ia.drag([[p2.x, p2.y], [p2.x + 250, p2.y - 30]], 14);
  await ia.up("Alt"); await sleep(600);
  await ia.key("Escape"); await sleep(300); await empty(A, ia); await sleep(1500);
  fresh = await added(A, known);
  const plain = fresh[0]?.id;
  check("egy új doboz, a vonala is másolódott", fresh.length === 1 && await wires(A) === wires0 + 1, fresh.length + " doboz, " + await wires(A) + " vonal");
  check("a másolat önálló: neve sorszám nélkül, a csoport sorszámai változatlanok", await names(A, [plain, "p1", "p2"]) === "Szerver | Szerver (1) | Szerver (2)", await names(A, [plain, "p1", "p2"]));
  known.push(plain);

  console.log("Helyi menü: Példánymásolat a doboz mellé (B):");
  check("a menüben van a gomb", await tool(B, ib, await by(B, "sima"), "instance-add"));
  await sleep(1500); await empty(B, ib); await sleep(1200);
  fresh = await added(B, known);
  const i3 = fresh[0]?.id;
  const all = await boxes(B);
  check("új doboz, (3) sorszámmal", fresh.length === 1 && await names(B, ["sima", i2, i3]) === "(1) | (2) | (3)", await names(B, ["sima", i2, i3]));
  check("nem takar másik dobozt", !!fresh[0] && all.every(b => b.id === i3 || Math.abs(b.x - fresh[0].x) >= (b.w + fresh[0].w) / 2 || Math.abs(b.y - fresh[0].y) >= (b.h + fresh[0].h) / 2), fresh[0]?.x + "," + fresh[0]?.y);
  check("A is látja", await names(A, ["sima", i2, i3]) === "(1) | (2) | (3)", await names(A, ["sima", i2, i3]));
  known.push(i3);

  console.log("Közös módosítás (B ír, A látja):");
  await write(B, ib, i2, "Átírt szöveg");
  for (const [name, c] of [["B", B], ["A", A]]) {
    const texts = (await boxes(c)).filter(b => ["sima", i2, i3].includes(b.id)).map(b => b.text);
    check(name + ": mindhárom példány szövege átíródott", texts.length === 3 && texts.every(t => t === "Átírt szöveg"), texts.join(" | "));
  }
  check("a többi doboz nem változott", (await by(A, "cel")).text === "Vonal célja" && (await by(A, "p1")).text === "Közös doboz" && (await by(A, plain)).text === "Közös doboz");

  console.log("Átméretezés (A, a kijelölt doboz jobb alsó fogója):");
  let b3 = await by(A, i2); const w0 = b3.w, sizeBefore = (await by(A, "sima")).w;
  await ia.click(b3.x, b3.y); await sleep(500);
  await ia.move(b3.x + b3.w / 2 - 3, b3.y + b3.h / 2 - 3); await sleep(300);
  await ia.drag([[b3.x + b3.w / 2 - 3, b3.y + b3.h / 2 - 3], [b3.x + b3.w / 2 + 57, b3.y + b3.h / 2 + 27]], 12);
  await sleep(400); await empty(A, ia); await sleep(1500);
  const wa = (await by(A, i2)).w;
  check("a húzott példány szélesebb lett", wa > w0 + 20, w0 + " → " + wa);
  check("a többi példány mérete követte (A és B)", (await by(A, "sima")).w > sizeBefore + 20 && (await by(A, i3)).w === (await by(A, "sima")).w && (await by(B, "sima")).w === (await by(B, i3)).w && (await by(B, "sima")).w > sizeBefore + 20,
    [(await by(A, "sima")).w, (await by(A, i3)).w, (await by(B, "sima")).w, (await by(B, i3)).w].join(" / "));

  console.log("Törlés és újraszámozás (A törli a 2.-at):");
  await remove(A, ia, i2);
  check("A: a 3. doboz lett a 2.", !(await by(A, i2)) && await names(A, ["sima", i3]) === "(1) | (2)", await names(A, ["sima", i3]));
  check("B: ugyanaz", !(await by(B, i2)) && await names(B, ["sima", i3]) === "(1) | (2)", await names(B, ["sima", i3]));
  await undo(A, ia);
  check("visszavonva: újra (1) (2) (3) mindkét oldalon", await names(A, ["sima", i2, i3]) === "(1) | (2) | (3)" && await names(B, ["sima", i2, i3]) === "(1) | (2) | (3)", await names(A, ["sima", i2, i3]) + " / " + await names(B, ["sima", i2, i3]));
  await empty(A, ia);
  await remove(B, ib, "sima");
  check("az 1. törlése után a többi előrébb lép (A és B)", await names(A, [i2, i3]) === "(1) | (2)" && await names(B, [i2, i3]) === "(1) | (2)", await names(A, [i2, i3]) + " / " + await names(B, [i2, i3]));
  await empty(B, ib);

  console.log("Más által fogott példány (B kijelöli az 1.-t, A a 2.-at írná):");
  const p1b = await by(B, "p1");
  await ib.click(p1b.x, p1b.y); await sleep(1500);
  p2 = await by(A, "p2");
  await ia.down("Alt"); await ia.click(p2.x, p2.y, {count: 2}); await ia.up("Alt"); await sleep(800);
  await ia.key("a", ["ctrl"]); await A.send("Input.insertText", {text: "Tiltott módosítás"}); await sleep(300);
  await ia.key("Enter"); await sleep(900);
  const message = await problem(A);
  await empty(A, ia); await sleep(1200);
  check("A: a szöveg visszaállt, üzenettel", (await by(A, "p2")).text === "Közös doboz" && /példány/i.test(message), (await by(A, "p2")).text + " / " + message);
  check("B: a fogott példány változatlan", (await by(B, "p1")).text === "Közös doboz" && (await by(B, "p2")).text === "Közös doboz");
  p2 = await by(A, "p2");
  await ia.drag([[p2.x, p2.y], [p2.x + 60, p2.y - 50]], 10); await sleep(1500);
  check("mozgatni közben is lehet (a hely saját)", Math.abs((await by(A, "p2")).y - p2.y + 50) < 12, p2.y + " → " + (await by(A, "p2")).y);
  await empty(A, ia); await empty(B, ib); await sleep(1200);
  await write(A, ia, "p2", "Szabad módosítás");
  check("elengedés után módosítható, mindkét oldalon", (await by(A, "p1")).text === "Szabad módosítás" && (await by(B, "p1")).text === "Szabad módosítás" && (await by(B, "p2")).text === "Szabad módosítás", (await by(A, "p1")).text + " / " + (await by(B, "p2")).text);

  console.log("Leválasztás és egyedül maradt példány:");
  check("a menüben van Leválasztás", await tool(A, ia, await by(A, "p2"), "instance-detach"));
  await sleep(800); await empty(A, ia); await sleep(1500);
  check("a leválasztott és az egyedül maradt doboz neve sorszám nélkül (A és B)", await names(A, ["p1", "p2"]) === "Szerver | Szerver" && await names(B, ["p1", "p2"]) === "Szerver | Szerver", await names(A, ["p1", "p2"]) + " / " + await names(B, ["p1", "p2"]));
  check("egyedül maradt példányon nincs Leválasztás gomb", !(await tool(A, ia, await by(A, "p1"), "instance-detach")));
  await empty(A, ia);
  await write(A, ia, "p1", "Csak az egyik");
  check("a leválasztott már nem követi", (await by(B, "p1")).text === "Csak az egyik" && (await by(B, "p2")).text === "Szabad módosítás", (await by(B, "p1")).text + " / " + (await by(B, "p2")).text);

  console.log("Újratöltve (a szerverről):");
  await sleep(1500);
  await openEditor(A, SHEET, "", 2500);
  check("a dobozok száma egyezik B-vel", (await boxes(A)).length === (await boxes(B)).length, (await boxes(A)).length + " / " + (await boxes(B)).length);
  check("sorszámok és szövegek megmaradtak", await names(A, [i2, i3, "p1", "p2"]) === "(1) | (2) | Szerver | Szerver" && (await by(A, i3)).text === "Átírt szöveg", await names(A, [i2, i3, "p1", "p2"]));
  check("megjegyzések megmaradtak", (await by(A, "p2")).comment === "tartalék gép" && (await by(A, "megj")).comment?.replace(/\s/g, "") === "ezamegjegyzésadobozalatt");
  check("nincs hiba a konzolon", errors.length === 0, errors.slice(0, 6).join(" | "));
} catch (e) { console.log("HIBA", e.stack); failures++; } finally { await A.close(); await B.close(); }
console.log(failures ? failures + " hiba" : "Rendben.");
