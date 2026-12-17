// A kereső parancsmódja (Public/commands.js): a parancssor értelmezése, sorai, szürke kiegészítése és a Tab, az MCP-
// eszközök lefedettsége, az ismétlődő és magányos dobozok, a vonalgráf (a szerver
// LineGraph.swift párja, ugyanazzal a próbalappal, mint a lineGraphFindsLinesAndShortestPaths Swift-teszt), és a
// kompozíció középre tolása.
import {assert, passed} from "./soft-assert.mjs";
import {readFileSync} from "node:fs";
const {parseCommand, commandRows, commandGhost, completeCommand, commands, mcpSkipped, plainWord, duplicateGroups, isolatedBoxes,
  linesOf, shortestPaths, centeringShift, shiftSheet, compositionBounds, objectKinds, objectsOfKind} = await import("../../Public/commands.js");

// Értelmezés, sorok (az első az Enteré), szürke kiegészítés és Tab (a következő elágazásig).
const context = {colors: [{id: 0, name: "Vászon"}, {id: 2, name: "Kék"}, {id: 3, name: "Kékeszöld"}, {id: 4, name: "Piros"}]};
const rows = input => commandRows(parseCommand(input, context), context);
const titles = input => rows(input).map(row => row.title);
const ghost = input => commandGhost(input, rows(input)[0]);
const tab = input => completeCommand(input, context);
assert.deepEqual(titles("/vo"), ["/vonalak", "/vonaltípus", "/vonalméret", "/vonalstílus"], "előtag: a lehetséges parancsok");
assert.equal(rows("/vo")[0].command.name, "vonalak", "az első sor: Enterre ez fut");
assert.equal(ghost("/vo"), "nalak", "az első sor vége szürkén");
assert.equal(tab("/vo"), "/vonal", "Tab: a következő elágazásig");
assert.equal(tab("/vonal"), "/vonal", "elágazásnál a Tab nem ír semmit");
assert.equal(tab("/vonala"), "/vonalak ", "egyetlen lehetőség: a teljes szó és szóköz");
assert.equal(tab("/na"), "/nagy", "nagybetűs / nagyítás elágazása");
assert.equal(tab("/ut"), "/út ", "ékezet nélkül is (a parancs ékezetes alakjával)");
assert.equal(tab("/ö"), "/össze", "ékezetes beírás: csak az ékezetesen egyezők (az origó nem), a közös elejükig");
assert.deepEqual(titles("/ö").sort(), ["/összeköt", "/összeskijelölése"], "ékezetes beírás: az origó nem");
assert.ok(["/összeköt", "/origó"].every(title => titles("/o").includes(title)), "ékezet nélkül mindkettő");
assert.equal(ghost("/ut"), "", "ékezet nélkül teljes szó: nincs kiegészítés");
assert.equal(rows("/ut")[0].command.name, "út", "ékezet nélkül is az");
assert.deepEqual(titles("/vonalak k"), ["/vonalak ki", "/vonalak köztük"], "a szavak lehetőségei");
assert.equal(ghost("/vonalak k"), "i", "az első szó vége");
assert.equal(ghost("/vonalak ko"), "ztük", "ékezet nélkül is kiegészül");
assert.equal(tab("/vonalak ko"), "/vonalak köztük", "Tab: a teljes szó");
assert.equal(tab("/vonalak k"), "/vonalak k", "ki / köztük: elágazás");
assert.equal(rows("/vonalak köztük")[0].value, "between", "teljes szó: az értéke");
assert.deepEqual(titles("/vonalak "), ["/vonalak", "/vonalak ki", "/vonalak be", "/vonalak köztük"], "szó nélkül az alap elöl");
assert.ok(rows("/vonalak xyz")[0].error, "ismeretlen szó: hibás sor");
assert.deepEqual(rows("/xyz"), [], "ismeretlen parancs: üres lista");
assert.ok(rows("/").length >= 40, "üres parancsszó: minden parancs a listában");
assert.equal(rows("/k")[0].command.name, "középre", "egy betű: az első találat (a lista sorrendjében)");
// Szót váró parancs: a puszta sor csak kiegészít, szóköz után a szavak listája.
assert.ok(rows("/forma")[0].complete, "szót váró parancs: az Enter kiegészít");
assert.equal(ghost("/form"), "a ", "a kiegészítés a szóközig");
assert.equal(rows("/forma ")[0].title, "/forma lekerekített", "szóköz után az első szó");
assert.equal(tab("/forma f"), "/forma fordított ", "több szavas érték: a közös elejük");
assert.deepEqual(titles("/közöshasználat "), ["/közöshasználat", "/közöshasználat be", "/közöshasználat ki", "/közöshasználat alap"]);
assert.equal(rows("/kozoshasznalat ki")[0].value, false, "közös használat: saját állapot");
assert.equal(rows("/forma romb")[0].value, "diamond", "forma szóval");
// Értékek: szám, szöveg, szín.
assert.equal(rows("/betűméret 20")[0].value, 20, "szám");
assert.equal(rows("/betu 20")[0].command.name, "betűméret", "egyértelmű előtag szóköz előtt");
assert.match(rows("/betűméret 5")[0].error, /10–10000/, "tartományon kívül: hibaüzenet");
assert.match(rows("/betűméret nagy")[0].error, /Számot/, "nem szám");
assert.equal(rows("/betűméret auto")[0].value, "auto", "szó és szám is lehet");
assert.equal(rows("/nagyítás 150%")[0].value, 150, "százalékjellel is");
assert.equal(rows("/vonalméret 2")[0].value, 2, "a vonalméret száma");
assert.equal(rows("/doboz Hello világ")[0].value, "Hello világ", "szöveg szóközzel");
assert.equal(rows("/doboz ")[0].value, undefined, "szöveg nélkül is futtatható");
assert.deepEqual(titles("/szín ke"), ["/szín kék", "/szín kékeszöld"], "palettaszín névvel");
assert.equal(tab("/szin ke"), "/szín kék", "Tab: a közös elejük (kék / kékeszöld)");
assert.equal(rows("/szín kék")[0].value, 2, "a palettaszín sorszáma");
assert.equal(rows("/szín #FF8800")[0].value, "#ff8800", "közvetlen szín");
assert.equal(rows("/szín 4")[0].value, 4, "palettaszín sorszámmal");
assert.ok(rows("/szín zöldes")[0].error, "ismeretlen szín");
assert.equal(rows("/szövegszín auto")[0].value, 1, "automatikus betűszín");
assert.equal(rows("/keretvastagság 4,5")[0].value, 4.5, "keret vastagsága, tizedesvesszővel");
assert.equal(rows("/keretvastagság alap")[0].value, "auto", "keret: alapvastagság");
assert.match(rows("/keretvastagság 40")[0].error, /0,5–32/, "keret: tartományon kívül");
assert.deepEqual(titles("/újf"), ["/újfájl"], "új fájl létrehozása");
assert.ok(rows("/törlés most")[0].error, "értéket nem váró parancs");
// Minden parancsnév egy szó, és egyedi (ékezet nélkül is).
assert.ok(commands.every(command => !/\s/.test(command.name)), "a parancsnevek egy szavasak");
assert.equal(new Set(commands.map(command => plainWord(command.name))).size, commands.length, "egyedi parancsnevek");

