// JSON Schema szerinti ellenőrzés a böngészőben (docs/json-schema-plan.md, „érvényesítés élő adaton”): az adat-konténer
// dobozain jelzi, ami a sémának nem felel meg. Saját, kis érvényesítő (a szerver nem futtat JS-t, külső csomag nincs):
// a gyakori kulcsszavak a 2020-12-es és a draft-07-es írásmódban. Amit nem ismer (`format`, külső `$ref`,
// `unevaluatedProperties`, `$dynamicRef` …), azt nem ellenőrzi – nem jelez hibát miatta.
//
// `validate(schema, value)` → [{path: [kulcs | index …], message}] (legfeljebb `limit` tétel). A `value` sima JS-érték.

const isObject = value => value !== null && typeof value === "object" && !Array.isArray(value);
const typeOf = value => value === null ? "null" : Array.isArray(value) ? "array" : typeof value === "number" ? (Number.isInteger(value) ? "integer" : "number")
  : typeof value === "boolean" ? "boolean" : typeof value === "string" ? "string" : "object";
const typeNames = {null: "null", array: "lista", integer: "egész szám", number: "szám", boolean: "logikai érték", string: "szöveg", object: "objektum"};

function same(a, b) {
  if (a === b) return true;
  if (typeOf(a) !== typeOf(b) && !(typeof a === "number" && typeof b === "number")) return false;
  if (Array.isArray(a)) return a.length === b.length && a.every((item, i) => same(item, b[i]));
  if (isObject(a)) { const keys = Object.keys(a); return keys.length === Object.keys(b).length && keys.every(key => key in b && same(a[key], b[key])); }
  return false;
}
function pattern(source) { try { return new RegExp(source, "u"); } catch { try { return new RegExp(source); } catch { return null; } } }
const show = value => { const text = JSON.stringify(value); return text.length > 40 ? text.slice(0, 39) + "…" : text; };
// Szöveg hossza karakterben (kódpont), ahogy a szabvány számolja.
const lengthOf = text => [...text].length;

