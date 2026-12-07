// JSON Schema → struktúra-konténer fája (docs/json-schema-plan.md, 1. lépés: csak olvasás), 2026-12-07.
// A struktúra-konténer (structure-boxes.js) `schema` formátuma ezt hívja; a dobozokban a séma saját szavai állnak
// (`string`, `integer`, `email`), átfordítás nélkül. DOM nélkül, Node-ból tesztelhető (Tests/Editor/structure-boxes.mjs).
//
// Leképezés (a terv 1., 4. és 5. fejezete):
// - objektum (`properties`) → konténer; tulajdonság → doboz: név = kulcs, szöveg = típus (`string`, `[integer]`,
//   `string | null`), a `required`-ből hiányzónál `?` a típus után, és a doboz „csak keret” (papírszínű kitöltés);
// - a szöveg 2. sora a szabálysor kódként: `0..150`, `>0`, `*5`, `2..64`, `/minta/`, `email`, `unique`;
// - `const` / `default`: `= "x"` / `integer = 18`;
// - `enum` → tömb-konténer az értékekkel (jel: `enum`); `oneOf` / `anyOf` / `allOf` → konténer a változatokkal (a kulcsszó
//   a jel); tömb objektum elemmel → tömb-konténer, benne az elem;
// - `$ref` (fájlon belüli: `#/$defs/X`, `#/definitions/X`) → doboz a névvel és nyíl a `$defs` konténeréhez; a `$defs`
//   a gyökérben a tulajdonságok után; külső hivatkozás: a cím szövegként, `$ref` jellel;
// - nem ábrázolt kulcsok: `+N` jel; `deprecated`: jel. A `description` / `title` nem jelenik meg (a doboznak nincs súgója).

// Az ábrázolt (vagy szándékosan elhagyott, csak leíró) kulcsok; a többi a `+N` jelbe számít.
const known = new Set(["$schema", "$id", "$defs", "definitions", "$comment", "type", "properties", "required", "items", "prefixItems",
  "enum", "const", "default", "$ref", "oneOf", "anyOf", "allOf", "description", "title", "examples", "deprecated",
  "minimum", "maximum", "exclusiveMinimum", "exclusiveMaximum", "multipleOf", "minLength", "maxLength", "pattern", "format",
  "minItems", "maxItems", "uniqueItems", "additionalProperties"]);
const combinators = ["oneOf", "anyOf", "allOf"];
const isObject = value => value != null && typeof value === "object" && !Array.isArray(value);