// Szabály (AGENTS.md): a Mcp.swift minden eszköze vagy parancs (`mcp` mező), vagy indokkal a `mcpSkipped`-ben.
const mcpSource = readFileSync(new URL("../../Sources/ThinkMcp/Mcp.swift", import.meta.url), "utf8");
const tools = [...mcpSource.matchAll(/^ {8}\("([a-z_]+)", (?:true|false),/gm)].map(match => match[1]);
assert.ok(tools.length > 30, "az MCP-eszközök listája olvasható");
const covered = new Set(commands.flatMap(command => command.mcp ?? []));
for (const tool of tools) assert.ok(covered.has(tool) || mcpSkipped[tool], "MCP-eszköz parancs vagy indoklás nélkül: " + tool);
for (const tool of [...covered, ...Object.keys(mcpSkipped)]) assert.ok(tools.includes(tool), "nem létező MCP-eszköz: " + tool);
for (const tool of covered) assert.ok(!mcpSkipped[tool], "parancs is és kihagyott is: " + tool);

// A helyi menü sorai (quick-tools.json): a Tulajdonságok a legalsó sor első gombja, a színválasztó a sora elején áll, a
// Tulajdonságok panelre került gombok nincsenek benne.
{
  const {layouts} = JSON.parse(readFileSync(new URL("../../Public/quick-tools.json", import.meta.url), "utf8"));
  for (const [type, layout] of Object.entries(layouts)) {
    if (type === "batch") continue;
    const list = layout.rows ?? layout.after;
    assert.equal(list.at(-1)[0], "properties", type + ": Tulajdonságok a legalsó sor elején");
    for (const row of list) for (const color of ["fill", "line-color"]) assert.ok(!row.includes(color) || row[0] === color, type + ": a színválasztó elöl");
    for (const id of [...list, ...(layout.before ?? [])].flat())
      assert.ok(!["text-color", "frame-width", "tags", "copy-link", "log-link", "link-add", "link-remove", "link-public", "file-public"].includes(id), type + ": panelre került gomb: " + id);
  }
  for (const type of ["text", "code", "table", "csv"]) assert.ok(["background-free", "elevation"].every(id => layouts[type].rows.flat().includes(id)), type + ": keret nélkül, kiemelés a menüben");
}

// Ismétlődő és magányos dobozok.
const plain = (id, text, extra = {}) => ({id, type: "box", text, position: {x: 0, y: 0}, ...extra});
const sample = [plain("a", "Kód"), plain("b", "Kód"), plain("c", "Kód", {name: "más"}), plain("d", "Teszt"), plain("e", "Teszt"), plain("f", "Egyedi"),
  plain("g", "Kód", {parent: "k"}), plain("k", "Konténer"), plain("l", "Konténer"), {id: "j", type: "junction", position: {x: 0, y: 0}}];
assert.deepEqual(duplicateGroups(sample), [["a", "b", "g"], ["d", "e"]], "azonos szöveg és név (a konténer nem)");
assert.deepEqual(duplicateGroups(sample, "tes"), [["d", "e"]], "szűrés szöveggel");
assert.deepEqual(isolatedBoxes(sample, [{id: "x", source: "a", target: {node: "d"}}]), ["b", "c", "e", "f", "l"], "vonal nélküli dobozok");

// Összes kijelölése fajta szerint (McpObjects / ObjectKinds.swift a párja: a fajták egyezzenek).
{
  const kinds = [...readFileSync(new URL("../../Sources/ThinkRender/ObjectKinds.swift", import.meta.url), "utf8")
    .matchAll(/^    case ([^\n]+)$/gm)].flatMap(match => match[1].split(",").map(part => part.trim()))
    .map(part => part.match(/= "([a-z_]+)"/)?.[1] ?? part).filter(name => /^[a-z_]+$/.test(name));
  assert.deepEqual(objectKinds.map(kind => kind.value), kinds.slice(0, objectKinds.length), "a fajták sorrendje a Swift ObjectKind szerint");
  assert.equal(new Set(kinds.slice(0, objectKinds.length)).size, objectKinds.length, "a Swift fajtái");
  const items = [...sample, {id: "w", type: "preview", link: {kind: "web", target: "a.web"}}, {id: "s", type: "box", link: {kind: "sheet", target: "x"}},
    {id: "t", type: "table"}, {id: "v", type: "csv"}, {id: "i", type: "image"}, {id: "o", type: "code"}, {id: "m", type: "text"}, {id: "h", type: "chart"},
    {id: "u", type: "audio"}, {id: "p", type: "document"}, plain("e2", "Kiemelt", {elevated: true})];
  const wires = [{id: "x", source: "a", target: {node: "d"}}, {id: "y", sourcePoint: {x: 0, y: 0}, target: {point: {x: 1, y: 1}}}];
  const of = kind => objectsOfKind(items, wires, kind);
  assert.deepEqual(of("lines"), {nodes: [], edges: ["x", "y"]}, "minden vonal");
  assert.deepEqual(of("boxes").nodes, ["a", "b", "c", "d", "e", "f", "g", "l", "e2"], "sima dobozok (konténer, link, web nélkül)");
  assert.deepEqual(of("containers").nodes, ["k"], "konténer");
  assert.deepEqual(of("junctions").nodes, ["j"], "csomópont");
  assert.deepEqual(of("web").nodes, ["w"], "web");
  assert.deepEqual(of("links").nodes, ["s"], "linkes doboz");
  assert.deepEqual(of("tables").nodes, ["t", "v"], "táblázat és CSV");
  for (const [kind, id] of [["images", "i"], ["code", "o"], ["text_files", "m"], ["charts", "h"], ["audio", "u"], ["documents", "p"], ["elevated", "e2"]])
    assert.deepEqual(of(kind).nodes, [id], kind);
  const parsed = parseCommand("/összeskijelölése kép");
  assert.equal(parsed?.command?.name, "összeskijelölése", "a parancs");
}

// Vonalgráf: a → b → d, a → c → d, d → e; a → j (csomópont) → f és j → g; h magában; szabad végű vonal.
const box = (id, x, y) => ({id, type: "box", position: {x, y}, width: 100, height: 50});
const nodes = [box("a", 0, 0), box("b", 300, -100), box("c", 300, 100), box("d", 600, 0), box("e", 900, 0),
  {id: "j", type: "junction", position: {x: 600, y: 300}, width: 10, height: 10}, box("f", 900, 250), box("g", 900, 350), box("h", 0, 600)];
const wire = (id, source, target) => ({id, source, target: {node: target}, type: "straight"});
const edges = [wire("ab", "a", "b"), wire("bd", "b", "d"), wire("ac", "a", "c"), wire("cd", "c", "d"), wire("de", "d", "e"),
  wire("aj", "a", "j"), wire("jf", "j", "f"), wire("jg", "j", "g"), {id: "free", source: "a", target: {point: {x: 0, y: 900}}, type: "straight"}];
const ids = list => list.map(edge => edge.id);
assert.deepEqual(ids(linesOf(nodes, edges, ["a"], {direction: "out"})), ["ab", "ac", "aj", "jf", "jg"], "kimenők csomóponton át");
assert.deepEqual(ids(linesOf(nodes, edges, ["d"], {direction: "in"})), ["bd", "cd"], "bejövők");
assert.deepEqual(ids(linesOf(nodes, edges, ["d"])), ["bd", "cd", "de"], "mindkettő");
assert.deepEqual(ids(linesOf(nodes, edges, ["f"], {direction: "in"})), ["aj", "jf"], "bejövő csomóponton át");
assert.deepEqual(ids(linesOf(nodes, edges, ["h"])), [], "magányos doboz");
assert.deepEqual(ids(linesOf(nodes, edges, ["a", "b", "d"], {between: true})), ["ab", "bd"], "egymás közti vonalak");
assert.deepEqual(ids(linesOf(nodes, edges, ["a", "f"], {between: true})), ["aj", "jf"], "egymás közti vonalak csomóponton át");
const key = path => path.boxes.join(",") + "|" + path.lines.join(",");
assert.deepEqual(shortestPaths(nodes, edges, "a", "e").map(key).sort(), ["a,b,d,e|ab,bd,de", "a,c,d,e|ac,cd,de"], "két egyforma út");
assert.deepEqual(shortestPaths(nodes, edges, "a", "f").map(key), ["a,f|aj,jf"], "a csomópont nem lépés");
assert.equal(shortestPaths(nodes, edges, "a", "e", {limit: 1}).length, 1, "legfeljebb limit");
assert.equal(shortestPaths(nodes, edges, "e", "a").length, 0, "visszafelé irányban nincs");
assert.equal(shortestPaths(nodes, edges, "e", "a", {directed: false}).length, 2, "irány nélkül van");
assert.deepEqual(shortestPaths(nodes, edges, "f", "g", {directed: false}).map(key), ["f,g|jf,jg"], "csomóponton át irány nélkül");
assert.equal(shortestPaths(nodes, edges, "a", "e", {maxSteps: 2}).length, 0, "lépéskorlát");
assert.equal(shortestPaths(nodes, edges, "a", "h", {directed: false}).length, 0, "nem összekötött");

// Középre: a befoglaló téglalap közepe a 0, 0 pontra; a dobozok egymáshoz képest nem mozdulnak, a töréspontok és a
// szabad végek velük mennek.
const sheet = {nodes: [box("p", 1000, 500), box("q", 1400, 700)],
  edges: [{id: "pq", source: "p", target: {node: "q"}, type: "circuit", via: [[1200, 500], [1200, 700]], viaAt: [1000, 500, 1400, 700], hops: [[1200, 600]]},
    {id: "loose", source: "q", target: {point: {x: 1500, y: 800}}, type: "straight"}]};
const before = compositionBounds(sheet.nodes, sheet.edges);
assert.deepEqual(before, {left: 950, top: 475, right: 1500, bottom: 800}, "befoglaló téglalap a szabad véggel");
const shift = centeringShift(sheet.nodes, sheet.edges);
assert.deepEqual(shift, {dx: -1225, dy: -638}, "eltolás egész számokra");
shiftSheet(sheet.nodes, sheet.edges, shift);
assert.deepEqual(sheet.nodes.map(node => [node.position.x, node.position.y]), [[-225, -138], [175, 62]], "dobozok együtt");
assert.equal(sheet.nodes[1].position.x - sheet.nodes[0].position.x, 400, "az egymáshoz mért hely változatlan");
assert.deepEqual(sheet.edges[0].via, [[-25, -138], [-25, 62]], "töréspontok");
assert.deepEqual(sheet.edges[0].viaAt, [-225, -138, 175, 62], "a töréspontok alapja");
assert.deepEqual(sheet.edges[0].hops, [[-25, -38]], "hidak");
assert.deepEqual(sheet.edges[1].target.point, {x: 275, y: 162}, "szabad vég");
assert.equal(centeringShift(sheet.nodes, sheet.edges), null, "már középen");
assert.equal(centeringShift([], []), null, "üres lap");
passed("commands.mjs: rendben");