export function validate(schema, value, {limit = 200} = {}) {
  const problems = [];
  const root = schema;
  // Fájlon belüli hivatkozás (`#`, `#/$defs/X`, `#/definitions/X/properties/y`); más: nem ellenőrizzük.
  function resolve(ref) {
    if (typeof ref !== "string" || !ref.startsWith("#")) return undefined;
    let node = root;
    for (const part of ref.slice(1).split("/").filter(Boolean)) {
      const key = decodeURIComponent(part).replace(/~1/g, "/").replace(/~0/g, "~");
      if (Array.isArray(node)) node = node[Number(key)];
      else if (isObject(node)) node = node[key];
      else return undefined;
    }
    return node;
  }
  // `quiet`: csak az eredmény kell (anyOf, oneOf, not, if): a hibák nem kerülnek a listába.
  function check(node, data, path, depth, sink) {
    if (node === true || node === undefined) return true;
    if (node === false) { sink?.push({path, message: "itt nem állhat érték"}); return false; }
    if (!isObject(node) || depth > 64) return true;
    let fine = true;
    const fail = message => { fine = false; if (sink && sink.length < limit) sink.push({path, message}); };
    if (node.$ref != null) {
      const target = resolve(node.$ref);
      if (target !== undefined && !check(target, data, path, depth + 1, sink)) fine = false;
    }
    const kind = typeOf(data);
    if (node.type != null) {
      const wanted = Array.isArray(node.type) ? node.type : [node.type];
      if (!wanted.some(type => type === kind || (type === "number" && kind === "integer")
        || (type === "integer" && kind === "number" && Number.isInteger(data)))) {
        fail(wanted.map(type => typeNames[type] ?? type).join(" vagy ") + " kell, itt " + typeNames[kind] + " áll");
      }
    }
    if (Array.isArray(node.enum) && !node.enum.some(item => same(item, data))) fail("csak ezek egyike lehet: " + node.enum.slice(0, 8).map(show).join(", ") + (node.enum.length > 8 ? " …" : ""));
    if ("const" in node && !same(node.const, data)) fail("csak " + show(node.const) + " lehet");
    if (typeof data === "number") {
      if (typeof node.minimum === "number" && data < node.minimum) fail("legalább " + node.minimum + " kell");
      if (typeof node.maximum === "number" && data > node.maximum) fail("legfeljebb " + node.maximum + " lehet");
      // Draft-04 írásmód: a kizáró határ logikai érték a `minimum` / `maximum` mellett.
      const low = typeof node.exclusiveMinimum === "number" ? node.exclusiveMinimum : node.exclusiveMinimum === true ? node.minimum : undefined;
      const high = typeof node.exclusiveMaximum === "number" ? node.exclusiveMaximum : node.exclusiveMaximum === true ? node.maximum : undefined;
      if (typeof low === "number" && data <= low) fail("nagyobb kell, mint " + low);
      if (typeof high === "number" && data >= high) fail("kisebb kell, mint " + high);
      if (typeof node.multipleOf === "number" && node.multipleOf > 0) {
        const ratio = data / node.multipleOf;
        if (Math.abs(ratio - Math.round(ratio)) > 1e-9) fail(node.multipleOf + " többszöröse kell");
      }
    }
    if (typeof data === "string") {
      const length = lengthOf(data);
      if (typeof node.minLength === "number" && length < node.minLength) fail("legalább " + node.minLength + " karakter kell");
      if (typeof node.maxLength === "number" && length > node.maxLength) fail("legfeljebb " + node.maxLength + " karakter lehet");
      if (typeof node.pattern === "string") { const test = pattern(node.pattern); if (test && !test.test(data)) fail("nem illik a mintára: /" + node.pattern + "/"); }
    }
    if (Array.isArray(data)) {
      if (typeof node.minItems === "number" && data.length < node.minItems) fail("legalább " + node.minItems + " elem kell");
      if (typeof node.maxItems === "number" && data.length > node.maxItems) fail("legfeljebb " + node.maxItems + " elem lehet");
      if (node.uniqueItems === true && data.some((item, i) => data.slice(0, i).some(other => same(other, item)))) fail("az elemek nem ismétlődhetnek");
      // 2020-12: `prefixItems` + `items`; draft-07: `items` tömbként + `additionalItems`.
      const prefix = Array.isArray(node.prefixItems) ? node.prefixItems : Array.isArray(node.items) ? node.items : [];
      const rest = Array.isArray(node.items) ? node.additionalItems : node.items;
      data.forEach((item, i) => {
        const rule = i < prefix.length ? prefix[i] : rest;
        if (rule !== undefined && !check(rule, item, [...path, i], depth + 1, sink)) fine = false;
      });
      if (node.contains !== undefined) {
        const hits = data.filter(item => check(node.contains, item, path, depth + 1, null)).length;
        const least = typeof node.minContains === "number" ? node.minContains : 1;
        if (hits < least) fail("legalább " + least + " megfelelő elem kell");
        if (typeof node.maxContains === "number" && hits > node.maxContains) fail("legfeljebb " + node.maxContains + " megfelelő elem lehet");
      }
    }
    if (isObject(data)) {
      const keys = Object.keys(data);
      if (Array.isArray(node.required)) for (const name of node.required) if (typeof name === "string" && !(name in data)) fail("hiányzik: " + name);
      if (typeof node.minProperties === "number" && keys.length < node.minProperties) fail("legalább " + node.minProperties + " tulajdonság kell");
      if (typeof node.maxProperties === "number" && keys.length > node.maxProperties) fail("legfeljebb " + node.maxProperties + " tulajdonság lehet");
      const properties = isObject(node.properties) ? node.properties : {};
      const patterns = isObject(node.patternProperties) ? Object.entries(node.patternProperties).map(([source, rule]) => [pattern(source), rule]).filter(([test]) => test) : [];
      for (const key of keys) {
        const at = [...path, key];
        let covered = false;
        if (key in properties) { covered = true; if (!check(properties[key], data[key], at, depth + 1, sink)) fine = false; }
        for (const [test, rule] of patterns) if (test.test(key)) { covered = true; if (!check(rule, data[key], at, depth + 1, sink)) fine = false; }
        if (!covered && node.additionalProperties !== undefined) {
          if (node.additionalProperties === false) { fine = false; if (sink && sink.length < limit) sink.push({path: at, message: "a séma nem ismer ilyen tulajdonságot"}); }
          else if (!check(node.additionalProperties, data[key], at, depth + 1, sink)) fine = false;
        }
        if (node.propertyNames !== undefined && !check(node.propertyNames, key, at, depth + 1, null)) {
          fine = false;
          if (sink && sink.length < limit) sink.push({path: at, message: "a név nem felel meg a sémának"});
        }
      }
      const needs = {...(isObject(node.dependentRequired) ? node.dependentRequired : {})};
      // Draft-07: `dependencies` (lista: kötelező társak; séma: további szabály).
      if (isObject(node.dependencies)) for (const [key, rule] of Object.entries(node.dependencies)) {
        if (Array.isArray(rule)) needs[key] = rule;
        else if (key in data && !check(rule, data, path, depth + 1, sink)) fine = false;
      }
      for (const [key, names] of Object.entries(needs)) {
        if (!(key in data) || !Array.isArray(names)) continue;
        for (const name of names) if (!(name in data)) fail("a(z) " + key + " mellé kell: " + name);
      }
      if (isObject(node.dependentSchemas)) for (const [key, rule] of Object.entries(node.dependentSchemas)) {
        if (key in data && !check(rule, data, path, depth + 1, sink)) fine = false;
      }
    }
    if (Array.isArray(node.allOf)) for (const part of node.allOf) if (!check(part, data, path, depth + 1, sink)) fine = false;
    if (Array.isArray(node.anyOf) && node.anyOf.length && !node.anyOf.some(part => check(part, data, path, depth + 1, null))) fail("egyik megengedett változatnak sem felel meg");
    if (Array.isArray(node.oneOf) && node.oneOf.length) {
      const hits = node.oneOf.filter(part => check(part, data, path, depth + 1, null)).length;
      if (hits === 0) fail("egyik megengedett változatnak sem felel meg");
      else if (hits > 1) fail("egyszerre több változatnak is megfelel (pontosan egy kell)");
    }
    if (node.not !== undefined && check(node.not, data, path, depth + 1, null)) fail("a séma tiltja ezt az értéket");
    if (node.if !== undefined) {
      const branch = check(node.if, data, path, depth + 1, null) ? node.then : node.else;
      if (branch !== undefined && !check(branch, data, path, depth + 1, sink)) fine = false;
    }
    return fine;
  }
  check(schema, value, [], 0, problems);
  // Ugyanaz a hiba több úton is előkerülhet (`$ref` + `allOf`): egyszer elég.
  const seen = new Set();
  return problems.filter(item => { const key = JSON.stringify(item.path) + "\u0000" + item.message; return seen.has(key) ? false : seen.add(key); });
}
