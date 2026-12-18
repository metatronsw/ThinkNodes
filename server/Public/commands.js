// A kereső parancsmódja (`/` az első jel): a parancsok listája, a beírt szöveg értelmezése, a választható sorok és a
// kiegészítés, valamint a parancsok állapot nélküli számításai (vonalak gráfja, ismétlődő és magányos dobozok, a
// kompozíció középre tolása). A végrehajtás (kijelölés, módosítás, visszavonás) az editor.js-ben van (runCommand); itt
// csak a beírt szövegből és a lap adataiból számolunk.
//
// Szabály (AGENTS.md): minden MCP-eszköz, amely az ember számára is értelmesen használható, itt is parancs (a parancs
// `mcp` mezője nevezi meg); amelyik nem, az `mcpSkipped`-be kerül az indokával. A Tests/Editor/commands.mjs ellenőrzi,
// hogy a Mcp.swift minden eszköze szerepel valahol.
//
// A vonalgráf a szerver LineGraph.swift párja (MCP: find_lines, find_path): ugyanazok a szabályok – a csomópont nem
// doboz, a rajta átmenő vonal egy kapcsolat, csak dobozra kötött mindkét végű vonal számít.

import {lineAppearances, lineTypes, shapes} from "./geometry.js?v=81";

/// Kisbetűs, ékezet nélküli alak: a parancsszavak így ékezet nélkül is beírhatók („ut” → „út”). A hossz nem változik
/// (az ékezetes betű egy betű marad), így az ékezet nélküli egyezés hossza az eredeti szövegre is érvényes.
export function plainWord(text) {
  return (text ?? "").toLocaleLowerCase("hu").normalize("NFD").replace(/[̀-ͯ]/g, "");
}

// Az előtaggal kezdődő elemek: ékezetes beírásnál csak az ékezetesen is egyezők („ö” nem hozza az „o”-t), egyébként
// ékezet nélkül hasonlítva („o” hozza az „ö”-t is).
function startingWith(list, typed, wordOf) {
  const lower = typed.toLocaleLowerCase("hu"), plain = plainWord(typed);
  if (lower !== plain) {
    const strict = list.filter(item => wordOf(item).toLocaleLowerCase("hu").startsWith(lower));
    if (strict.length) return strict;
  }
  return list.filter(item => plainWord(wordOf(item)).startsWith(plain));
}

const words = (entries, summary = () => "") => Object.entries(entries).map(([value, label]) =>
  ({word: label.toLocaleLowerCase("hu"), value, summary: summary(value, label)}));
// A téma palettája (a kereső híváskor adja meg: context.colors = [{id, name}]): a színek neve a választható szó.
const paletteWords = context => (context.colors ?? []).filter(color => color.name)
  .map(color => ({word: color.name.toLocaleLowerCase("hu"), value: color.id, summary: color.id === 0 ? "a vászon színe" : "palettaszín " + color.id}));
const onOff = [{word: "be", value: true, summary: "bekapcsolás"}, {word: "ki", value: false, summary: "kikapcsolás"}];

/// Objektumfajták az `/összeskijelölése` parancshoz és a `find_objects` MCP-eszközhöz (McpObjects.swift `ObjectKind` a
/// párja, a szavak és a szabályok egyezzenek). A `value` az MCP `kind` értéke.
export const objectKinds = [
  {word: "vonal", value: "lines", summary: "minden vonal"},
  {word: "doboz", value: "boxes", summary: "sima dobozok (konténer, link és .web nélkül)"},
  {word: "csomópont", value: "junctions", summary: "a vonalak csomópontjai"},
  {word: "konténer", value: "containers", summary: "a tartalmat hordozó dobozok"},
  {word: "táblázat", value: "tables", summary: "táblázat és CSV"},
  {word: "kép", value: "images", summary: "képek"},
  {word: "web", value: "web", summary: ".web weboldalak"},
  {word: "kód", value: "code", summary: "kódfájlok"},
  {word: "szövegfájl", value: "text_files", summary: "szöveg- és Markdown-fájlok"},
  {word: "grafikon", value: "charts", summary: "grafikonok"},
  {word: "hang", value: "audio", summary: "hangfájlok"},
  {word: "dokumentum", value: "documents", summary: "PDF, Office és más dokumentumok"},
  {word: "link", value: "links", summary: "munkalapra vagy külső címre mutató dobozok"},
  {word: "kiemelt", value: "elevated", summary: "a Kiemelt dobozok"},
];

