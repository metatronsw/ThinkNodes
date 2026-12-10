// JSON Schema ↔ struktúra-konténer (docs/json-schema-plan.md), 2026-12-07 (séma-nézet), 2026-12-08 (részben kétirányú).
// A struktúra-konténer (structure-boxes.js) `schema` formátuma ezt hívja; a dobozokban a séma saját szavai állnak
// (`string`, `integer`, `email`), átfordítás nélkül. DOM nélkül, Node-ból tesztelhető (Tests/Editor/schema-boxes.mjs).
//
// Séma → dobozok (schemaTree):
// - objektum (`properties`) → konténer; tulajdonság → doboz: név = kulcs, szöveg = típus (`string`, `[integer]`,
//   `string | null`), a `required`-ből hiányzónál `?` a típus után, és a doboz „csak keret” (papírszínű kitöltés);
//   elhagyható konténernél (objektum, enum) a `?` a név előtti jelben áll;
// - a szöveg 2. sora a szabálysor kódként (csak olvasás): `0..150`, `>0`, `*5`, `2..64`, `/minta/`, `email`, `unique`;
//   csak a típusra érvényes szabályok (a többi a `+N` jelbe számít);
// - `const` / `default`: `= "x"` / `integer = 18`;
// - `enum` → tömb-konténer az értékekkel (jel: `enum`); `oneOf` / `anyOf` / `allOf` → konténer a változatokkal (a kulcsszó
//   a jel); tömb objektum elemmel → tömb-konténer, benne az elem;
// - `$ref` (fájlon belüli: `#/$defs/X`, `#/definitions/X`) → doboz a névvel és nyíl a `$defs` konténeréhez; a `$defs`
//   a gyökérben a tulajdonságok után; külső hivatkozás: a cím szövegként, `$ref` jellel;
// - tulajdonságok közti szabályok (`dependentRequired`, `dependencies`, `dependentSchemas`, `if / then / else`) →
//   feliratos nyíl a feltétel tulajdonságától az érintetthez (`relations`; csak olvasás);
// - nem ábrázolt kulcsok: `+N` jel; `deprecated`: jel. A `description` / `title` nem jelenik meg.
//
// Dobozok → séma (schemaSource): célzott módosítás. A forrásból újra előáll a fa, a dobozokhoz párosodik, és csak az
// eltérésekből lesz művelet a beolvasott dokumentumon; minden más kulcs érintetlen. Visszaírható (a séma „váza”): név,
// típus, `?` (required), `= alapérték` / `= konstans`, új / törölt / áthelyezett tulajdonság, enum-értékek. Csak
// olvasható: a szabálysor, a `closed`, a `$defs` elemeinek neve és léte, a változatok (oneOf …) száma és neve. Ami nem
// írható vissza, az hibát ad (nincs részleges írás). Változás nélkül a forrás betűre ugyanaz marad; változás után a
// visszaírt szövegből újra lefut az összevetés, és csak akkor íródik ki, ha az már nem kér módosítást (stabil).

// Az ábrázolt (vagy szándékosan elhagyott, csak leíró) kulcsok; a többi a `+N` jelbe számít.
const known = new Set(["$schema", "$id", "$defs", "definitions", "$comment", "type", "properties", "required", "items", "prefixItems",
  "enum", "const", "default", "$ref", "oneOf", "anyOf", "allOf", "description", "title", "examples", "deprecated",
  "minimum", "maximum", "exclusiveMinimum", "exclusiveMaximum", "multipleOf", "minLength", "maxLength", "pattern", "format",
  "minItems", "maxItems", "uniqueItems", "additionalProperties", "minProperties", "maxProperties", "propertyNames", "patternProperties"]);
// Objektumon nyílként ábrázolt kulcsok (tulajdonságok közti szabályok).
const relationKeys = new Set(["dependentRequired", "dependentSchemas", "dependencies", "if", "then", "else"]);
const combinators = ["oneOf", "anyOf", "allOf"];
// Típushoz kötött szabálykulcsok: más típuson hatástalanok, ott nem jelennek meg.
const numberRules = ["minimum", "maximum", "exclusiveMinimum", "exclusiveMaximum", "multipleOf"];
const stringRules = ["minLength", "maxLength", "pattern", "format"];
const arrayRules = ["minItems", "maxItems", "uniqueItems"];
// Tömbből egyszerű típusra váltáskor törlődő (csak tömbön értelmes) kulcsok.
const arrayOnly = ["items", "prefixItems", "additionalItems", "unevaluatedItems", "contains", "minContains", "maxContains", ...arrayRules];
// Tömbbe csomagoláskor a tulajdonságon maradó (leíró) kulcsok; a többi az elemre kerül.
const annotations = new Set(["title", "description", "$comment", "deprecated", "readOnly", "writeOnly"]);
const builtin = new Set(["string", "integer", "number", "boolean", "null", "object", "array"]);
// Sima JSON-objektum (nem tömb, nem a számok forrásbeli alakját hordozó burkoló).
const isObject = value => value != null && typeof value === "object" && !Array.isArray(value) && Object.getPrototypeOf(value) === Object.prototype;
// Saját tulajdonság beállítása (a `__proto__` kulcs is közönséges kulcs marad).
const put = (object, key, value) => Object.defineProperty(object, key, {value, enumerable: true, writable: true, configurable: true});
const own = (object, key) => Object.hasOwn(object, key) ? object[key] : undefined;