// Sémának számít-e a forrás: `*.schema.json` név, vagy a gyökérben `$schema` kulcs (a menü ennél kínálja a séma-nézetet).
export function looksLikeSchema(filename, text) {
  if (/\.schema\.json$/i.test(String(filename ?? ""))) return true;
  const head = String(text ?? "").slice(0, 4000);
  return /^\s*\{/.test(head) && /"\$schema"\s*:/.test(head);
}

// `helpers`: a struktúra-konténer modul közös elemei (körkörös importálás nélkül): {StructureError, escapeMarkdown,
// depthLimit, generatedLimit, nameLimit}.
export function schemaTree(source, helpers) {
  const {StructureError, escapeMarkdown, depthLimit, generatedLimit, nameLimit} = helpers;
  let schema;
  try { schema = JSON.parse(source); } catch (error) { throw new StructureError("Hibás JSON: " + error.message); }
  if (!isObject(schema)) throw new StructureError("A séma gyökere nem objektum.");
  const defs = {...(isObject(schema.definitions) ? schema.definitions : {}), ...(isObject(schema.$defs) ? schema.$defs : {})};
  let count = 0;
  const counted = () => { if (++count > generatedLimit) throw new StructureError("Túl sok elem (legfeljebb " + generatedLimit + ")."); };
  const cleanName = name => String(name).replace(/[\r\n]+/g, " ").slice(0, nameLimit);

  // Fájlon belüli hivatkozás neve (`#/$defs/X`, `#/definitions/X`), vagy null.
  const localRef = ref => {
    const match = /^#\/(?:\$defs|definitions)\/(.+)$/.exec(String(ref ?? ""));
    if (!match) return null;
    const name = match[1].replace(/~1/g, "/").replace(/~0/g, "~");
    return Object.hasOwn(defs, name) ? name : null;
  };
  // Egyszerű érték szövege (enum, const, default): a JSON alakja, szövegnél idézőjellel.
  const literal = value => escapeMarkdown(JSON.stringify(value) ?? "null");

  // A típus szövege: `string`, `string | null`, hivatkozásnál a név; tömbnél `[elem]`.
  function typeText(node) {
    if (!isObject(node)) return node === false ? "never" : "any";
    if (node.$ref != null) return localRef(node.$ref) ?? String(node.$ref);
    if (Array.isArray(node.enum)) return "enum";
    const types = Array.isArray(node.type) ? node.type.map(String) : node.type != null ? [String(node.type)] : [];
    if (types.length === 1 && types[0] === "array" || (!types.length && (node.items != null || node.prefixItems != null))) {
      const items = isObject(node.items) ? node.items : Array.isArray(node.prefixItems) ? node.prefixItems[0] : null;
      return "[" + (items ? typeText(items) : "any") + "]";
    }
    if (types.length) return types.join(" | ");
    if (node.const !== undefined) return typeof node.const === "string" ? "string" : typeof node.const === "number"
      ? (Number.isInteger(node.const) ? "integer" : "number") : typeof node.const === "boolean" ? "boolean" : "any";
    if (isObject(node.properties)) return "object";
    return "any";
  }
  // A szabálysor (kódként): a tartomány a típus szerint (szöveg: hossz, szám: érték, tömb: elemszám).
  function rules(node) {
    if (!isObject(node)) return "";
    const parts = [];
    const range = (low, high) => low != null || high != null ? (low ?? "") + ".." + (high ?? "") : null;
    const value = range(node.minimum, node.maximum), length = range(node.minLength, node.maxLength), items = range(node.minItems, node.maxItems);
    for (const part of [value, length, items]) if (part) parts.push(part);
    if (typeof node.exclusiveMinimum === "number") parts.push(">" + node.exclusiveMinimum);
    if (typeof node.exclusiveMaximum === "number") parts.push("<" + node.exclusiveMaximum);
    if (node.multipleOf != null) parts.push("*" + node.multipleOf);
    if (typeof node.pattern === "string") parts.push("/" + node.pattern + "/");
    if (typeof node.format === "string") parts.push(node.format);
    if (node.uniqueItems === true) parts.push("unique");
    if (!parts.length) return "";
    const line = parts.join(", ");
    // Kódként; ha a sorban visszaper (backtick) van, dupla határolóval.
    return line.includes("`") ? "`` " + line + " ``" : "`" + line + "`";
  }
  // A név előtti jel: fajta és jelzők (legfeljebb 24 karakter).
  function noteFor(node, kind = null) {
    if (!isObject(node)) return kind ?? undefined;
    const extra = Object.keys(node).filter(key => !known.has(key)).length;
    const parts = [kind, node.deprecated === true ? "deprecated" : null, extra ? "+" + extra : null,
      node.$ref != null && !localRef(node.$ref) ? "$ref" : null].filter(Boolean);
    return parts.length ? parts.join(" ").slice(0, 24) : undefined;
  }

  // Egy tulajdonság (vagy tömbelem, változat) eleme. `optional`: nincs a `required`-ben.
  function item(key, name, node, optional, depth) {
    counted();
    if (depth > depthLimit) throw new StructureError("Túl mély séma (legfeljebb " + depthLimit + " szint).");
    const base = {key, name: name == null ? undefined : cleanName(name), optional: optional || undefined};
    if (!isObject(node)) return {...base, text: escapeMarkdown(typeText(node)), sourceText: true};
    for (const word of combinators) {
      if (!Array.isArray(node[word])) continue;
      const children = node[word].map((variant, index) => item("#" + index, isObject(variant) && typeof variant.title === "string" ? variant.title : undefined,
        variant, false, depth + 1));
      return {...base, note: noteFor(node, word), list: true, text: "", children};
    }
    if (Array.isArray(node.enum)) {
      const seen = new Map();
      const children = node.enum.map((value, index) => {
        counted();
        const raw = JSON.stringify(value) ?? "null", repeat = seen.get(raw) ?? 0;
        seen.set(raw, repeat + 1);
        return {key: repeat ? "#" + index : "=" + raw, text: literal(value), sourceText: true};
      });
      return {...base, note: noteFor(node, "enum"), list: true, text: "", children};
    }
    if (isObject(node.properties) && node.$ref == null) return {...base, note: noteFor(node), ...objectBody(node, depth)};
    // Tömb objektum (vagy enum, változatos) elemmel: tömb-konténer, benne az elem.
    const items = isObject(node.items) ? node.items : null;
    if (items && items.$ref == null && (isObject(items.properties) || Array.isArray(items.enum) || combinators.some(word => Array.isArray(items[word])))) {
      return {...base, note: noteFor(node), list: true, text: "", children: [item("items", undefined, items, false, depth + 1)]};
    }
    // Levél: típus (? ha elhagyható), `const` / `default`, alatta a szabálysor (a tömbé és az eleméé).
    let text = escapeMarkdown(typeText(node) + (optional ? "?" : ""));
    if (node.const !== undefined) text = "= " + literal(node.const);
    else if (node.default !== undefined) text += " = " + literal(node.default);
    const line = [rules(node), items ? rules(items) : ""].filter(Boolean).join(" ");
    const target = localRef(node.$ref) ?? (items ? localRef(items.$ref) : null);
    return {...base, note: noteFor(node), text: line ? text + "\n" + line : text, sourceText: true, refs: target ? [target] : []};
  }
  // Objektum teste: a tulajdonságok a forrás sorrendjében; `additionalProperties: false` → `closed` a konténer szövegében.
  function objectBody(node, depth) {
    const required = new Set(Array.isArray(node.required) ? node.required.map(String) : []);
    const children = Object.entries(node.properties ?? {}).map(([name, child]) => item("." + name, name, child, !required.has(name), depth + 1));
    return {list: false, children, ...(node.additionalProperties === false ? {text: "`closed`", sourceText: true} : {text: ""})};
  }

  // A gyökér: a séma tulajdonságai (vagy egy nem objektum séma egyetlen doboza), utána a `$defs` konténerei / dobozai.
  const rootBody = isObject(schema.properties) ? objectBody(schema, 0)
    : {list: false, text: "", children: [item("#root", typeof schema.title === "string" ? schema.title : undefined, schema, false, 1)]};
  const definitions = Object.entries(defs).map(([name, node]) => ({...item("$defs." + name, name, node, false, 1), ref: name}));
  return {...rootBody, children: [...rootBody.children, ...definitions]};
}