/// A lap adott fajtájú objektumai (`objectKinds` `value`): {nodes, edges} azonosítókkal, a lap sorrendjében. A szerkesztő
/// a dobozzal kötött dobozt `preview` típusúnak tartja, a tárolt lap `box`-nak: mindkettő doboz.
export function objectsOfKind(nodes, edges, kind) {
  if (kind === "lines") return {nodes: [], edges: edges.map(edge => edge.id)};
  const containers = new Set(nodes.map(node => node.parent).filter(Boolean));
  const boxLike = node => node.type === "box" || node.type === "preview";
  const test = {
    boxes: node => boxLike(node) && !node.link && !containers.has(node.id),
    junctions: node => node.type === "junction",
    containers: node => containers.has(node.id),
    tables: node => node.type === "table" || node.type === "csv" || node.type === "xlsx",
    images: node => node.type === "image",
    web: node => boxLike(node) && node.link?.kind === "web",
    code: node => node.type === "code",
    text_files: node => node.type === "text",
    charts: node => node.type === "chart",
    audio: node => node.type === "audio",
    documents: node => node.type === "document",
    links: node => boxLike(node) && !!node.link && node.link.kind !== "web",
    elevated: node => node.elevated === true,
  }[kind];
  return {nodes: test ? nodes.filter(test).map(node => node.id) : [], edges: []};
}