// Sémának számít-e a forrás: `*.schema.json` név, vagy a gyökérben `$schema` kulcs (a menü ennél kínálja a séma-nézetet).
export function looksLikeSchema(filename, text) {
  if (/\.schema\.json$/i.test(String(filename ?? ""))) return true;
  const head = String(text ?? "").slice(0, 4000);
  return /^\s*\{/.test(head) && /"\$schema"\s*:/.test(head);
}

// ---- Típuskifejezés -----------------------------------------------------------------------------------------------
// T: {kind: "any"} | {kind: "types", names} | {kind: "ref", name} | {kind: "array", item: T} | {kind: "ext", text}
// (`ext`: nem szerkeszthető alak – külső hivatkozás, `never`, `enum`; `tuple`: `prefixItems`).

function typeEnvironment(schema) {
  const definitions = isObject(schema.definitions) ? schema.definitions : {}, $defs = isObject(schema.$defs) ? schema.$defs : {};
  const names = new Set([...Object.keys(definitions), ...Object.keys($defs)]);
  // Fájlon belüli hivatkozás neve (`#/$defs/X`, `#/definitions/X`), vagy null.
  const localRef = ref => {
    const match = /^#\/(?:\$defs|definitions)\/(.+)$/.exec(String(ref ?? ""));
    if (!match) return null;
    const name = match[1].replace(/~1/g, "/").replace(/~0/g, "~");
    return names.has(name) ? name : null;
  };
  const pointer = name => "#/" + (Object.hasOwn($defs, name) ? "$defs" : "definitions") + "/" + name.replace(/~/g, "~0").replace(/\//g, "~1");
  function typeOf(node) {
    if (!isObject(node)) return node === false ? {kind: "ext", text: "never"} : {kind: "any"};
    if (node.$ref != null) { const name = localRef(node.$ref); return name != null ? {kind: "ref", name} : {kind: "ext", text: String(node.$ref)}; }
    if (Array.isArray(node.enum)) return {kind: "ext", text: "enum"};
    const types = Array.isArray(node.type) ? node.type.map(String) : node.type != null ? [String(node.type)] : [];
    if (types.length === 1 && types[0] === "array" || (!types.length && (node.items != null || node.prefixItems != null))) {
      const tuple = !isObject(node.items) && Array.isArray(node.prefixItems);
      const items = isObject(node.items) ? node.items : tuple ? node.prefixItems[0] : null;
      return {kind: "array", item: items ? typeOf(items) : {kind: "any"}, ...(tuple || Array.isArray(node.items) ? {tuple: true} : {})};
    }
    if (types.length) return {kind: "types", names: types};
    if (node.const !== undefined) {
      const name = typeof node.const === "string" ? "string" : typeof node.const === "number" ? (Number.isInteger(node.const) ? "integer" : "number")
        : typeof node.const === "boolean" ? "boolean" : null;
      return name ? {kind: "types", names: [name]} : {kind: "any"};
    }
    if (isObject(node.properties)) return {kind: "types", names: ["object"]};
    return {kind: "any"};
  }
  return {names, localRef, pointer, typeOf};
}
function renderType(type) {
  switch (type.kind) {
    case "any": return "any";
    case "types": return type.names.join(" | ");
    case "ref": return type.name;
    case "array": return "[" + renderType(type.item) + "]";
    default: return type.text;
  }
}
const lockedType = type => type.kind === "ext" || (type.kind === "array" && (type.tuple === true || lockedType(type.item)));
// A `[` párja a szöveg elejétől (a mélységet követve), vagy -1.
function closingBracket(text) {
  let depth = 0;
  for (let i = 0; i < text.length; i++) {
    if (text[i] === "[") depth++;
    else if (text[i] === "]" && --depth === 0) return i;
  }
  return -1;
}
const typeHelp = "string, integer, number, boolean, null, object, [típus], típus?, vagy egy $defs-név";
function parseType(source, names, fail) {
  const text = source.trim();
  if (!text) fail("hiányzik a típus (" + typeHelp + ")");
  if (text === "any") return {kind: "any"};
  if (builtin.has(text)) return {kind: "types", names: [text]};
  if (names.has(text)) return {kind: "ref", name: text};
  if (text.startsWith("[") && closingBracket(text) === text.length - 1) return {kind: "array", item: parseType(text.slice(1, -1), names, fail)};
  const parts = text.split("|").map(part => part.trim());
  if (parts.length > 1) {
    if (parts.some(part => !builtin.has(part)) || new Set(parts).size !== parts.length) {
      fail("a(z) „" + text + "” felsorolásban csak alaptípus állhat, egyszer (pl. string | null)");
    }
    return {kind: "types", names: parts};
  }
  fail("ismeretlen típus: „" + text + "” (" + typeHelp + ")");
}
// A levél első sora: {constant: {value}} | {type, optional, fallback?: {value}} (a `fallback` a `default`).
function parseLeaf(line, names, fail) {
  const text = line.trim();
  const literal = (source, what) => {
    try { return {value: JSON.parse(source)}; } catch { fail(what + " JSON-érték legyen (pl. 18, \"szöveg\", true): „" + source.trim() + "”"); }
  };
  if (text.startsWith("=")) return {constant: literal(text.slice(1), "a konstans")};
  const at = text.indexOf("=");
  let typePart = (at < 0 ? text : text.slice(0, at)).trim(), optional = false;
  if (typePart.endsWith("?")) { optional = true; typePart = typePart.slice(0, -1).trim(); }
  if (typePart.endsWith("?")) fail("egy `?` állhat a típus után");
  return {type: parseType(typePart, names, fail), optional, ...(at < 0 ? {} : {fallback: literal(text.slice(at + 1), "az alapérték")})};
}
function renderLeaf(leaf) {
  if (leaf.constant) return "= " + (JSON.stringify(leaf.constant.value) ?? "null");
  return renderType(leaf.type) + (leaf.optional ? "?" : "") + (leaf.fallback ? " = " + (JSON.stringify(leaf.fallback.value) ?? "null") : "");
}

// ---- Séma → fa ----------------------------------------------------------------------------------------------------

// `helpers`: a struktúra-konténer modul közös elemei (körkörös importálás nélkül): {StructureError, escapeMarkdown,
// depthLimit, generatedLimit, nameLimit}.
// A faelemek a megjelenítés mezői (key, name, text, note, list, children, optional, refs, relations, sourceText, ref)
// mellett a visszaíráshoz is hordoznak adatot: `kind` (object / leaf / enum / value / array / combo), `at` (a részséma
// útja a dokumentumban), `prop` (a tulajdonság nyers kulcsa), `fixed` (a neve csak olvasható), `leaf` (a levél első
// sorának modellje), `rule` (a szabálysor), `locked` (a típus a vásznon nem szerkeszthető).
export function schemaTree(source, helpers) {
  const {StructureError} = helpers;
  let schema;
  try { schema = JSON.parse(source); } catch (error) { throw new StructureError("Hibás JSON: " + error.message); }
  if (!isObject(schema)) throw new StructureError("A séma gyökere nem objektum.");
  return treeOf(schema, helpers);
}
function treeOf(schema, helpers) {
  const {StructureError, escapeMarkdown, depthLimit, generatedLimit, nameLimit, objectKeys} = helpers;
  // Az objektum gyermekeinek párosító kulcsa a megjelenített névből, ugyanúgy, ahogy a meglévő dobozoké képződik
  // (structure-boxes.js objectKeys: levágott szóközök, ismétlődésnél „név (2)”, név nélkül „mező 1”): újrageneráláskor
  // minden doboz a saját elemét kapja akkor is, ha két kulcs csak szóközben tér el, vagy a név üres.
  const keyed = children => { const keys = objectKeys(children); children.forEach((child, index) => { child.key = "." + keys[index]; }); return children; };
  const environment = typeEnvironment(schema), {localRef, typeOf} = environment;
  let count = 0;
  const counted = () => { if (++count > generatedLimit) throw new StructureError("Túl sok elem (legfeljebb " + generatedLimit + ")."); };
  const cleanName = name => String(name).replace(/[\r\n]+/g, " ").slice(0, nameLimit);
  // Egyszerű érték szövege (enum, const, default): a JSON alakja, szövegnél idézőjellel.
  const literal = value => escapeMarkdown(JSON.stringify(value) ?? "null");

  // A séma típusai (halmaz), vagy null, ha nincs megadva (akkor minden szabály érvényes lehet).
  const typeSet = node => {
    const types = Array.isArray(node.type) ? node.type.map(String) : node.type != null ? [String(node.type)] : [];
    return types.length ? new Set(types) : null;
  };
  // A típusra érvényes-e a szabály családja.
  function applies(node) {
    const types = typeSet(node);
    return {number: !types || types.has("integer") || types.has("number"), string: !types || types.has("string"), array: !types || types.has("array")};
  }
  // A szabályok felsorolása (a típusra érvényesek): a tartomány a típus szerint (szöveg: hossz, szám: érték, tömb: elemszám).
  function ruleParts(node) {
    if (!isObject(node)) return [];
    const parts = [], on = applies(node);
    const range = (low, high) => low != null || high != null ? (low ?? "") + ".." + (high ?? "") : null;
    const value = on.number ? range(node.minimum, node.maximum) : null, length = on.string ? range(node.minLength, node.maxLength) : null;
    const items = on.array ? range(node.minItems, node.maxItems) : null;
    for (const part of [value, length, items]) if (part) parts.push(part);
    if (on.number && typeof node.exclusiveMinimum === "number") parts.push(">" + node.exclusiveMinimum);
    if (on.number && typeof node.exclusiveMaximum === "number") parts.push("<" + node.exclusiveMaximum);
    if (on.number && node.multipleOf != null) parts.push("*" + node.multipleOf);
    if (on.string && typeof node.pattern === "string") parts.push("/" + node.pattern + "/");
    if (on.string && typeof node.format === "string") parts.push(node.format);
    if (on.array && node.uniqueItems === true) parts.push("unique");
    return parts;
  }
  // A szabálysor kódként; ha a sorban visszaper (backtick) van, dupla határolóval.
  function rules(node) {
    const parts = ruleParts(node);
    if (!parts.length) return "";
    const line = parts.join(", ");
    return line.includes("`") ? "`` " + line + " ``" : "`" + line + "`";
  }
  // A típusra nem érvényes (hatástalan, ezért nem ábrázolt) szabálykulcsok száma.
  function inert(node) {
    const on = applies(node);
    return [[on.number, numberRules], [on.string, stringRules], [on.array, arrayRules]]
      .reduce((sum, [active, keys]) => sum + (active ? 0 : keys.filter(key => node[key] != null).length), 0);
  }
  // A név előtti jel: fajta és jelzők (legfeljebb 24 karakter). `body`: objektum teste (a kapcsolati kulcsok nyilak).
  function noteFor(node, kind = null, {body = false, optional = false} = {}) {
    const lead = (kind ?? "") + (optional ? "?" : "");
    if (!isObject(node)) return lead || undefined;
    const extra = Object.keys(node).filter(key => !known.has(key) && !(body && relationKeys.has(key))).length + inert(node);
    const parts = [lead, node.deprecated === true ? "deprecated" : null, extra ? "+" + extra : null,
      node.$ref != null && !localRef(node.$ref) ? "$ref" : null].filter(Boolean);
    return parts.length ? parts.join(" ").slice(0, 24) : undefined;
  }

  // Buboréksúgó: a cím, a leírás és a példák (a vásznon nem foglal helyet); legfeljebb 2000 karakter.
  function hintOf(node) {
    if (!isObject(node)) return undefined;
    const parts = [];
    if (typeof node.title === "string" && node.title.trim()) parts.push(node.title.trim());
    if (typeof node.description === "string" && node.description.trim()) parts.push(node.description.trim());
    if (Array.isArray(node.examples) && node.examples.length) parts.push("e.g. " + node.examples.slice(0, 5).map(value => JSON.stringify(value) ?? "null").join(", "));
    return parts.length ? parts.join("\n").slice(0, 2000) : undefined;
  }
  // Objektumszintű szabályok a konténer szövegében, kódként: `closed`, a tulajdonságok száma (`1..5 props`), a kulcsok
  // mintája (`names: /minta/`), mintás kulcsok (`/minta/: típus`). Csak olvasható.
  function objectRules(node) {
    const parts = [];
    if (node.additionalProperties === false) parts.push("closed");
    if (node.minProperties != null || node.maxProperties != null) parts.push((node.minProperties ?? "") + ".." + (node.maxProperties ?? "") + " props");
    if (isObject(node.propertyNames)) {
      const names = ruleParts({...node.propertyNames, type: "string"});
      if (names.length) parts.push("names: " + names.join(", "));
    }
    for (const [pattern, part] of Object.entries(isObject(node.patternProperties) ? node.patternProperties : {}).slice(0, 6)) {
      const rule = isObject(part) ? [renderType(typeOf(part)), ...ruleParts(part)].filter(Boolean).join(" ") : part === false ? "never" : "any";
      parts.push("/" + pattern + "/: " + rule);
    }
    if (!parts.length) return "";
    const line = parts.join(", ").slice(0, 300);
    return line.includes("`") ? "`` " + line + " ``" : "`" + line + "`";
  }
  // Egy tulajdonság (vagy tömbelem, változat) eleme. `optional`: nincs a `required`-ben; `at`: az útja a dokumentumban.
  function item(key, name, node, optional, depth, at) {
    counted();
    if (depth > depthLimit) throw new StructureError("Túl mély séma (legfeljebb " + depthLimit + " szint).");
    const base = {key, name: name == null ? undefined : cleanName(name), optional: optional || undefined, at, hint: hintOf(node)};
    if (isObject(node) && isObject(node.properties) && node.$ref == null) {
      return {...base, kind: "object", note: noteFor(node, null, {body: true, optional}), ...objectBody(node, depth, at)};
    }
    if (isObject(node)) for (const word of combinators) {
      if (Array.isArray(node[word])) return {...base, ...combo(node, word, depth, at, null), note: noteFor(node, word, {optional})};
    }
    if (isObject(node) && Array.isArray(node.enum)) {
      const seen = new Map();
      const children = node.enum.map((value, index) => {
        counted();
        const raw = JSON.stringify(value) ?? "null", repeat = seen.get(raw) ?? 0;
        seen.set(raw, repeat + 1);
        return {key: repeat ? "#" + index : "=" + raw, kind: "value", index, text: literal(value), sourceText: true};
      });
      return {...base, kind: "enum", note: noteFor(node, "enum", {optional}), list: true, text: "", children};
    }
    // Tömb objektum (vagy enum, változatos) elemmel: tömb-konténer, benne az elem.
    const items = isObject(node) && isObject(node.items) ? node.items : null;
    if (items && items.$ref == null && (isObject(items.properties) || Array.isArray(items.enum) || combinators.some(word => Array.isArray(items[word])))) {
      return {...base, kind: "array", note: noteFor(node, null, {optional}), list: true, text: "",
        children: [{...item("items", undefined, items, false, depth + 1, [...at, "items"]), fixed: true}]};
    }
    // Levél: típus (? ha elhagyható), `const` / `default`, alatta a szabálysor (a tömbé és az eleméé).
    const type = typeOf(node);
    const leaf = isObject(node) && node.const !== undefined ? {constant: {value: node.const}}
      : {type, optional: Boolean(optional), ...(isObject(node) && node.default !== undefined ? {fallback: {value: node.default}} : {})};
    const first = escapeMarkdown(renderLeaf(leaf));
    const rule = isObject(node) ? [rules(node), items ? rules(items) : ""].filter(Boolean).join(" ") : "";
    const target = isObject(node) ? localRef(node.$ref) ?? (items ? localRef(items.$ref) : null) : null;
    // Szerkeszthető a típus, ha a kiírt alak visszaolvasva ugyanazt adja (különben csak a kódszerkesztőben).
    let locked = lockedType(type);
    if (!locked) {
      try { locked = renderLeaf(parseLeaf(renderLeaf(leaf), environment.names, () => { throw new Error("locked"); })) !== renderLeaf(leaf); }
      catch { locked = true; }
    }
    return {...base, kind: "leaf", leaf, first, rule, locked: locked || undefined, note: noteFor(node),
      text: rule ? first + "\n" + rule : first, sourceText: true, refs: target ? [target] : []};
  }
  // Változatok konténere (`oneOf` / `anyOf` / `allOf`). `skip`: kihagyandó változat (objektum testénél a csak feltételt
  // hordozó `allOf`-tag: az nyílként látszik).
  function combo(node, word, depth, at, skip) {
    const children = [];
    node[word].forEach((variant, index) => {
      if (skip?.(variant)) return;
      children.push({...item("#" + index, isObject(variant) && typeof variant.title === "string" ? variant.title : undefined,
        variant, false, depth + 1, [...at, word, index]), fixed: true, index});
    });
    return {kind: "combo", word, list: true, text: "", children};
  }
  // Objektum teste: a tulajdonságok a forrás sorrendjében, utánuk a változatok (ha vannak); `additionalProperties:
  // false` → `closed` a konténer szövegében.
  function objectBody(node, depth, at) {
    const required = new Set(Array.isArray(node.required) ? node.required.map(String) : []);
    const children = Object.entries(node.properties ?? {}).map(([name, child]) =>
      ({...item("." + name, name, child, !required.has(name), depth + 1, [...at, "properties", name]), prop: name}));
    relate(node, children);
    const onlyCondition = variant => isObject(variant) && variant.if != null
      && Object.keys(variant).every(key => relationKeys.has(key) || key === "$comment" || key === "description" || key === "title");
    for (const word of combinators) {
      if (!Array.isArray(node[word])) continue;
      const group = combo(node, word, depth, at, word === "allOf" ? onlyCondition : null);
      if (!group.children.length) continue;
      counted();
      children.push({key: "#" + word, ...group, at, note: word, fixed: true, pseudo: true});
    }
    keyed(children);
    const rule = objectRules(node);
    return {list: false, children, ...(rule ? {text: rule, sourceText: true} : {text: ""})};
  }

  // Tulajdonságok közti szabályok: feliratos nyíl a feltétel tulajdonságától az érintetthez (`relations` a forráson).
  function relate(node, children) {
    const byProp = new Map(children.map(child => [child.prop, child]));
    const add = (from, to, label) => {
      const source = byProp.get(String(from)), target = byProp.get(String(to));
      if (!source || !target || source === target) return;
      (source.relations ??= []).push({target, label: label.replace(/\s+/g, " ").slice(0, 120)});
    };
    // Egy részséma rövid leírása a feliratban: konstans, értékkészlet, szabályok vagy típus.
    const brief = part => {
      if (!isObject(part)) return part === false ? "never" : "any";
      if (part.const !== undefined) return "= " + (JSON.stringify(part.const) ?? "null");
      if (Array.isArray(part.enum)) return "in [" + part.enum.map(value => JSON.stringify(value) ?? "null").join(", ") + "]";
      const parts = ruleParts(part), type = typeOf(part);
      return parts.length ? parts.join(", ") : type.kind === "any" ? "set" : renderType(type);
    };
    const names = list => Array.isArray(list) ? list.map(String) : [];
    // Az érintett tulajdonságok egy részsémából: kötelezővé tett és megszorított.
    const effects = (from, part, lead) => {
      if (!isObject(part)) return;
      for (const name of names(part.required)) add(from, name, lead + "required");
      for (const [name, rule] of Object.entries(isObject(part.properties) ? part.properties : {})) add(from, name, lead + brief(rule));
    };
    for (const [from, list] of Object.entries(isObject(node.dependentRequired) ? node.dependentRequired : {})) {
      for (const name of names(list)) add(from, name, "requires");
    }
    for (const [from, part] of Object.entries(isObject(node.dependencies) ? node.dependencies : {})) {
      if (Array.isArray(part)) for (const name of names(part)) add(from, name, "requires");
      else effects(from, part, "if set → ");
    }
    for (const [from, part] of Object.entries(isObject(node.dependentSchemas) ? node.dependentSchemas : {})) effects(from, part, "if set → ");
    const conditionals = [node, ...(Array.isArray(node.allOf) ? node.allOf.filter(isObject) : [])].filter(part => isObject(part.if));
    for (const part of conditionals) {
      const conditions = new Map(names(part.if.required).map(name => [name, "set"]));
      for (const [name, rule] of Object.entries(isObject(part.if.properties) ? part.if.properties : {})) conditions.set(name, brief(rule));
      for (const [from, condition] of conditions) {
        effects(from, part.then, "if " + condition + " → ");
        effects(from, part.else, "if not " + condition + " → ");
      }
    }
  }

  // A gyökér: objektumséma teste (tulajdonság nélkül is: üres konténer, bővíthető), vagy egy nem objektum séma egyetlen
  // doboza; utána a `$defs` konténerei / dobozai.
  const bodyLike = isObject(schema.properties) || ((schema.type == null || schema.type === "object") && schema.$ref == null
    && schema.enum == null && schema.const === undefined && schema.items == null && schema.prefixItems == null
    && !combinators.some(word => Array.isArray(schema[word])));
  const rootBody = bodyLike ? {body: true, ...objectBody(schema, 0, [])}
    : {list: false, text: "", children: [{...item("#root", typeof schema.title === "string" ? schema.title : undefined, schema, false, 1, []), fixed: true, single: true}]};
  const definitions = [];
  for (const holder of ["definitions", "$defs"]) {
    for (const [name, node] of Object.entries(isObject(schema[holder]) ? schema[holder] : {})) {
      // Mindkét helyen megadott névnél a `$defs` számít.
      if (holder === "definitions" && isObject(schema.$defs) && Object.hasOwn(schema.$defs, name)) continue;
      definitions.push({...item("$defs." + name, name, node, false, 1, [holder, name]), ref: name, fixed: true, definition: true});
    }
  }
  return {...rootBody, kind: rootBody.body ? "object" : "single", at: [], children: keyed([...rootBody.children, ...definitions])};
}

// ---- Dobozok → séma -----------------------------------------------------------------------------------------------

// A dobozokból visszaírt forrás. `nodes`: a lap dobozai (sorrendben); `rootId`: a séma-konténer; `previous`: a forrás
// jelenlegi szövege. `helpers`: a schemaTree-é, továbbá {unescapeMarkdown, parseValue, parse, write} (a `parse` / `write`
// a JSON-formátumé: a számok forrásbeli alakjával). Változás nélkül a `previous` változatlanul jön vissza.
export function schemaSource(nodes, rootId, previous, helpers) {
  const {StructureError} = helpers;
  const first = reconcile(nodes, rootId, previous, helpers);
  if (!first.changed) return previous;
  const text = helpers.write(first.document, previous);
  // Önellenőrzés: a visszaírt szövegből a dobozok már nem kérhetnek módosítást (különben oda-vissza írás indulna).
  let second;
  try { second = reconcile(nodes, rootId, text, helpers); } catch (error) {
    if (!(error instanceof StructureError)) throw error;
    throw new StructureError("A séma visszaírása nem ellenőrizhető (" + error.message + "); a fájl nem változott.");
  }
  if (second.changed) throw new StructureError("A séma visszaírása nem lenne stabil (belső ellenőrzés); a fájl nem változott.");
  return text;
}

function reconcile(nodes, rootId, source, helpers) {
  const {StructureError, unescapeMarkdown, parseValue} = helpers;
  let plain, document;
  try { plain = JSON.parse(source); } catch (error) { throw new StructureError("Hibás JSON: " + error.message); }
  if (!isObject(plain)) throw new StructureError("A séma gyökere nem objektum.");
  document = helpers.parse(source);
  const tree = treeOf(plain, helpers);
  const environment = typeEnvironment(plain);
  const rootBox = nodes.find(node => node.id === rootId);
  if (!rootBox) throw new StructureError("A séma-konténer nem található.");
  const byParent = new Map();
  for (const node of nodes) {
    if (!node.parent || node.type !== "box" || node.id === rootId) continue;
    if (!byParent.has(node.parent)) byParent.set(node.parent, []);
    byParent.get(node.parent).push(node);
  }
  const kidsOf = box => byParent.get(box.id) ?? [];
  const label = box => "„" + ((box.name ?? "").trim() || unescapeMarkdown(String(box.text ?? "")).trim().split("\n")[0].slice(0, 40) || "névtelen doboz") + "”";
  const fail = (box, message) => { throw new StructureError(label(box) + ": " + message); };
  const editorOnly = " (a kódszerkesztőben módosítható)";
  let changed = false;
  const touch = () => { changed = true; };

  // A faelemek részsémája a dokumentumban (a módosítások előtt feloldva: a hivatkozás az átnevezés után is érvényes).
  const resolve = (base, path) => path.reduce((value, key) => value == null ? undefined : Array.isArray(value) ? value[key] : own(value, key), base);
  const rawOf = new Map(), plainOf = new Map();
  (function collect(item) {
    if (item.at) { rawOf.set(item, resolve(document, item.at)); plainOf.set(item, resolve(plain, item.at)); }
    for (const child of item.children ?? []) collect(child);
  })(tree);

  const nameOf = box => (box.name ?? "").trim();
  const textOf = box => String(box.text ?? "").trim();
  const isContainer = box => kidsOf(box).length > 0;
  const containerItem = item => item.kind !== "leaf" && item.kind !== "value";
  // Mennyire hasonlít a doboz arra, ahogy az elem generálva lett (0..1): levélnél a típus sorának egyezése; konténernél a
  // gyermekek egyezése (objektum: nevek, enum: értékek, tömb / változatok: darabszám). Más fajta (levél ↔ konténer): 0.
  function likeness(item, box) {
    const kids = kidsOf(box);
    // Konténer a doboz, ha van gyermeke; gyermek nélkül a `list` jelző csak konténer-elemnél számít (kiürített konténer).
    if (containerItem(item) !== (kids.length > 0 || (box.list != null && containerItem(item)))) return 0;
    // Levél: az első sor (a típus) egyezése számít – a szabálysor nélkül újraírt szöveg is ugyanaz a tulajdonság; a
    // kiürített doboz bármelyik levélre hasonlíthat (gyengébben).
    if (!containerItem(item)) {
      const first = text => unescapeMarkdown(String(text ?? "")).split("\n")[0].trim();
      return first(box.text) === first(item.text) ? 1 : textOf(box) ? 0 : .5;
    }
    const children = item.children ?? [];
    if (item.kind === "array" || item.kind === "combo") return kids.length === children.length ? 1 : 0;
    const wanted = children.map(child => item.kind === "enum" ? String(child.text).trim() : (child.name ?? "").trim());
    const have = new Set(kids.map(kid => item.kind === "enum" ? textOf(kid) : nameOf(kid)));
    return wanted.filter(value => have.has(value)).length / Math.max(wanted.length, kids.length, 1) || (wanted.length + kids.length ? 0 : 1);
  }
  const sameLook = (item, box) => likeness(item, box) >= .5;
  // Párosító kulcs: a név; a név nélküli változat-konténernél (objektum testében) a kulcsszava.
  const itemKey = item => item.pseudo ? "\u0000" + item.word : (item.name ?? "").trim();
  const boxKey = box => nameOf(box) || (combinators.includes(String(box.nameNote ?? "").trim()) && box.list === true ? "\u0000" + String(box.nameNote).trim() : "");

  // ---- 1. menet: párosítás (módosítás nélkül) ----
  // Objektumonként: {pairs: Map(elem → doboz), deleted: [elem], added: [doboz]}; a doboz azonosítója szerint tárolva.
  const pairings = new Map(), deletedItems = [], pendingBoxes = [], moved = new Map(), movedItems = new Set();
  function pairObject(owner, items, kids) {
    const pairs = new Map(), claimed = new Set();
    const take = (item, kid) => { pairs.set(item, kid); claimed.add(kid.id); };
    const free = () => kids.filter(kid => !claimed.has(kid.id));
    // 1. Név szerint (több azonos nevű közül az, amelyik úgy néz ki, ahogy az elem generálva lett).
    // Egyforma hasonlóságnál az, amelyik ugyanazon a helyen áll (a dobozok sorrendje a generálásé).
    const best = (item, candidates) => {
      const aligned = kids.length === items.length ? kids[items.indexOf(item)] : null;
      let chosen = null, top = -1;
      for (const kid of candidates) {
        const score = likeness(item, kid) + (kid === aligned ? .25 : 0);
        if (score > top) { top = score; chosen = kid; }
      }
      return chosen;
    };
    for (const item of items) {
      const kid = best(item, free().filter(candidate => boxKey(candidate) === itemKey(item)));
      if (kid) take(item, kid);
    }
    // 2. A generálás kulcsa szerint (név nélküli doboz: „mező 1”, ismétlődő név: „név (2)” – ahogy a fájlba került).
    const effective = helpers.objectKeys(kids);
    for (const item of items) {
      if (pairs.has(item)) continue;
      const index = kids.findIndex((kid, at) => !claimed.has(kid.id) && "." + effective[at] === item.key);
      if (index >= 0) take(item, kids[index]);
    }
    // Rögzített elemek ($defs, változatok, a nem objektum gyökér doboza): nem törölhetők, nem nevezhetők át.
    const loose = items.filter(item => item.fixed && !pairs.has(item));
    if (loose.length === 1 && loose[0].single && free().length === 1) take(loose[0], free()[0]);
    else if (loose.length) {
      const item = loose[0];
      throw new StructureError("A(z) „" + (item.name ?? item.word ?? "gyökér") + "” " + (item.definition ? "definíció ($defs)" : "elem")
        + " a vásznon nem törölhető és nem nevezhető át" + editorOnly + ".");
    }
    // 3. Átnevezés: a pár nélküli elem az első olyan szabad dobozzal, amely úgy néz ki, ahogy az elem generálva lett
    // (csak a neve más). Ami így sem párosodik: törölt elem, illetve új (vagy máshonnan áthelyezett) doboz.
    for (const item of items) {
      if (pairs.has(item)) continue;
      const kid = best(item, free().filter(candidate => sameLook(item, candidate)));
      if (kid) take(item, kid);
    }
    const deleted = items.filter(item => !pairs.has(item)), added = free();
    pairings.set(owner.id, {pairs, deleted, added});
    deletedItems.push(...deleted);
    pendingBoxes.push(...added);
    for (const [item, kid] of pairs) walk(item, kid);
  }
  // Az elem (vagy null: új doboz) és a doboz részfájának párosítása.
  function walk(item, box) {
    const kids = kidsOf(box);
    if (item?.kind === "object") return pairObject(box, item.children, kids);
    if (item?.kind === "array" || item?.kind === "combo") {
      if (kids.length === item.children.length) item.children.forEach((child, index) => walk(child, kids[index]));
      return;
    }
    if (item?.kind === "enum" || box.list === true) return;
    // Levél, amely konténer lett, vagy új konténer: objektum, minden gyermeke új tulajdonság.
    if (kids.length) pairObject(box, [], kids);
  }
  pairObject(rootBox, tree.children, kidsOf(rootBox));
  if (tree.kind !== "object") {
    const extra = pairings.get(rootBox.id).added[0];
    if (extra) fail(extra, "új tulajdonság csak objektumsémába vehető fel (a séma gyökere nem objektum)");
  }
  // Áthelyezés: az új doboz, amely egy máshonnan eltűnt tulajdonsággal név és kinézet szerint egyértelműen egyezik, annak
  // a részsémáját viszi magával (a nem ábrázolt kulcsokkal együtt).
  while (pendingBoxes.length) {
    let found = false;
    for (const box of [...pendingBoxes]) {
      const candidates = deletedItems.filter(item => !movedItems.has(item) && !item.fixed && (item.name ?? "").trim() === nameOf(box) && sameLook(item, box));
      if (candidates.length !== 1) continue;
      moved.set(box.id, candidates[0]);
      movedItems.add(candidates[0]);
      pendingBoxes.splice(pendingBoxes.indexOf(box), 1);
      walk(candidates[0], box);
      found = true;
    }
    if (!found) walk(null, pendingBoxes.shift());
  }

  // ---- 2. menet: műveletek a dokumentumon ----
  const sameJSON = (a, b) => JSON.stringify(a) === JSON.stringify(b);
  // A típus beállítása a részsémán (helyben). Tömbbe csomagoláskor a leíró kulcsok a tulajdonságon maradnak, a többi az
  // elemre kerül; kibontáskor az elem kulcsai jönnek fel, a csak tömbön értelmes kulcsok törlődnek.
  function setType(schema, type) {
    const current = environment.typeOf(schema);
    if (type.kind === "array") {
      if (current.kind === "array") {
        if (!isObject(schema.items)) schema.items = {};
      } else {
        const inner = {};
        for (const key of Object.keys(schema)) if (!annotations.has(key)) { put(inner, key, schema[key]); delete schema[key]; }
        schema.type = "array";
        schema.items = inner;
      }
      if (renderType(environment.typeOf(schema.items)) !== renderType(type.item)) setType(schema.items, type.item);
      return;
    }
    if (current.kind === "array") {
      const inner = isObject(schema.items) ? schema.items : {};
      for (const key of ["type", ...arrayOnly]) delete schema[key];
      for (const key of Object.keys(inner)) if (!Object.hasOwn(schema, key)) put(schema, key, inner[key]);
    }
    if (type.kind === "any") { delete schema.type; delete schema.$ref; }
    else if (type.kind === "ref") { schema.$ref = environment.pointer(type.name); delete schema.type; }
    else { schema.type = type.names.length === 1 ? type.names[0] : [...type.names]; delete schema.$ref; }
  }
  const freshType = type => { const schema = {}; setType(schema, type); return schema; };

  // A doboz első sora levélmodellként; üres szövegnél az alapértelmezés (`string?`, ahol nincs elhagyható: `string`).
  function boxLeaf(box, canOptional) {
    const lines = unescapeMarkdown(String(box.text ?? "")).split("\n");
    const first = lines[0].trim();
    if (!first) return {type: {kind: "types", names: ["string"]}, optional: canOptional};
    const leaf = parseLeaf(first, environment.names, message => fail(box, message));
    if (leaf.optional && !canOptional) fail(box, "itt nem állhat `?` (csak objektum tulajdonsága lehet elhagyható)");
    return leaf;
  }
  // Enum-értékek a dobozokból: a változatlan szövegű doboz az eredeti értéket adja (a forrásbeli alakjával).
  function enumValues(box, item, current) {
    const kids = kidsOf(box), used = new Set(), keys = new Map(), values = [], order = [];
    if (!kids.length) fail(box, "az enumnak legalább egy értéke legyen");
    for (const kid of kids) {
      if (kidsOf(kid).length) fail(kid, "enum-érték nem lehet konténer");
      const text = textOf(kid);
      const index = (item?.children ?? []).findIndex((child, at) => !used.has(at) && String(child.text).trim() === text);
      let value, key;
      if (index >= 0) { used.add(index); value = current[index]; key = JSON.stringify(plainOf.get(item).enum[index]); }
      else { value = parseValue(text); key = JSON.stringify(value); }
      // Ismétlődés: csak ha új / átírt érték okozza (a forrásban már meglévő ismétlődés marad, ahogy van).
      if (keys.has(key) && (index < 0 || keys.get(key) < 0)) fail(kid, "ismétlődő enum-érték");
      if (!keys.has(key) || index < 0) keys.set(key, index);
      values.push(value);
      order.push(key);
    }
    // Változatlan, ha az értékek sorra ugyanazok (az idézőjel nélkül beírt szöveg is: `admin` = "admin").
    const unchanged = Boolean(item) && order.length === current.length && order.every((key, at) => key === JSON.stringify(plainOf.get(item).enum[at]));
    return {values, unchanged};
  }
  // Új részséma egy dobozból (ami nem párosodott és nem áthelyezés).
  function build(box) {
    if (box.list === true && isContainer(box)) return {value: {enum: enumValues(box, null, []).values}, optional: true};
    if (isContainer(box)) {
      const schema = {type: "object"};
      applyObject(schema, [], box);
      return {value: schema, optional: true};
    }
    const rest = unescapeMarkdown(String(box.text ?? "")).split("\n").slice(1).join("\n").trim();
    if (rest) fail(box, "a típus egy sor legyen (a szabálysor csak olvasható)");
    const leaf = boxLeaf(box, true);
    if (leaf.constant) return {value: {const: leaf.constant.value}, optional: true};
    const schema = freshType(leaf.type);
    if (leaf.fallback) schema.default = leaf.fallback.value;
    return {value: schema, optional: leaf.optional};
  }

  // A párosított elem módosítása a doboz szerint. Eredmény: {value (a részséma; többnyire ugyanaz az objektum), optional}.
  function applyNode(item, box, raw) {
    const kids = kidsOf(box);
    if (item.fixed && nameOf(box) !== (item.name ?? "").trim()) fail(box, "a név itt csak olvasható" + editorOnly);
    switch (item.kind) {
      case "object": {
        if (box.list === true) fail(box, "objektum nem váltható tömbre" + editorOnly);
        if (item.sourceText && item.text && !textOf(box).startsWith("▸ ") && textOf(box) !== item.text.trim()) {
          fail(box, "a konténer szabálya (" + unescapeMarkdown(item.text).replace(/`/g, "") + ") csak olvasható" + editorOnly);
        }
        applyObject(raw, item.children, box);
        return {value: raw, optional: Boolean(item.optional)};
      }
      case "enum": {
        if (box.list === false) fail(box, "enum nem váltható objektumra" + editorOnly);
        const {values, unchanged} = enumValues(box, item, raw.enum);
        if (!unchanged) { raw.enum = values; touch(); }
        return {value: raw, optional: Boolean(item.optional)};
      }
      case "array":
      case "combo": {
        if (kids.length !== item.children.length) {
          fail(box, item.kind === "array" ? "a tömb elemsémája nem törölhető és nem bővíthető" + editorOnly
            : "a változatok (" + item.word + ") száma a vásznon nem módosítható" + editorOnly);
        }
        item.children.forEach((child, index) => {
          const holder = item.kind === "array" ? raw : raw[item.word], key = item.kind === "array" ? "items" : child.index;
          const result = applyNode(child, kids[index], holder[key]);
          if (result.value !== holder[key]) { holder[key] = result.value; touch(); }
        });
        return {value: raw, optional: Boolean(item.optional)};
      }
      default: return applyLeaf(item, box, raw);
    }
  }
  function applyLeaf(item, box, raw) {
    const kids = kidsOf(box), canOptional = item.prop != null;
    // Konténerré tett levél: objektum (a gyermekei tulajdonságok) vagy enum (tömb-konténer).
    if (kids.length) {
      if (item.locked) fail(box, "ez a típus a vásznon nem alakítható át" + editorOnly);
      const schema = isObject(raw) ? raw : {};
      if (box.list === true) {
        schema.enum = enumValues(box, null, []).values;
        for (const key of ["const", "$ref"]) delete schema[key];
      } else {
        for (const key of ["const", "enum"]) delete schema[key];
        setType(schema, {kind: "types", names: ["object"]});
        applyObject(schema, [], box);
      }
      touch();
      return {value: schema, optional: Boolean(item.optional)};
    }
    if (textOf(box) === item.text.trim()) return {value: raw, optional: Boolean(item.optional)};
    const lines = unescapeMarkdown(String(box.text ?? "")).split("\n");
    const rest = lines.slice(1).join("\n").trim(), generated = unescapeMarkdown(item.text).split("\n");
    if (rest && rest !== generated.slice(1).join("\n").trim()) fail(box, "a szabálysor csak olvasható" + editorOnly);
    // Változatlan első sor, vagy kiürített doboz (az új, még üres doboz is ilyen): nincs teendő.
    if (lines[0].trim() === generated[0].trim() || (!lines[0].trim() && !rest)) return {value: raw, optional: Boolean(item.optional)};
    if (item.locked) fail(box, "ez a típus a vásznon nem szerkeszthető" + editorOnly);
    const before = item.leaf, after = boxLeaf(box, canOptional);
    if (renderLeaf(before) === renderLeaf(after)) return {value: raw, optional: Boolean(item.optional)};
    const schema = isObject(raw) ? raw : {};
    if (after.constant) {
      if (!before.constant || !sameJSON(before.constant.value, after.constant.value)) schema.const = after.constant.value;
      touch();
      return {value: schema, optional: Boolean(item.optional)};
    }
    // Konstansról típusra váltva a típus és az alapérték is a doboz szövegéből jön (a konstans alak ezeket nem mutatta).
    if (before.constant) { delete schema.const; setType(schema, after.type); }
    else if (renderType(before.type) !== renderType(after.type)) setType(schema, after.type);
    if (after.fallback) { if (!before.fallback || !sameJSON(before.fallback.value, after.fallback.value)) schema.default = after.fallback.value; }
    else if (before.fallback || before.constant) delete schema.default;
    touch();
    return {value: schema, optional: canOptional ? after.optional : false};
  }

  // Objektum tulajdonságai a doboz gyermekei szerint: átnevezés (a helye marad), törlés, új tulajdonság a végére, a
  // `required` lista igazítása. `items`: az objektum elemei (tulajdonságok és rögzített elemek); új objektumnál üres.
  function applyObject(schema, items, box) {
    const pairing = pairings.get(box.id) ?? {pairs: new Map(), deleted: [], added: kidsOf(box)};
    const {pairs} = pairing;
    // Rögzített elemek: $defs (a gyökérben), változat-konténerek.
    for (const item of items) {
      if (!item.fixed) continue;
      const kid = pairs.get(item);
      if (item.pseudo) { applyNode(item, kid, schema); continue; }
      if (item.single) {
        const result = applyNode(item, kid, schema);
        if (result.value !== schema) throw new StructureError("A séma gyökere a vásznon nem cserélhető le" + editorOnly + ".");
        continue;
      }
      const holder = rawOf.get(tree) === schema ? schema[item.at[0]] : null;
      if (!holder) continue;
      const result = applyNode(item, kid, own(holder, item.at[1]));
      if (result.value !== own(holder, item.at[1])) { put(holder, item.at[1], result.value); touch(); }
    }
    const properties = items.filter(item => !item.fixed);
    const byProp = new Map(properties.map(item => [item.prop, item]));
    const existing = isObject(schema.properties) ? schema.properties : {};
    // Végső kulcsok: a változatlan nevű megtartja a nyers kulcsát; az új / átnevezett a doboz nevét kapja, ütközésnél
    // „név (2)”, név nélkül „mező 1” (mint a sima JSON-konténernél).
    const unchangedName = (item, kid) => nameOf(kid) === (item.name ?? "").trim();
    const taken = new Set(Object.keys(existing).filter(key => { const item = byProp.get(key); return !item || (pairs.has(item) && unchangedName(item, pairs.get(item))); }));
    const assign = kid => {
      const name = nameOf(kid);
      let key = name || "mező 1", n = 1;
      while (taken.has(key)) key = name ? name + " (" + ++n + ")" : "mező " + ++n;
      taken.add(key);
      return key;
    };
    const entries = [], optional = new Map(), renamed = new Map(), removed = [];
    let dirty = false;
    for (const [key, value] of Object.entries(existing)) {
      const item = byProp.get(key);
      if (!item) { entries.push([key, value]); continue; }
      const kid = pairs.get(item);
      if (!kid) { removed.push(key); dirty = true; continue; }
      const result = applyNode(item, kid, value);
      const finalKey = unchangedName(item, kid) ? key : assign(kid);
      if (finalKey !== key) { renamed.set(key, finalKey); dirty = true; }
      if (result.value !== value) dirty = true;
      entries.push([finalKey, result.value]);
      optional.set(finalKey, result.optional);
    }
    for (const kid of pairing.added) {
      const origin = moved.get(kid.id);
      const result = origin ? applyNode(origin, kid, rawOf.get(origin)) : build(kid);
      const key = assign(kid);
      entries.push([key, result.value]);
      optional.set(key, result.optional);
      dirty = true;
    }
    if (dirty) {
      const next = {};
      for (const [key, value] of entries) put(next, key, value);
      schema.properties = next;
      touch();
    }
    // `required`: a törölt kikerül, az átnevezett követi a nevét, a többi a doboz `?` jele szerint.
    const before = schema.required;
    if (before != null && !Array.isArray(before)) {
      if (dirty || [...optional].some(([key, value]) => !value)) throw new StructureError("A `required` nem lista" + editorOnly + ".");
      return;
    }
    const drop = new Set(removed);
    let required = (before ?? []).filter(name => !drop.has(String(name))).map(name => renamed.get(String(name)) ?? name);
    for (const [key, isOptional] of optional) {
      const listed = required.some(name => String(name) === key);
      if (isOptional && listed) required = required.filter(name => String(name) !== key);
      else if (!isOptional && !listed) required.push(key);
    }
    if (!sameJSON(required, before ?? [])) {
      if (required.length) schema.required = required; else delete schema.required;
      touch();
    }
    // A függőségi listák az átnevezést követik.
    if (renamed.size) for (const word of ["dependentRequired", "dependencies"]) {
      if (!isObject(schema[word])) continue;
      const next = {};
      for (const [key, value] of Object.entries(schema[word])) put(next, renamed.get(key) ?? key, Array.isArray(value) ? value.map(name => renamed.get(String(name)) ?? name) : value);
      schema[word] = next;
    }
  }

  applyObject(document, tree.children, rootBox);
  return {changed, document};
}