/// A parancsok. Mezők:
/// - `name` (egy szó), `symbol` (ikon), `summary` (rövid leírás), `mcp`: a megfelelő MCP-eszköz(ök);
/// - `args`: választható szavak ({word, value, summary}; lehet függvény is, ami a context-ből adja), `param`: szabad
///   érték a szó helyén ({kind: "number" | "text" | "color", hint, min, max});
/// - `argRequired`: a parancs csak szóval / értékkel futtatható (a puszta parancs során az Enter kiegészít);
/// - `edits`: módosít (csak szerkeszthető lapon); `boxes`: kijelölt dobozok száma ("some" legalább egy, 2 pontosan kettő).
export const commands = [
  // Kijelölés és keresés a lapon
  {name: "vonalak", symbol: "list", boxes: "some", mcp: ["find_lines"], summary: "A kijelölt dobozok vonalainak kijelölése",
    args: [{word: "ki", value: "out", summary: "csak a kimenők"}, {word: "be", value: "in", summary: "csak a bejövők"},
      {word: "köztük", value: "between", summary: "csak a kijelöltek egymás közti vonalai"}]},
  {name: "vonaltípus", symbol: "route", edits: true, mcp: ["edit_sheet"], summary: "A kijelölt vonalak típusa", argRequired: true,
    args: words(lineTypes, value => value === "circuit" ? "automatikusan vezetett, ferde sarkú" : "")},
  {name: "vonalméret", symbol: "route", edits: true, mcp: ["edit_sheet"], summary: "A kijelölt vonalak vastagsága (1–3)", argRequired: true,
    args: [{word: "vékony", value: 1}, {word: "közepes", value: 2}, {word: "vastag", value: 3}].map(arg => ({...arg, summary: String(arg.value)})),
    param: {kind: "number", min: 1, max: 3, hint: "1–3"}},
  {name: "vonalstílus", symbol: "route", edits: true, mcp: ["edit_sheet"], summary: "A kijelölt vonalak megjelenése", argRequired: true, args: words(lineAppearances)},
  {name: "út", symbol: "route", boxes: 2, mcp: ["find_path"], summary: "A legrövidebb út két kijelölt doboz között (dobozok és vonalak)",
    args: [{word: "iránytalan", value: "undirected", summary: "a vonalak irányától függetlenül"}]},
  {name: "magányos", symbol: "box-empty", mcp: ["check_sheet"], summary: "A vonal nélküli dobozok kijelölése"},
  {name: "ismétlődők", symbol: "copy", mcp: ["read_sheet"], summary: "Az azonos szövegű és nevű dobozok kijelölése (szűrhető szöveggel)",
    param: {kind: "text", hint: "szöveg, amit tartalmazzon"}},
  {name: "ellenőrzés", symbol: "check", mcp: ["check_sheet"], summary: "A lap ellenőrzése (átfedés, vonal dobozon át, kilógó szöveg …): a hibás elemek kijelölése"},
  // Szerkesztés
  {name: "összeköt", symbol: "link", boxes: 2, edits: true, mcp: ["connect_boxes"], summary: "A két kijelölt doboz összekötése (alapból Circuit vonallal)",
    args: [{word: "circuit", value: "circuit", summary: "automatikusan vezetett, ferde sarkú"}, {word: "egyenes", value: "straight", summary: "egyenes vonal"},
      {word: "ív", value: "sCurve", summary: "ívelt vonal"}]},
  {name: "összeskijelölése", symbol: "list", mcp: ["find_objects"], argRequired: true, summary: "A lap összes adott típusú objektumának kijelölése",
    args: objectKinds.map(({word, value, summary}) => ({word, value, summary}))},
  {name: "középre", symbol: "center", edits: true, summary: "Az egész kompozíció a vászon közepére (a dobozok egymáshoz képest nem mozdulnak)"},
  {name: "doboz", symbol: "plus", edits: true, mcp: ["add_to_sheet"], summary: "Új doboz a nézet közepén (a megadott szöveggel)", param: {kind: "text", hint: "szöveg"}},
  {name: "név", symbol: "title-outside", edits: true, mcp: ["edit_sheet"], summary: "A kijelölt doboz szövege (vonalnál a címkéje); szöveg nélkül szerkesztés a vásznon",
    param: {kind: "text", hint: "új szöveg"}},
  {name: "törlés", symbol: "trash", edits: true, mcp: ["edit_sheet"], summary: "A kijelölt objektumok törlése"},
  {name: "rendezés", symbol: "layout-down", edits: true, mcp: ["arrange_sheet"], argRequired: true,
    summary: "Dobozok rendezése: több kijelölt dobozzal csak azok, kijelölt konténerrel a tartalma, egyébként az egész lap",
    args: [["down", "lefelé", "fa lefelé"], ["right", "jobbra", "fa jobbra"], ["grid", "rács", "rácsba"], ["radial", "sugaras", "a középpont körül"],
      ["playful", "laza", "laza, kézzel rajzolt hatás"], ["layered", "rétegzett", "folyamat, rétegekben"]].map(([value, word, summary]) => ({word, value, summary}))},
  {name: "igazítás", symbol: "box-align-left", edits: true, mcp: ["edit_sheet"], argRequired: true, summary: "A kijelölt dobozok igazítása oszlopba vagy sorba",
    args: [["left", "bal", "bal szélük egy vonalba"], ["right", "jobb", "jobb szélük egy vonalba"], ["top", "fent", "felső szélük egy vonalba"],
      ["bottom", "lent", "alsó szélük egy vonalba"], ["center", "függőleges", "függőleges közepük egy vonalba"],
      ["middle", "vízszintes", "vízszintes közepük egy vonalba"]].map(([value, word, summary]) => ({word, value, summary}))},
  {name: "elosztás", symbol: "distribute-x", edits: true, mcp: ["edit_sheet"], argRequired: true, summary: "Legalább három kijelölt doboz egyenlő közökkel",
    args: [{word: "vízszintes", value: "x", summary: "vízszintesen"}, {word: "függőleges", value: "y", summary: "függőlegesen"}]},
  {name: "újravezetés", symbol: "route", edits: true, summary: "A Circuit vonalak újravezetése (a kijelöltek, vagy az egész lapé)"},
  {name: "törzs", symbol: "bundle", edits: true, mcp: ["bundle_lines"], summary: "Közös törzs: a kijelölt dobozok egyforma Circuit vonalai, vagy a kijelölt vonalak együtt indulnak, és később ágaznak szét (szó nélkül vált)",
    args: [{word: "be", value: true, summary: "közös törzsön"}, {word: "ki", value: false, summary: "külön (vonalnál: sosem kötegelt)"},
      {word: "alap", value: "default", summary: "vonalnál: a doboz beállítása és az automatikus szabály szerint"}]},
  {name: "leválasztás", symbol: "unlink", edits: true, argRequired: true, summary: "A kijelölt vonal végének leválasztása a dobozról",
    args: [{word: "kezdőpont", value: "source", summary: "a vonal eleje"}, {word: "végpont", value: "target", summary: "a vonal vége"}]},
  // Megjelenés
  {name: "forma", symbol: "shape", edits: true, mcp: ["edit_sheet"], argRequired: true, summary: "A kijelölt dobozok formája", args: words(shapes)},
  {name: "szín", symbol: "palette", edits: true, mcp: ["edit_sheet"], argRequired: true, summary: "A kijelölt dobozok háttérszíne (Keret nélkül: a szöveg színe), vonalaké a színe",
    args: paletteWords, param: {kind: "color", hint: "paletta neve, sorszáma vagy #rrggbb"}},
  {name: "szövegszín", symbol: "palette", edits: true, mcp: ["edit_sheet"], argRequired: true, summary: "A kijelölt dobozok betűszíne (magától a dobozhoz illő)",
    args: context => [{word: "auto", value: 1, summary: "a dobozhoz illő, automatikus szín"}, ...paletteWords(context).filter(item => item.value !== 0)], param: {kind: "color", hint: "paletta neve, sorszáma vagy #rrggbb"}},
  {name: "betűméret", symbol: "title-outside", edits: true, mcp: ["edit_sheet"], argRequired: true, summary: "A kijelölt dobozok betűmérete",
    args: [{word: "auto", value: "auto", summary: "AutoSize: a betűméret a dobozhoz igazodik"}], param: {kind: "number", min: 10, max: 10000, hint: "10–10000"}},
  {name: "nagybetűs", symbol: "uppercase", edits: true, mcp: ["edit_sheet"], summary: "NAGYBETŰS szöveg a kijelölt dobozokon (be / ki; szó nélkül vált)", args: onOff},
  {name: "kiemelés", symbol: "elevation", edits: true, mcp: ["edit_sheet"], summary: "A kijelölt dobozok kiemelése (be / ki; szó nélkül vált)", args: onOff},
  {name: "keretvastagság", symbol: "box-empty", edits: true, mcp: ["edit_sheet"], argRequired: true, summary: "A kijelölt képek és előnézetes dobozok keretének vastagsága",
    args: [{word: "alap", value: "auto", summary: "az alapvastagság"}], param: {kind: "number", min: .5, max: 32, hint: "0,5–32"}},
  {name: "nyersnézet", symbol: "code", edits: true, mcp: ["edit_sheet"], summary: "A kijelölt .md dobozok a formázott nézet helyett a Markdown-forrást mutatják (be / ki; szó nélkül vált)", args: onOff},
  {name: "tördelésnélkül", symbol: "no-wrap", edits: true, mcp: ["edit_sheet"], summary: "Disable Wrap: a kijelölt szöveg- és kódfájlok hosszú sorai nem törnek, vízszintesen görgethetők (be / ki; szó nélkül vált)", args: onOff},
  {name: "fájlnév", symbol: "wire-label-above", edits: true, mcp: ["edit_sheet"], summary: "A fájlnév a kijelölt fájldobozok fölött (be / ki; szó nélkül vált)", args: onOff},
  {name: "közöshasználat", symbol: "users", edits: true, mcp: ["edit_sheet"], summary: "Élő .web dobozon a műveleteid és a begépelt szöveg a többieknél is megjelenik (szó nélkül vált)",
    args: [{word: "be", value: true, summary: "közös: mindenki ugyanazt látja"}, {word: "ki", value: false, summary: "saját állapot: csak az aloldal és a görgetés követ"},
      {word: "alap", value: "auto", summary: "közös, külső szkriptű oldalnál saját"}]},
  {name: "animáció", symbol: "play", edits: true, mcp: ["edit_sheet"], argRequired: true, summary: "A kijelölt dobozok animációja",
    args: [["none", "nincs"], ["pulse", "pulzálás"], ["blink", "villogás"], ["rock", "ringatózás"], ["hop", "ugrálás"]].map(([value, word]) => ({word, value, summary: ""}))},
  {name: "nyíl", symbol: "right", edits: true, mcp: ["edit_sheet"], argRequired: true, summary: "A kijelölt vonalak nyilai",
    args: [{word: "vége", value: "end", summary: "csak a vonal végén"}, {word: "eleje", value: "start", summary: "csak a vonal elején"},
      {word: "mindkettő", value: "both", summary: "mindkét végén"}, {word: "nincs", value: "none", summary: "nyíl nélkül"}]},
  // Nézet
  {name: "nagyítás", symbol: "fit-content", argRequired: true, summary: "A nézet nagyítása százalékban, vagy a teljes kompozíció",
    args: [{word: "illesztés", value: "fit", summary: "az egész kompozíció látszik"}], param: {kind: "number", min: 1, max: 3200, hint: "százalék, pl. 100"}},
  {name: "origó", symbol: "fit-content", summary: "A nézet a vászon közepére (Középre állítás; a dobozok nem mozdulnak)"},
  {name: "ping", symbol: "center", summary: "Jelzés a többieknek: a kijelölt objektumon, vagy a nézet közepén"},
  {name: "szerkesztés", symbol: "edit", summary: "A kijelölt objektum tulajdonságai"},
  {name: "tulajdonságok", symbol: "property-panel", summary: "A kijelölt objektum adatai, címkéi, linkje, hivatkozásai"},
  // Lap és fájlok
  {name: "munkalap", symbol: "file", mcp: ["create_sheet"], summary: "Új munkalap ebben a mappában (a megadott névvel)", param: {kind: "text", hint: "név"}},
  {name: "mappa", symbol: "folder", mcp: ["create_folder"], summary: "Új mappa ebben a mappában (a megadott névvel)", param: {kind: "text", hint: "név"}},
  {name: "táblázat", symbol: "table-grid", edits: true, summary: "Új táblázat a nézet közepén"},
  {name: "cellák", symbol: "table-grid", edits: true, mcp: ["write_table"], summary: "A kijelölt táblázat celláinak szerkesztése"},
  // A táblázat munkafüzetének lapjai (a „munkalap” parancs a vászon lapja; docs/munkalapok-plan.md).
  {name: "táblázatlap", symbol: "table-grid", edits: true, mcp: ["table_sheets"], argRequired: true, summary: "A kijelölt táblázat munkalapjai (fülek a doboz alján)",
    args: [{word: "új", value: "add", summary: "új, üres munkalap a mutatott után"}, {word: "másolat", value: "duplicate", summary: "a mutatott munkalap másolata"},
      {word: "törlés", value: "delete", summary: "a mutatott munkalap törlése"}, {word: "balra", value: "left", summary: "a mutatott munkalap eggyel balra"},
      {word: "jobbra", value: "right", summary: "a mutatott munkalap eggyel jobbra"}, {word: "átnevezés", value: "rename", summary: "a mutatott munkalap átnevezése a fülön"}]},
  {name: "szerkeszthető", symbol: "table-grid", edits: true, summary: "Szerkeszthető táblázat a kijelölt, csak nézhető Excel-munkafüzetből (a munkafüzet és a doboza marad)"},
  {name: "grafikon", symbol: "chart", edits: true, mcp: ["add_chart"], summary: "Grafikon a kijelölt táblázatból",
    args: [["bar", "oszlop"], ["line", "vonal"], ["pie", "kör"], ["scatter", "pont"]].map(([value, word]) => ({word, value, summary: word + "diagram"}))},
  {name: "konténer", symbol: "structure", edits: true, mcp: ["add_structure"], summary: "Doboz-konténer a kijelölt .json / .yaml fájlból",
    args: [{word: "séma", value: "schema", summary: "séma-konténer (JSON Schema)"}]},
  {name: "link", symbol: "link", argRequired: true, summary: "A kijelölt doboz linkje",
    args: [{word: "másolás", value: "copy", summary: "a fájl linkje a vágólapra"}, {word: "hozzáadás", value: "add", summary: "link a dobozra (munkalap vagy külső cím)"}]},
  {name: "újfájl", symbol: "file", edits: true, mcp: ["add_file"], summary: "Új szöveges fájl (txt, md, csv, json, js …) a projekt egy mappájába, a doboza a vászonra"},
  {name: "fájlok", symbol: "paste", edits: true, mcp: ["place_file"], summary: "A mappa lapon még nem szereplő fájljai a vászonra"},
  {name: "vázlat", symbol: "copy", mcp: ["export_sheet"], summary: "A lap szöveges vázlata a vágólapra (dobozok, vonalak, konténerek)"},
  {name: "letöltés", symbol: "download", mcp: ["export_sheet"], summary: "A lap letöltése csomagként (.zip)"},
  // Meghívás a munkalapra: a projektben máshol lévő bejelentkezett jelenlévők közül (a szerkesztő adja: context.people).
  {name: "meghívás", symbol: "send", mcp: ["invite_to_sheet", "list_present_users"], argRequired: true,
    summary: "Meghívás erre a lapra: a projektben máshol lévő felhasználó",
    args: context => (context.people ?? []).map(person => ({word: person.name.toLocaleLowerCase("hu"), value: person.name,
      summary: [person.display, person.places?.[0]].filter(Boolean).join(" · ") || "a projektben"}))},
];

/// Az MCP-eszközök, amelyeknek nincs parancsuk, és miért (a teszt szerint minden eszköz vagy parancs, vagy itt áll).
export const mcpSkipped = {
  browse: "a lapok és mappák között a lapok térképe és a fejléc navigál",
  view_sheet: "a lap képe az AI-nak készül; az ember magát a lapot látja",
  move_sheet: "lap áthelyezése: a lapok térképén húzással",
  upload_zip: "ZIP feltöltése: behúzással a vászonra",
  write_web: "weboldal írása az AI-nak; az ember a .web doboz frissítésével cseréli",
  place_web: ".web doboz: ZIP behúzásával jön létre",
  render_web: "a weboldal képe az AI-nak készül",
  read_web: "a weboldal szövege az AI-nak készül",
  set_public: "a doboz Tulajdonságok paneljén (Publikus)",
  read_table: "a táblázat a vásznon olvasható",
  manage_file: "fájlkezelés (lomtár, visszaállítás) a lapok térképén",
  move_folder: "mappa áthelyezése: a lapok térképén",
  rename_sheet: "átnevezés: a lapok térképén",
  delete_sheet: "törlés megerősítéssel: a lapok térképén",
  rename_folder: "átnevezés: a lapok térképén",
  delete_folder: "törlés megerősítéssel: a lapok térképén",
  import_sheet: "csomag behúzása a lapok térképére",
  guide: "az AI útmutatója",
  read_messages: "a Log és a Chat panelen olvasható",
  post_message: "a Log és a Chat panelen írható",
  tasks: "az AI feladatlistája",
  selections: "a jelenlévők kijelölése a vásznon látszik (a gazda színével)",
  request_selection: "az ember a kijelölt dobozt egyeztetéssel kapja meg; az elkérés az AI ügynöké",
};

const commandArgs = (command, context) => typeof command.args === "function" ? command.args(context) : command.args ?? [];

/// Szabad érték (`param`) értelmezése: {value} vagy {error}.
export function parseParam(param, text) {
  if (!param || !text) return null;
  if (param.kind === "text") return {value: text};
  if (param.kind === "number") {
    const value = Number(text.replace(",", ".").replace(/%$/, ""));
    if (!Number.isFinite(value)) return {error: "Számot várok (" + param.hint + ")."};
    if (value < param.min || value > param.max) return {error: "Az érték " + param.hint + " lehet."};
    return {value};
  }
  if (param.kind === "color") {
    if (/^#[0-9a-f]{6}$/i.test(text)) return {value: text.toLowerCase()};
    if (/^\d+$/.test(text)) return {value: Number(text)};
    return {error: "Színt várok: " + param.hint + "."};
  }
  return null;
}

/// A beírt parancssor (a `/` utáni rész) értelmezése. `context.colors`: a palettaszínek ({id, name}) a színes
/// parancsok szavaihoz.
/// - parancsszó (még nincs szóköz): `matches` a szóval kezdődő parancsok (a teljes egyezés elöl);
/// - szóköz után: `command` (teljes vagy egyértelmű szó), `argText` a parancs utáni szöveg, `argMatches` az ezzel kezdődő
///   szavak, `param` a szabad érték értelmezése.
export function parseCommand(input, context = {}) {
  const text = (input ?? "").replace(/^\//, "");
  const space = text.search(/\s/), hasSpace = space >= 0;
  const head = hasSpace ? text.slice(0, space) : text, word = plainWord(head);
  const found = startingWith(commands, head, command => command.name);
  const exact = found.find(command => plainWord(command.name) === word);
  const matches = exact ? [exact, ...found.filter(command => command !== exact)] : found;
  const result = {text, word: head, hasSpace, matches, command: null, argText: "", argMatches: [], param: null};
  if (!hasSpace) return result;
  result.command = word ? exact ?? (found.length === 1 ? found[0] : null) : null;
  if (!result.command) return result;
  result.argText = text.slice(space).replace(/^\s+/, "");
  const argWord = plainWord(result.argText.trim());
  const args = commandArgs(result.command, context);
  const argFound = startingWith(args, result.argText.trim(), arg => arg.word);
  const argExact = argFound.find(arg => plainWord(arg.word) === argWord);
  result.argMatches = argExact ? [argExact, ...argFound.filter(arg => arg !== argExact)] : argFound;
  result.param = argExact ? null : parseParam(result.command.param, result.argText.trim());
  return result;
}

/// A választható sorok (a lista; az első alapból kijelölt, az Enter azt futtatja). Egy sor: {key, command, arg, value,
/// title, hint, summary}; `complete`: az Enter csak kiegészít (szót váró parancs puszta sora); `error`: a beírt érték
/// hibás (az Enter jelzi).
export function commandRows(parsed, context = {}) {
  if (!parsed) return [];
  const hintOf = command => {
    const args = commandArgs(command, context).map(arg => arg.word);
    const list = args.length > 6 ? args.slice(0, 6).join(" | ") + " | …" : args.join(" | ");
    return [list, command.param ? "‹" + command.param.hint + "›" : ""].filter(Boolean).join(" | ");
  };
  const bare = command => ({key: command.name, command, arg: null, value: undefined, title: "/" + command.name, hint: hintOf(command),
    summary: command.summary, complete: !!command.argRequired});
  if (!parsed.hasSpace) return parsed.matches.map(bare);
  const command = parsed.command;
  if (!command) return [];
  const argRow = arg => ({key: command.name + "/" + arg.word, command, arg, value: arg.value, title: "/" + command.name + " " + arg.word, summary: arg.summary});
  const typed = parsed.argText.trim();
  // Szót váró parancsnál a puszta sor nem futtatható: a szavak listája marad (az első kijelölve).
  if (!typed) return [...(command.argRequired ? [] : [bare(command)]), ...parsed.argMatches.map(argRow)];
  const rows = parsed.argMatches.map(argRow);
  if (parsed.param?.value !== undefined) {
    const row = {key: command.name + "=" + typed, command, arg: null, value: parsed.param.value, title: "/" + command.name + " " + typed, summary: command.summary};
    // A teljes szó elöl marad, a szabad érték utána (szóval kezdődő szövegnél is futtatható).
    const exact = rows.length && plainWord(rows[0].arg.word) === plainWord(typed);
    rows.splice(exact ? 1 : 0, 0, row);
  } else if (!rows.length) {
    rows.push({key: command.name + "!", command, arg: null, value: undefined, title: "/" + command.name + " " + typed,
      summary: parsed.param?.error ?? (command.param || commandArgs(command, context).length ? "Ismeretlen érték." : "Ennek a parancsnak nincs értéke."),
      error: parsed.param?.error ?? "Ismeretlen érték: " + typed + "."});
  }
  return rows;
}

/// A szürkén mutatott kiegészítés: a kijelölt sor címének a beírt rész utáni vége (ha a sor a beírt szöveggel kezdődik).
export function commandGhost(input, row) {
  if (!row || row.error || !input) return "";
  const title = row.title + (row.complete ? " " : "");
  return plainWord(title).startsWith(plainWord(input)) && title.length > input.length ? title.slice(input.length) : "";
}

// A szavak közös eleje (ékezet nélkül hasonlítva; a hossz az eredeti szóra is érvényes).
function commonLength(list) {
  if (!list.length) return 0;
  const plain = list.map(plainWord);
  let length = 0;
  while (plain.every(item => item.length > length && item[length] === plain[0][length])) length++;
  return length;
}

/// Tab: kiegészítés a következő elágazásig (a parancsszavak fájában): egyetlen lehetőségnél a teljes szó (parancsszó
/// után szóközzel), többnél a közös elejük. Ha nincs mit hozzátenni, a sor változatlan.
export function completeCommand(input, context = {}) {
  const parsed = parseCommand(input, context);
  if (!parsed.hasSpace) {
    const names = parsed.matches.map(command => command.name);
    if (!names.length) return input;
    if (names.length === 1) return "/" + names[0] + " ";
    const length = commonLength(names);
    return length > parsed.word.length ? "/" + names[0].slice(0, length) : input;
  }
  if (!parsed.command) return input;
  const typed = parsed.argText.trim(), list = parsed.argMatches.map(arg => arg.word);
  if (!list.length) return input;
  const prefix = "/" + parsed.command.name + " ";
  if (list.length === 1) return plainWord(list[0]) === plainWord(typed) ? input : prefix + list[0];
  const length = commonLength(list);
  return length > typed.length ? prefix + list[0].slice(0, length) : input;
}

/// Az ismétlődő dobozok csoportjai (a szerver read_sheet `duplicates` párja): sima doboz (nem konténer), ugyanaz a
/// szöveg és ugyanaz a név. `match`: csak azok, amelyek szövege vagy neve tartalmazza (kis- és nagybetű nem számít).
export function duplicateGroups(nodes, match = "") {
  const containers = new Set(nodes.map(node => node.parent).filter(Boolean));
  const wanted = match.trim().toLocaleLowerCase("hu");
  const groups = new Map();
  for (const node of nodes) {
    if (node.type !== "box" || containers.has(node.id)) continue;
    const text = (node.text ?? "").trim(), name = node.name ?? "";
    if (!text && !name) continue;
    if (wanted && !(text + "\n" + name).toLocaleLowerCase("hu").includes(wanted)) continue;
    const key = name + "\u0001" + text;
    (groups.get(key) ?? groups.set(key, []).get(key)).push(node.id);
  }
  return [...groups.values()].filter(group => group.length > 1).sort((a, b) => b.length - a.length);
}

/// A vonal nélküli dobozok (csomópont, konténer és konténerbeli doboz nem számít): egyik vonal sem kötődik hozzájuk.
export function isolatedBoxes(nodes, edges) {
  const containers = new Set(nodes.map(node => node.parent).filter(Boolean));
  const linked = new Set(edges.flatMap(edge => [edge.source, edge.target?.node]).filter(Boolean));
  return nodes.filter(node => node.type !== "junction" && !node.parent && !containers.has(node.id) && !linked.has(node.id)).map(node => node.id);
}

// A vonalak szomszédsági listái: dobozonként a kimenő és a bejövő vonalak (csak dobozra kötött mindkét végű vonal).
function lineGraph(edges) {
  const outgoing = new Map(), incoming = new Map();
  for (const edge of edges) {
    const source = edge.source, target = edge.target?.node;
    if (!source || !target) continue;
    (outgoing.get(source) ?? outgoing.set(source, []).get(source)).push(edge);
    (incoming.get(target) ?? incoming.set(target, []).get(target)).push(edge);
  }
  return {outgoing, incoming};
}
const junctionIDs = nodes => new Set(nodes.filter(node => node.type === "junction").map(node => node.id));

/// A dobozok bekötött vonalai (LineGraph.swift `lines(of:)`): `direction` "out", "in" vagy "both"; `between`: csak a
/// megadott dobozok egymás közti vonalai. Csomóponton át a folytatás is a dobozé. A sorrend a lap vonalainak sorrendje.
export function linesOf(nodes, edges, boxes, {direction = "both", between = false} = {}) {
  const graph = lineGraph(edges), junctions = junctionIDs(nodes), wanted = new Set(boxes), picked = new Set();
  const walk = (next, far) => {
    for (const box of wanted) {
      if (junctions.has(box)) continue;
      const known = new Map();
      const reach = junction => {
        if (known.has(junction)) return known.get(junction);
        known.set(junction, false);
        const lines = next.get(junction) ?? [];
        let any = !between && !lines.length;
        for (const edge of lines) {
          const end = far(edge);
          if (!end) continue;
          if (junctions.has(end) ? reach(end) : (!between || wanted.has(end))) { picked.add(edge.id); any = true; }
        }
        known.set(junction, any);
        return any;
      };
      for (const edge of next.get(box) ?? []) {
        const end = far(edge);
        if (end && (junctions.has(end) ? reach(end) : (!between || wanted.has(end)))) picked.add(edge.id);
      }
    }
  };
  if (direction !== "in") walk(graph.outgoing, edge => edge.target?.node);
  if (direction !== "out") walk(graph.incoming, edge => edge.source);
  return edges.filter(edge => picked.has(edge.id));
}

/// A legrövidebb út(ak) két doboz között (LineGraph.swift `paths`): a lépés a közbeeső doboz, a csomópont nem lépés;
/// `directed`: csak a vonalak irányában. Több egyforma hosszúnál mind, legfeljebb `limit`. Üres: nincs út.
export function shortestPaths(nodes, edges, start, goal, {directed = true, maxSteps = 50, limit = 10} = {}) {
  if (start === goal || limit <= 0) return [];
  const graph = lineGraph(edges), junctions = junctionIDs(nodes);
  const steps = id => {
    const list = (graph.outgoing.get(id) ?? []).map(edge => ({edge, node: edge.target.node}));
    if (!directed) for (const edge of graph.incoming.get(id) ?? []) list.push({edge, node: edge.source});
    return list;
  };
  // 0–1 súlyú szélességi keresés: dobozba lépés 1, csomópontba 0.
  const distance = new Map([[start, 0]]), queue = [start], front = [];
  let head = 0;
  while (head < queue.length || front.length) {
    const id = front.length ? front.pop() : queue[head++];
    const here = distance.get(id);
    if (id === goal || here > maxSteps) continue;
    for (const step of steps(id)) {
      const cost = junctions.has(step.node) ? 0 : 1, next = here + cost, known = distance.get(step.node);
      if (known !== undefined && known <= next) continue;
      distance.set(step.node, next);
      (cost ? queue : front).push(step.node);
    }
  }
  const length = distance.get(goal);
  if (length === undefined || length > maxSteps) return [];
  const reverse = new Map();
  for (const edge of edges) {
    const source = edge.source, target = edge.target?.node;
    if (!source || !target) continue;
    (reverse.get(target) ?? reverse.set(target, []).get(target)).push({edge, node: source});
    if (!directed) (reverse.get(source) ?? reverse.set(source, []).get(source)).push({edge, node: target});
  }
  const found = [], onPath = [goal], lines = [];
  const back = id => {
    if (found.length >= limit) return;
    if (id === start) {
      found.push({boxes: [...onPath].reverse().filter(item => !junctions.has(item)), lines: [...lines].reverse()});
      return;
    }
    const here = distance.get(id);
    for (const step of reverse.get(id) ?? []) {
      const before = distance.get(step.node);
      if (before === undefined || before + (junctions.has(id) ? 0 : 1) !== here || onPath.includes(step.node)) continue;
      onPath.push(step.node); lines.push(step.edge.id);
      back(step.node);
      onPath.pop(); lines.pop();
    }
  };
  back(goal);
  return found;
}

/// A kompozíció befoglaló téglalapja: a dobozok (helyük a közepük) és a szabad vonalvégek, töréspontok.
export function compositionBounds(nodes, edges) {
  let left = Infinity, top = Infinity, right = -Infinity, bottom = -Infinity;
  const add = (x0, y0, x1, y1) => {
    if (![x0, y0, x1, y1].every(Number.isFinite)) return;
    left = Math.min(left, x0); top = Math.min(top, y0); right = Math.max(right, x1); bottom = Math.max(bottom, y1);
  };
  for (const node of nodes) {
    const {x, y} = node.position ?? {}, w = (node.width ?? 0) / 2, h = (node.height ?? 0) / 2;
    add(x - w, y - h, x + w, y + h);
  }
  for (const edge of edges) {
    for (const point of [edge.sourcePoint, edge.target?.point]) if (point) add(point.x, point.y, point.x, point.y);
    if (edge.type === "circuit") for (const [x, y] of edge.via ?? []) add(x, y, x, y);
  }
  return left === Infinity ? null : {left, top, right, bottom};
}

/// Az eltolás, amellyel a kompozíció közepe a vászon közepére (a 0, 0 pontra) kerül; egész számokra kerekítve.
/// null: üres lap, vagy már középen van.
export function centeringShift(nodes, edges) {
  const bounds = compositionBounds(nodes, edges);
  if (!bounds) return null;
  const dx = -Math.round((bounds.left + bounds.right) / 2), dy = -Math.round((bounds.top + bounds.bottom) / 2);
  return dx || dy ? {dx, dy} : null;
}

/// Az egész lap eltolása helyben: a dobozok, a szabad vonalvégek, a töréspontok (és a hozzájuk tartozó `viaAt`, a
/// hidak) együtt mozdulnak, így a Circuit vonalakat nem kell újravezetni.
export function shiftSheet(nodes, edges, {dx, dy}) {
  for (const node of nodes) node.position = {x: node.position.x + dx, y: node.position.y + dy};
  const shift = list => list?.map(([x, y, ...rest]) => [x + dx, y + dy, ...rest]);
  for (const edge of edges) {
    if (edge.sourcePoint) edge.sourcePoint = {x: edge.sourcePoint.x + dx, y: edge.sourcePoint.y + dy};
    if (edge.target?.point) edge.target = {...edge.target, point: {x: edge.target.point.x + dx, y: edge.target.point.y + dy}};
    if (edge.via) edge.via = shift(edge.via);
    if (edge.hops) edge.hops = shift(edge.hops);
    if (edge.viaAt?.length === 4) edge.viaAt = [edge.viaAt[0] + dx, edge.viaAt[1] + dy, edge.viaAt[2] + dx, edge.viaAt[3] + dy];
  }
}
