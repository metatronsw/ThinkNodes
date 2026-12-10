// JSON Schema ↔ dobozok (Public/schema-boxes.js, docs/json-schema-plan.md): séma-nézet, a váz visszaírása célzott
// módosítással, tulajdonságok közti szabályok nyilai. Futtatás a server/ mappából: node Tests/Editor/schema-boxes.mjs
import {assert, passed} from "./soft-assert.mjs";
import {generateBoxes, boxesSource, boxTree, StructureError, writable, defaultTypeColors, localLayout} from "../../Public/structure-boxes.js";

const container = {id: "c0ffee", type: "box", position: {x: 100, y: 100}, width: 240, height: 120, text: "", name: "ember.schema.json", fontSize: 16};
const options = {format: "schema", typeColors: {...defaultTypeColors, string: 5, integer: 4, number: 15, boolean: 6}};

// A szerkesztő alkalmazási lépése (editor.js applyStructure): a meglévő doboz mezői frissülnek, az új létrejön, a megszűnő
// törlődik; a konténerbe tett, a generálásban nem szereplő doboz a konténer gyermeke marad.
function apply(result, previous) {
  const byId = new Map(previous.map(node => [node.id, node]));
  const nodes = result.nodes.map(({id, parent, fields}) => {
    const node = {...(byId.get(id) ?? {id}), parent};
    for (const [key, value] of Object.entries(fields)) if (value === undefined) delete node[key]; else node[key] = value;
    return node;
  });
  return [{...previous[0], ...result.patch}, ...nodes];
}
// A lap: a konténer és a dobozai; `text` a forrásfájl.
function open(source) {
  const text = typeof source === "string" ? source : JSON.stringify(source, null, 2) + "\n";
  const sheet = {text, nodes: [container], edges: []};
  regenerate(sheet);
  return sheet;
}
function regenerate(sheet) {
  const result = generateBoxes(sheet.text, sheet.nodes[0], {...options, previous: sheet.nodes.slice(1)});
  sheet.nodes = apply(result, sheet.nodes);
  sheet.edges = result.edges;
}
// A szerkesztő szinkronja (writeStructure): a dobozokból írt forrás; ha változott, a fájl felülíródik és újragenerál.
// A végén a dobozokból újra írt forrás betűre a fájl (nincs oda-vissza írás).
function sync(sheet) {
  const text = boxesSource(sheet.nodes, container.id, {format: "schema", previous: sheet.text});
  const changed = text !== sheet.text;
  if (changed) { sheet.text = text; regenerate(sheet); }
  assert.equal(boxesSource(sheet.nodes, container.id, {format: "schema", previous: sheet.text}), sheet.text, "a szinkron után nincs több változás");
  return changed;
}

const schemaOf = sheet => JSON.parse(sheet.text);
const kids = (sheet, parent) => sheet.nodes.filter(node => node.parent === (parent?.id ?? container.id));
const box = (sheet, name, parent) => kids(sheet, parent).find(node => node.name === name);
let serial = 0;
const add = (sheet, parent, fields) => { const node = {id: "new" + ++serial, type: "box", parent: parent?.id ?? container.id, text: "", ...fields}; sheet.nodes.push(node); return node; };
const remove = (sheet, node) => {
  const gone = new Set([node.id]);
  for (let grew = true; grew;) { grew = false; for (const item of sheet.nodes) if (gone.has(item.parent) && !gone.has(item.id)) { gone.add(item.id); grew = true; } }
  sheet.nodes = sheet.nodes.filter(item => !gone.has(item.id));
};
const fails = (sheet, pattern) => assert.throws(() => sync(sheet), error => error instanceof StructureError && (!pattern || pattern.test(error.message)), String(pattern));

const person = {
  $schema: "https://json-schema.org/draft/2020-12/schema",
  title: "Ember", description: "Egy ember adatai.",
  type: "object", required: ["name", "age", "role"], additionalProperties: false,
  properties: {
    name: {type: "string", minLength: 1, description: "Teljes név"},
    age: {type: "integer", minimum: 0, maximum: 150, default: 18},
    email: {type: "string", format: "email", "x-pii": true},
    role: {enum: ["admin", "user", "guest"]},
    tags: {type: "array", items: {type: "string", minLength: 2}, uniqueItems: true, description: "Címkék"},
    nick: {type: ["string", "null"]},
    address: {$ref: "#/$defs/Address"},
    pets: {type: "array", items: {type: "object", properties: {kind: {const: "dog"}, legs: {type: "integer"}}}},
    contact: {oneOf: [{title: "Telefon", type: "string", pattern: "^\\+?[0-9]+$"}, {type: "integer"}]},
    home: {type: "object", required: ["street"], properties: {street: {type: "string", $comment: "utca"}, no: {type: "integer"}}},
  },
  $defs: {Address: {type: "object", required: ["city"], properties: {city: {type: "string"}, zip: {type: "string", pattern: "^[0-9]{4}$"}}}},
};

// ---- Séma-nézet -----------------------------------------------------------------------------------------------------
{
  assert.equal(writable("schema"), true);
  const tree = boxTree(JSON.stringify(person), "schema").root;
  const child = name => tree.children.find(item => item.name === name);
  assert.equal(child("name").text, "string\n`1..`");
  assert.equal(child("age").text, "integer = 18\n`0..150`");
  assert.equal(child("email").text, "string?\n`email`");
  assert.equal(child("role").note, "enum");
  assert.equal(child("tags").text, "[string]?\n`unique` `2..`");
  assert.equal(child("nick").text, "string | null?");
  // Elhagyható konténer: `?` a név előtti jelben.
  assert.equal(child("contact").note, "oneOf?");
  assert.equal(child("home").note, "?");
  assert.equal(child("pets").note, "?");
  // A típusra nem érvényes szabály nem jelenik meg (hatástalan), a `+N` jelbe számít.
  const odd = boxTree(JSON.stringify({properties: {a: {type: "string", minimum: 3, maxLength: 9}, b: {minimum: 3, maxLength: 9}}}), "schema").root;
  assert.equal(odd.children[0].text, "string?\n`..9`");
  assert.equal(odd.children[0].note, "+1");
  assert.equal(odd.children[1].text, "any?\n`3..`, `..9`".replace("`, `", ", "));
  // Üres és csak `type: object` séma: üres, bővíthető konténer; nem objektum gyökér: egyetlen doboz.
  assert.equal(boxTree("{}", "schema").root.children.length, 0);
  assert.equal(boxTree('{"type": "object"}', "schema").root.children.length, 0);
  assert.equal(boxTree('{"type": "string", "title": "Név"}', "schema").root.children[0].text, "string");
  // Objektum tulajdonságokkal és változatokkal: a tulajdonságok látszanak, a változatok külön konténerben.
  const mixed = boxTree(JSON.stringify({properties: {a: {type: "string"}}, anyOf: [{required: ["a"]}, {type: "null"}]}), "schema").root;
  assert.deepEqual(mixed.children.map(item => item.note ?? item.name), ["a", "anyOf"]);
  assert.equal(mixed.children[1].children.length, 2);
}

// ---- Változás nélkül a forrás betűre ugyanaz ------------------------------------------------------------------------
{
  const sources = [
    JSON.stringify(person),
    JSON.stringify(person, null, 4) + "\n\n",
    '{ "properties": { "a":  { "type": "number", "minimum": 1.0, "maximum": 1e3, "default": 12345678901234567890 } },\n\t"required": ["a"] }',
    '{"properties": {"__proto__": {"type": "string"}, "constructor": {"type": "integer"}, "toString": {"enum": [1]}}, "required": ["__proto__"]}',
    '{"properties": {"": {"type": "string"}, " a ": {"type": "string"}, "a": {"type": "string"}, "so\\nr": {"type": "integer"}, "10": {}, "2": true, "x": false}}',
    '{"definitions": {"a | b": {"type": "string"}, "string": {"type": "integer"}, "x?": {}, "[y]": {}, "= 1": {}},'
      + ' "properties": {"p": {"$ref": "#/definitions/a | b"}, "q": {"$ref": "#/definitions/string"}, "r": {"$ref": "#/definitions/x?"},'
      + ' "s": {"$ref": "#/definitions/[y]"}, "t": {"$ref": "#/definitions/= 1"}, "u": {"$ref": "https://example.com/s.json"}, "v": {"$ref": "#/nincs"}}}',
    '{"properties": {"t": {"prefixItems": [{"type": "string"}, {"type": "integer"}]}, "o": {"items": [{"type": "string"}]}, "c": {"const": null}, "d": {"default": {"a": [1]}}}}',
    '{"type": "array", "items": {"type": "object", "properties": {"a": {"type": "string"}}}}',
    '{"oneOf": [{"type": "string"}, {"properties": {"a": {}}}], "$defs": {"T": {"enum": ["a", "a", 1, null, {"x": 1}]}}}',
    '{"properties": {"a": {"type": "string"}}, "allOf": [{"if": {"properties": {"a": {"const": "x"}}}, "then": {"required": ["a"]}}, {"type": "object"}], "required": "a"}',
    '{"$defs": {"A": {"type": "string"}}, "definitions": {"A": {"type": "integer"}, "B": {"$ref": "#/$defs/A"}}}',
  ];
  for (const source of sources) {
    const sheet = open(source);
    assert.equal(sync(sheet), false, "változatlan dobozokból nincs írás: " + source.slice(0, 60));
    assert.equal(sheet.text, source);
    // Újragenerálás után is (a dobozok azonosítói megmaradnak).
    const ids = sheet.nodes.map(node => node.id).join();
    regenerate(sheet);
    assert.equal(sheet.nodes.map(node => node.id).join(), ids);
    assert.equal(sync(sheet), false);
  }
}

// ---- A váz szerkesztése ---------------------------------------------------------------------------------------------
{
  // Átnevezés: a kulcs helye marad, a `required` követi, a többi kulcs érintetlen.
  let sheet = open(person);
  box(sheet, "name").name = "fullName";
  assert.equal(sync(sheet), true);
  let schema = schemaOf(sheet);
  assert.deepEqual(Object.keys(schema.properties).slice(0, 2), ["fullName", "age"]);
  assert.deepEqual(schema.required, ["fullName", "age", "role"]);
  assert.deepEqual(schema.properties.fullName, person.properties.name);
  assert.deepEqual({...schema, properties: null, required: null}, {...person, properties: null, required: null});
  // A doboz megtartja az azonosítóját (a vonalai megmaradnak).
  assert.ok(box(sheet, "fullName"));

  // Típus: a szabálysor nélkül begépelve is; a nem illő szabály a fájlban marad, de nem látszik.
  box(sheet, "age").text = "string";
  assert.equal(sync(sheet), true);
  schema = schemaOf(sheet);
  assert.deepEqual(schema.properties.age, {type: "string", minimum: 0, maximum: 150});
  assert.equal(box(sheet, "age").text, "string");
  assert.equal(box(sheet, "age").nameNote, "+2");

  // `?`: ki / be a `required` listából; az üres lista törlődik.
  box(sheet, "age").text = "string?";
  box(sheet, "email").text = "string\n`email`";
  assert.equal(sync(sheet), true);
  assert.deepEqual(schemaOf(sheet).required, ["fullName", "role", "email"]);
  assert.deepEqual(schemaOf(sheet).properties.email, person.properties.email);
  const small = open({properties: {a: {type: "string"}}, required: ["a"]});
  box(small, "a").text = "string?";
  sync(small);
  assert.deepEqual(schemaOf(small), {properties: {a: {type: "string"}}});
  box(small, "a").text = "string";
  sync(small);
  assert.deepEqual(schemaOf(small), {properties: {a: {type: "string"}}, required: ["a"]});

  // Alapérték és konstans.
  sheet = open(person);
  box(sheet, "age").text = "integer = 21";
  box(sheet, "nick").text = 'string? = "nincs"';
  sync(sheet);
  assert.equal(schemaOf(sheet).properties.age.default, 21);
  assert.deepEqual(schemaOf(sheet).properties.nick, {type: "string", default: "nincs"});
  box(sheet, "age").text = "integer";
  box(sheet, "nick").text = '= "x"';
  sync(sheet);
  assert.deepEqual(schemaOf(sheet).properties.age, {type: "integer", minimum: 0, maximum: 150});
  assert.deepEqual(schemaOf(sheet).properties.nick, {type: "string", default: "nincs", const: "x"});
  box(sheet, "nick").text = "integer | null";
  sync(sheet);
  assert.deepEqual(schemaOf(sheet).properties.nick, {type: ["integer", "null"]});
  assert.ok(schemaOf(sheet).required.includes("nick"));

  // Tömb ↔ egyszerű típus: csomagoláskor a leírás a tulajdonságon marad, a szabály az elemre kerül; kibontáskor vissza.
  sheet = open(person);
  box(sheet, "name").text = "[string]";
  sync(sheet);
  assert.deepEqual(schemaOf(sheet).properties.name, {description: "Teljes név", type: "array", items: {type: "string", minLength: 1}});
  box(sheet, "name").text = "string";
  sync(sheet);
  assert.deepEqual(schemaOf(sheet).properties.name, {description: "Teljes név", type: "string", minLength: 1});
  box(sheet, "tags").text = "[integer]?";
  sync(sheet);
  assert.deepEqual(schemaOf(sheet).properties.tags.items, {type: "integer", minLength: 2});
  box(sheet, "tags").text = "integer?";
  sync(sheet);
  assert.deepEqual(schemaOf(sheet).properties.tags, {type: "integer", description: "Címkék", minLength: 2});
  box(sheet, "tags").text = "[[number]]?";
  sync(sheet);
  assert.deepEqual(schemaOf(sheet).properties.tags, {description: "Címkék", type: "array", items: {type: "array", items: {type: "number", minLength: 2}}});

  // Hivatkozás: a $defs-név beírása `$ref`-et állít (nyíllal), más típus leveszi.
  sheet = open(person);
  box(sheet, "nick").text = "Address?";
  sync(sheet);
  assert.deepEqual(schemaOf(sheet).properties.nick, {$ref: "#/$defs/Address"});
  assert.equal(sheet.edges.filter(edge => edge.target === box(sheet, "Address").id).length, 2);
  box(sheet, "address").text = "[Address]";
  sync(sheet);
  assert.deepEqual(schemaOf(sheet).properties.address, {type: "array", items: {$ref: "#/$defs/Address"}});
  box(sheet, "address").text = "boolean";
  sync(sheet);
  assert.deepEqual(schemaOf(sheet).properties.address, {type: "boolean"});
  box(sheet, "address").text = "any?";
  sync(sheet);
  assert.deepEqual(schemaOf(sheet).properties.address, {});
}

// ---- Új, törölt, áthelyezett tulajdonság ----------------------------------------------------------------------------
{
  let sheet = open(person);
  // Új doboz: név és típus; név nélkül „mező 1”, üres szöveggel `string?`; azonos névnél „név (2)”.
  add(sheet, null, {name: "phone", text: "string"});
  add(sheet, null, {});
  add(sheet, null, {name: "age", text: "number?"});
  assert.equal(sync(sheet), true);
  let schema = schemaOf(sheet);
  assert.deepEqual(Object.keys(schema.properties).slice(-3), ["phone", "mező 1", "age (2)"]);
  assert.deepEqual(schema.properties.phone, {type: "string"});
  assert.deepEqual(schema.properties["mező 1"], {type: "string"});
  assert.deepEqual(schema.required, ["name", "age", "role", "phone"]);
  assert.equal(box(sheet, "mező 1").text, "string?");
  assert.ok(Object.keys(schema).indexOf("properties") < Object.keys(schema).indexOf("$defs"));

  // Törlés: a tulajdonság és a `required` bejegyzése; a beágyazott objektumban is.
  remove(sheet, box(sheet, "age"));
  remove(sheet, box(sheet, "street", box(sheet, "home")));
  sync(sheet);
  schema = schemaOf(sheet);
  assert.ok(!("age" in schema.properties) && "age (2)" in schema.properties);
  assert.deepEqual(schema.required, ["name", "role", "phone"]);
  assert.deepEqual(schema.properties.home, {type: "object", properties: {no: {type: "integer"}}});

  // Több egyszerre: törlés és átnevezés ugyanabban a konténerben (a változatlan szövegű doboz az átnevezett).
  sheet = open(person);
  remove(sheet, box(sheet, "email"));
  box(sheet, "name").name = "n";
  sync(sheet);
  assert.deepEqual(schemaOf(sheet).properties.n, person.properties.name);
  assert.ok(!("email" in schemaOf(sheet).properties) && !("name" in schemaOf(sheet).properties));

  // Áthelyezés másik konténerbe: a részséma a nem ábrázolt kulcsokkal megy át, a `required` mindkét helyen igazodik.
  sheet = open(person);
  box(sheet, "email").parent = box(sheet, "home").id;
  box(sheet, "street", box(sheet, "home")).parent = container.id;
  sync(sheet);
  schema = schemaOf(sheet);
  assert.deepEqual(schema.properties.home.properties.email, person.properties.email);
  assert.deepEqual(schema.properties.street, person.properties.home.properties.street);
  assert.ok(!("email" in schema.properties) && !("street" in schema.properties.home.properties));
  assert.deepEqual(schema.required, ["name", "age", "role", "street"]);
  assert.ok(!("required" in schema.properties.home));
  // Konténer áthelyezése a tartalmával (a $defs-be is).
  const home = box(sheet, "home");
  home.parent = box(sheet, "Address").id;
  sync(sheet);
  schema = schemaOf(sheet);
  assert.deepEqual(schema.$defs.Address.properties.home.properties.email, person.properties.email);
  assert.ok(!("home" in schema.properties));

  // Új konténer: objektum a gyermekeivel; tömb-konténer: enum.
  sheet = open(person);
  const geo = add(sheet, null, {name: "geo", list: false});
  add(sheet, geo, {name: "lat", text: "number"});
  add(sheet, geo, {name: "lon", text: "number"});
  const level = add(sheet, null, {name: "level", list: true});
  add(sheet, level, {text: "low"});
  add(sheet, level, {text: '"high"'});
  add(sheet, level, {text: "3"});
  sync(sheet);
  schema = schemaOf(sheet);
  assert.deepEqual(schema.properties.geo, {type: "object", properties: {lat: {type: "number"}, lon: {type: "number"}}, required: ["lat", "lon"]});
  assert.deepEqual(schema.properties.level, {enum: ["low", "high", 3]});
  // Levélből objektum: gyermeket kap.
  add(sheet, box(sheet, "nick"), {name: "short", text: "string?"});
  sync(sheet);
  assert.deepEqual(schemaOf(sheet).properties.nick, {type: "object", properties: {short: {type: "string"}}});
  // Üres sémából indulva.
  const empty = open("{}");
  add(empty, null, {name: "id", text: "integer"});
  sync(empty);
  assert.deepEqual(schemaOf(empty), {properties: {id: {type: "integer"}}, required: ["id"]});
}

// ---- Enum -----------------------------------------------------------------------------------------------------------
{
  const sheet = open(person);
  const role = box(sheet, "role");
  add(sheet, role, {text: "editor"});
  kids(sheet, role)[1].text = '"member"';
  remove(sheet, kids(sheet, role)[2]);
  sync(sheet);
  assert.deepEqual(schemaOf(sheet).properties.role, {enum: ["admin", "member", "editor"]});
  box(sheet, "role").name = "szerep";
  sync(sheet);
  assert.deepEqual(schemaOf(sheet).required, ["name", "age", "szerep"]);
  // Ismétlődő és üres enum: hiba, nincs írás.
  const before = sheet.text;
  add(sheet, box(sheet, "szerep"), {text: "admin"});
  fails(sheet, /ismétlődő/);
  assert.equal(sheet.text, before);
  for (const kid of kids(sheet, box(sheet, "szerep"))) remove(sheet, kid);
  fails(sheet, /legalább egy/);
  // A számok forrásbeli alakja megmarad a nem érintett értékeknél.
  const numbers = open('{\n  "properties": {\n    "n": {\n      "enum": [1.0, 2.50, 1e3]\n    },\n    "m": {"type": "number", "minimum": 0.10}\n  }\n}\n');
  add(numbers, box(numbers, "n"), {text: "7"});
  sync(numbers);
  assert.ok(numbers.text.includes("1.0,") && numbers.text.includes("2.50,") && numbers.text.includes("1e3,") && numbers.text.includes("0.10"));
  assert.deepEqual(schemaOf(numbers).properties.n.enum, [1, 2.5, 1000, 7]);
}

// ---- Ami csak olvasható: hiba, a fájl nem változik ------------------------------------------------------------------
{
  const attempt = (change, pattern) => {
    const sheet = open(person), before = sheet.text;
    change(sheet);
    fails(sheet, pattern);
    assert.equal(sheet.text, before);
  };
  attempt(sheet => { box(sheet, "age").text = "integer\n`0..120`"; }, /szabálysor/);
  attempt(sheet => { box(sheet, "age").text = "intege"; }, /ismeretlen típus/);
  attempt(sheet => { box(sheet, "age").text = "integer = tizennyolc"; }, /alapérték/);
  attempt(sheet => { box(sheet, "age").text = "string | Address"; }, /felsorolás/);
  attempt(sheet => { box(sheet, "age").text = "integer??"; }, /\?/);
  attempt(sheet => { remove(sheet, box(sheet, "Address")); }, /definíció/);
  attempt(sheet => { box(sheet, "Address").name = "Cím"; }, /definíció|csak olvasható/);
  attempt(sheet => { remove(sheet, kids(sheet, box(sheet, "contact"))[0]); }, /változatok/);
  attempt(sheet => { kids(sheet, box(sheet, "contact"))[0].name = "Mobil"; }, /név/);
  attempt(sheet => { kids(sheet, box(sheet, "contact"))[1].text = "integer?"; }, /nem állhat/);
  attempt(sheet => { container.text; sheet.nodes[0] = {...sheet.nodes[0]}; box(sheet, "home").list = true; }, /tömbre/);
  attempt(sheet => { box(sheet, "role").list = false; }, /objektumra/);
  attempt(sheet => { add(sheet, box(sheet, "pets"), {name: "x", text: "string"}); }, /elemsém/);
  // Nem szerkeszthető típus (külső hivatkozás, `prefixItems`): a név és a törlés megy, a típus nem.
  const locked = open({properties: {u: {$ref: "https://example.com/s.json"}, t: {prefixItems: [{type: "string"}]}}});
  box(locked, "u").text = "string?";
  fails(locked, /nem szerkeszthető/);
  regenerate(locked);
  box(locked, "u").name = "url";
  remove(locked, box(locked, "t"));
  sync(locked);
  assert.deepEqual(schemaOf(locked), {properties: {url: {$ref: "https://example.com/s.json"}}});
  // A zárt objektum jele csak olvasható; a változatok tartalma viszont szerkeszthető.
  const closed = open({properties: {inner: {type: "object", additionalProperties: false, properties: {a: {type: "string"}}}}});
  assert.equal(box(closed, "inner").text, "`closed`");
  box(closed, "inner").text = "";
  fails(closed, /closed/);
  const variants = open(person);
  kids(variants, box(variants, "contact"))[1].text = "number";
  kids(variants, box(variants, "legs", kids(variants, box(variants, "pets"))[0])).length;
  box(variants, "legs", kids(variants, box(variants, "pets"))[0]).text = "integer";
  box(variants, "zip", box(variants, "Address")).name = "postal";
  sync(variants);
  assert.deepEqual(schemaOf(variants).properties.contact.oneOf[1], {type: "number"});
  assert.deepEqual(schemaOf(variants).properties.pets.items.required, ["legs"]);
  assert.deepEqual(Object.keys(schemaOf(variants).$defs.Address.properties), ["city", "postal"]);
  // Nem objektum gyökér: a típus szerkeszthető, új tulajdonság nem vehető fel.
  const scalar = open('{"type": "string", "minLength": 1}');
  kids(scalar)[0].text = "integer";
  sync(scalar);
  assert.deepEqual(schemaOf(scalar), {type: "integer", minLength: 1});
  add(scalar, null, {name: "a", text: "string"});
  fails(scalar, /gyökere nem objektum/);
}

// ---- Különleges kulcsok ---------------------------------------------------------------------------------------------
{
  const sheet = open('{"properties": {"__proto__": {"type": "string"}, "constructor": {"type": "integer"}}, "required": ["__proto__"]}');
  box(sheet, "constructor").text = "integer";
  add(sheet, null, {name: "hasOwnProperty", text: "boolean?"});
  box(sheet, "__proto__").text = "number";
  sync(sheet);
  const schema = schemaOf(sheet);
  assert.deepEqual(Object.keys(schema.properties), ["__proto__", "constructor", "hasOwnProperty"]);
  assert.deepEqual(Object.getOwnPropertyDescriptor(schema.properties, "__proto__").value, {type: "number"});
  assert.deepEqual(schema.required, ["__proto__", "constructor"]);
  box(sheet, "constructor").name = "__proto__";
  sync(sheet);
  assert.deepEqual(Object.keys(schemaOf(sheet).properties), ["__proto__", "__proto__ (2)", "hasOwnProperty"]);
  // Az átnevezést a függőségi listák követik.
  const dependent = open({properties: {card: {type: "string"}, address: {type: "string"}}, dependentRequired: {card: ["address"]}});
  box(dependent, "address").name = "billing";
  box(dependent, "card").name = "creditCard";
  sync(dependent);
  assert.deepEqual(schemaOf(dependent).dependentRequired, {creditCard: ["billing"]});
}

// ---- Tulajdonságok közti szabályok: feliratos nyilak ----------------------------------------------------------------
{
  const sheet = open({
    type: "object",
    properties: {country: {type: "string"}, zip: {type: "string"}, state: {type: "string"}, card: {type: "string"}, billing: {type: "string"}, vat: {type: "string"}},
    dependentRequired: {card: ["billing"]},
    dependentSchemas: {vat: {required: ["country"], properties: {zip: {minLength: 4}}}},
    if: {properties: {country: {const: "US"}}, required: ["country"]},
    then: {required: ["state"], properties: {zip: {pattern: "^[0-9]{5}$"}}},
    else: {properties: {state: {const: ""}}},
    allOf: [{if: {properties: {card: {enum: ["amex", "visa"]}}}, then: {required: ["vat"]}}],
  });
  const id = name => box(sheet, name).id;
  const edge = (from, to) => sheet.edges.find(item => item.source === id(from) && item.target === id(to));
  assert.equal(edge("card", "billing").label, "requires");
  assert.equal(edge("vat", "country").label, "if set → required");
  assert.equal(edge("vat", "zip").label, "if set → 4..");
  assert.equal(edge("country", "state").label, 'if = "US" → required; if not = "US" → = ""');
  assert.equal(edge("country", "zip").label, 'if = "US" → /^[0-9]{5}$/');
  assert.equal(edge("card", "vat").label, 'if in ["amex", "visa"] → required');
  // A feltételt hordozó `allOf`-tag nyílként látszik, nem dobozként; a kapcsolati kulcsok nem számítanak a `+N` jelbe.
  assert.ok(!kids(sheet).some(node => node.nameNote === "allOf"));
  assert.equal(sheet.nodes[0].nameNote, undefined);
  assert.equal(sync(sheet), false);
  // Átnevezés után a nyilak a forrásból újra előállnak.
  box(sheet, "billing").name = "invoice";
  sync(sheet);
  assert.equal(edge("card", "invoice").label, "requires");
}

// ---- Elrendezés: a $defs a tulajdonságok mellett (álló) vagy alattuk (fekvő konténer) ------------------------------
{
  const sheet = open(person);
  const edges = node => ({left: node.position.x - node.width / 2, right: node.position.x + node.width / 2,
    top: node.position.y - node.height / 2, bottom: node.position.y + node.height / 2});
  const properties = () => kids(sheet).filter(node => node.name !== "Address").map(edges);
  const address = () => edges(box(sheet, "Address"));
  // Kézi méret nélkül (álló): a tulajdonságok egy oszlopban, a $defs jobbra mellettük.
  assert.equal(new Set(properties().map(item => item.left)).size, 1, "a tulajdonságok egy oszlopban");
  assert.ok(address().left > Math.max(...properties().map(item => item.right)), "a $defs a tulajdonságoktól jobbra");
  assert.ok(address().top < Math.max(...properties().map(item => item.bottom)), "a $defs a tulajdonságok mellett, nem alattuk");
  // Fekvő kézi méret: a tulajdonságok sorban egymás mellett, a $defs alattuk.
  Object.assign(sheet.nodes[0], {layoutWidth: 1400, layoutHeight: 400});
  regenerate(sheet);
  const tops = properties().map(item => item.top);
  assert.ok(new Set(properties().map(item => item.left)).size > 3, "a tulajdonságok egymás mellett");
  assert.ok(Math.max(...properties().map(item => item.right)) <= sheet.nodes[0].position.x + sheet.nodes[0].width / 2, "a tulajdonságok a konténer szélességében");
  assert.ok(address().top > Math.max(...properties().map(item => item.bottom)), "a $defs a tulajdonságok alatt");
  assert.ok(Math.min(...tops) === tops[0]);
  assert.equal(sync(sheet), false, "az elrendezés nem módosítja a forrást");
  // Vissza állóra: újra mellette.
  Object.assign(sheet.nodes[0], {layoutWidth: 400, layoutHeight: 1400});
  regenerate(sheet);
  assert.ok(address().left > Math.max(...properties().map(item => item.right)), "álló konténerben a $defs újra jobbra");
  // A definíció a rá hivatkozó tulajdonság mellett (álló), illetve alatta (fekvő).
  const near = (a, b) => Math.abs(a - b) < 1;
  assert.ok(near(address().top, edges(box(sheet, "address")).top), "álló: az Address az address magasságában");
  Object.assign(sheet.nodes[0], {layoutWidth: 1400, layoutHeight: 400});
  regenerate(sheet);
  const right = sheet.nodes[0].position.x + sheet.nodes[0].width / 2 - 14;
  assert.ok(near(address().left, Math.min(edges(box(sheet, "address")).left, right - box(sheet, "Address").width)), "fekvő: az Address az address alatt");
  // Hivatkozott definíció a hivatkozó definíció alá: Address → Street.
  const chained = open({type: "object", properties: {a: {type: "string"}, b: {$ref: "#/$defs/Address"}},
    $defs: {Street: {type: "object", properties: {name: {type: "string"}}}, Address: {type: "object", properties: {street: {$ref: "#/$defs/Street"}, city: {type: "string"}}}}});
  Object.assign(chained.nodes[0], {layoutWidth: 1400, layoutHeight: 300});
  regenerate(chained);
  const at = name => edges(box(chained, name));
  assert.ok(near(at("Address").left, at("b").left) && at("Address").top > at("b").bottom, "Address a b alatt");
  assert.ok(near(at("Street").left, at("Address").left) && at("Street").top > at("Address").bottom, "Street az Address alatt");
}

// ---- Belső doboz átméretezése: csak a saját tartalma rendeződik újra ----------------------------------------------
{
  const sheet = open(person);
  const role = box(sheet, "role");
  const before = new Map(sheet.nodes.map(node => [node.id, structuredClone(node)]));
  // A felhasználó szélesebbre húzza (a bal felső sarka marad).
  const left = role.position.x - role.width / 2, top = role.position.y - role.height / 2;
  Object.assign(role, {width: 700, height: 60, position: {x: left + 350, y: top + 30}, layoutWidth: 700, layoutHeight: 60});
  const current = new Map(sheet.nodes.map(node => [node.id, node]));
  const result = generateBoxes(sheet.text, sheet.nodes[0], {...options, previous: sheet.nodes.slice(1)});
  const local = localLayout(result, role.id, current);
  const values = kids(sheet, role).map(node => node.id);
  assert.deepEqual(local.nodes.map(node => node.id).sort(), [role.id, ...values].sort(), "csak a doboz és a leszármazottai");
  const own = local.nodes.find(node => node.id === role.id).fields;
  assert.ok(near2(own.position.x - own.width / 2, left) && near2(own.position.y - own.height / 2, top), "a bal felső sarok marad");
  const tops = local.nodes.filter(node => node.id !== role.id).map(node => node.fields.position.y);
  assert.equal(new Set(tops).size, 1, "a szélesebb enum-konténerben az értékek egy sorban");
  assert.deepEqual(local.grown.map(item => item.id), [container.id], "a konténer kiszélesedik");
  assert.ok(local.grown[0].width >= 700 + 2 * 14);
  // A többi doboz érintetlen (a localLayout nem módosít).
  for (const node of sheet.nodes) if (node.id !== role.id) assert.deepEqual(node, before.get(node.id));
  function near2(a, b) { return Math.abs(a - b) < 1; }
}

// ---- Véletlen próba: tetszőleges séma és szerkesztés ----------------------------------------------------------------
// Állítások: (1) csak StructureError dobódhat; (2) hiba esetén a fájl nem változik; (3) siker után a fájl érvényes JSON,
// és a dobozokból újra írva betűre ugyanaz; (4) a nem törlő szerkesztések után minden jelölő kulcs (`x-keep`) megvan.
{
  // Más maggal / több körrel: SCHEMA_SEED=7 SCHEMA_ROUNDS=5000 node Tests/Editor/schema-boxes.mjs
  let seed = Number(process.env.SCHEMA_SEED ?? 20261208);
  const rounds = Number(process.env.SCHEMA_ROUNDS ?? 400);
  const random = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 4294967296; };
  const pick = list => list[Math.floor(random() * list.length)];
  const names = ["a", "b", "name", "id", "x y", "10", "é", "__proto__", "t"];
  let marker = 0;
  function randomSchema(depth) {
    const roll = random(), keep = {"x-keep": ++marker};
    if (depth < 3 && roll < .22) {
      const properties = {};
      for (const name of names) if (random() < .35) properties[name] = randomSchema(depth + 1);
      const required = Object.keys(properties).filter(() => random() < .5);
      return {...keep, type: "object", properties, ...(required.length ? {required} : {}), ...(random() < .2 ? {additionalProperties: false} : {})};
    }
    if (roll < .32) return {...keep, enum: [...new Set(Array.from({length: 1 + Math.floor(random() * 4)}, () => pick(["a", "b", 1, 2.5, true, null, "x y"])))]};
    if (roll < .42) return {...keep, type: "array", items: randomSchema(depth + 1), ...(random() < .5 ? {minItems: 1} : {})};
    if (roll < .5) return {...keep, $ref: pick(["#/$defs/T", "#/$defs/U", "https://example.com/x"])};
    if (roll < .56 && depth < 3) return {...keep, [pick(["oneOf", "anyOf", "allOf"])]: [randomSchema(depth + 1), randomSchema(depth + 1)]};
    if (roll < .6) return {...keep, const: pick(["k", 3, false])};
    if (roll < .63) return random() < .5;
    const type = pick(["string", "integer", "number", "boolean", "null", ["string", "null"], undefined]);
    return {...keep, ...(type ? {type} : {}), ...(random() < .3 ? {minimum: 0, maxLength: 9} : {}), ...(random() < .2 ? {default: pick([1, "d", null])} : {}), ...(random() < .2 ? {description: "leírás"} : {})};
  }
  const markers = text => (text.match(/"x-keep"/g) ?? []).length;
  const texts = ["string", "integer?", "[string]", "number | null", "T", "[U]?", "any", "= 5", "boolean = true", "", "hibás típus", "object", "string\n`1..`"];
  let writes = 0, errors = 0;
  for (let round = 0; round < rounds; round++) {
    const root = randomSchema(0);
    const schema = isPlain(root) && root.properties ? root : {properties: {only: root}};
    schema.$defs = {T: randomSchema(2), U: {type: "string"}};
    const sheet = open(JSON.stringify(schema, null, pick([0, 2, "\t"])));
    assert.equal(sync(sheet), false);
    for (let step = 0; step < 4; step++) {
      const before = sheet.text, boxes = sheet.nodes.slice(1);
      const target = boxes.length ? pick(boxes) : null;
      const action = pick(["text", "text", "name", "delete", "add", "move", "list"]);
      let destructive = false;
      if (action === "text" && target) target.text = pick(texts);
      else if (action === "name" && target) target.name = pick([...names, "", "új név"]);
      else if (action === "delete" && target) { remove(sheet, target); destructive = true; }
      else if (action === "add") add(sheet, random() < .5 || !target ? null : target, {name: pick([...names, ""]), text: pick(texts), ...(random() < .15 ? {list: random() < .5} : {})});
      else if (action === "move" && target) { const to = pick([container, ...boxes]); if (to.id !== target.id && !descends(sheet, to, target)) { target.parent = to.id; destructive = true; } }
      else if (action === "list" && target) { target.list = pick([true, false, undefined]); destructive = true; }
      // Típusváltás a levélből konténerbe / vissza és a szabályok kibontása is elhagyhat kulcsot: a jelölők számát csak a
      // névváltásnál kérjük számon.
      try {
        const changed = sync(sheet);
        if (changed) writes++;
        JSON.parse(sheet.text);
        if (action === "name" && !destructive && markers(sheet.text) !== markers(before) && process.env.SCHEMA_SHOW) console.log(before, "\n=>", target.name, "\n", sheet.text);
        if (action === "name" && !destructive) assert.equal(markers(sheet.text), markers(before), "átnevezés nem veszíthet kulcsot");
      } catch (error) {
        if (!(error instanceof StructureError)) throw error;
        errors++;
        assert.equal(sheet.text, before);
        // Hiba után az „Újragenerálás” helyreállít.
        regenerate(sheet);
        assert.equal(new Set(sheet.nodes.map(node => node.id)).size, sheet.nodes.length, "nincs két azonos azonosítójú doboz");
        assert.equal(sync(sheet), false);
      }
    }
  }
  assert.ok(writes > rounds / 2 && errors > rounds / 8, "a véletlen próba írt is és hibázott is: " + writes + " / " + errors);
  function isPlain(value) { return value != null && typeof value === "object" && !Array.isArray(value); }
  function descends(sheet, node, ancestor) {
    const byId = new Map(sheet.nodes.map(item => [item.id, item]));
    for (let at = node; at; at = byId.get(at.parent)) if (at.id === ancestor.id) return true;
    return false;
  }
}


// ---- Formátumtartó visszaírás: csak az érintett sorok változnak ----
{
  const source = String.raw`{
    "$schema": "https://json-schema.org/draft/2020-12/schema",
    "title": "Term\u00e9k",
    "type": "object",
    "properties": {
        "id":    { "type": "integer", "minimum": 1 },
        "name":  { "type": "string", "minLength": 1, "description": "N\u00e9v" },
        "price": {"type":"number","minimum":0.50},
        "tags":  { "type": "array", "items": { "type": "string" } },
        "size":  { "enum": ["S", "M", "L"] },
        "box": {
            "type": "object",
            "properties": {
                "width": { "type": "number" }
            }
        }
    },
    "required": ["id", "name"]
}
`;
  const lines = text => text.split("\n");
  const changedLines = (before, after) => lines(after).filter(line => !lines(before).includes(line));
  // Típusváltás: egyetlen sor változik, a többi betűre ugyanaz (behúzás, igazító szóközök, \u-írásmód, 0.50).
  let sheet = open(source);
  box(sheet, "id").text = "string";
  assert.ok(sync(sheet), "a típusváltás ír");
  assert.equal(changedLines(source, sheet.text).length, 1, "csak az id sora változik: " + JSON.stringify(changedLines(source, sheet.text)));
  assert.match(changedLines(source, sheet.text)[0], /^ {8}"id": {4}\{ "type": "string", "minimum": 1 \},$/);
  assert.equal(lines(sheet.text).length, lines(source).length, "a sorok száma nem változik");
  assert.ok(sheet.text.includes('"price": {"type":"number","minimum":0.50},') && sheet.text.includes('"title": "Term\\u00e9k"'), "az érintetlen sorok írásmódja marad");
  // Új tulajdonság: egy új sor, a testvérek stílusában (egy sorban); a `required` sora marad.
  sheet = open(source);
  add(sheet, null, {name: "stock", text: "integer?"});
  assert.ok(sync(sheet));
  let fresh = changedLines(source, sheet.text);
  assert.ok(fresh.some(line => /^ {8}"stock": \{ "type": "integer" \}$/.test(line)), "új sor a testvérek stílusában: " + JSON.stringify(fresh));
  assert.ok(sheet.text.includes('    "required": ["id", "name"]\n'), "a required sora változatlan");
  assert.ok(sheet.text.endsWith("}\n") && JSON.parse(sheet.text).properties.stock.type === "integer");
  // Kötelezővé tétel: csak a `required` sora változik, egy sorban marad.
  sheet = open(source);
  box(sheet, "price").text = "number";
  sync(sheet);
  fresh = changedLines(source, sheet.text);
  assert.deepEqual(fresh, ['    "required": ["id", "name", "price"]'], "csak a required sora: " + JSON.stringify(fresh));
  // Enum-érték törlése és átnevezés: a sor egy sorban marad; az átnevezett kulcs értéke betűre a régi.
  sheet = open(source);
  remove(sheet, kids(sheet, box(sheet, "size")).find(node => node.text.includes("M")));
  box(sheet, "name").name = "label";
  sync(sheet);
  fresh = changedLines(source, sheet.text);
  assert.ok(fresh.includes('        "size":  { "enum": ["S", "L"] },'), "enum egy sorban: " + JSON.stringify(fresh));
  assert.ok(fresh.includes('        "label":  { "type": "string", "minLength": 1, "description": "N\\u00e9v" },'), "átnevezés: az érték betűre marad: " + JSON.stringify(fresh));
  // Beágyazott (többsoros) objektum belsejében: csak a belső sor változik.
  sheet = open(source);
  box(sheet, "width", box(sheet, "box")).text = "integer?";
  sync(sheet);
  assert.deepEqual(changedLines(source, sheet.text), ['                "width": { "type": "integer" }']);
  // Tabulátoros és CRLF nélküli, tömör (egysoros) fájl is stabil.
  const compact = '{"type":"object","properties":{"a":{"type":"string"},"b":{"type":"integer"}},"required":["a","b"]}';
  sheet = open(compact);
  box(sheet, "b").text = "number";
  sync(sheet);
  assert.equal(sheet.text, '{"type":"object","properties":{"a":{"type":"string"},"b":{"type":"number"}},"required":["a","b"]}', "a tömör fájl tömör marad");
}


// ---- Objektumszintű szabályok a konténer szövegében, leírás buboréksúgóként ----
{
  const sheet = open({type: "object", properties: {
    meta: {type: "object", description: "Szabad kulcsok.", minProperties: 1, maxProperties: 5, additionalProperties: false,
      propertyNames: {pattern: "^[a-z]+$"}, patternProperties: {"^x-": {type: "string", minLength: 2}}, properties: {id: {type: "integer", title: "Azonosító", examples: [1, 42]}}},
    plain: {type: "object", properties: {a: {type: "string"}}},
  }});
  const meta = box(sheet, "meta"), plain = box(sheet, "plain");
  assert.equal(meta.text, "`closed, 1..5 props, names: /^[a-z]+$/, /^x-/: string 2..`", "objektumszabályok egy kódsorban");
  assert.equal(meta.nameNote, "?", "az új kulcsok nem számítanak a +N jelbe");
  assert.equal(plain.text, "", "szabály nélkül üres a konténer szövege");
  assert.equal(meta.hint, "Szabad kulcsok.");
  assert.equal(box(sheet, "id", meta).hint, "Azonosító\ne.g. 1, 42");
  assert.equal(box(sheet, "a", plain).hint, undefined);
  // A szabálysor csak olvasható: a váz szerkesztése mellett a fájlban marad.
  box(sheet, "id", meta).text = "string?";
  assert.ok(sync(sheet));
  const written = schemaOf(sheet).properties.meta;
  assert.deepEqual([written.minProperties, written.maxProperties, written.propertyNames, written.patternProperties["^x-"].minLength, written.properties.id.type],
    [1, 5, {pattern: "^[a-z]+$"}, 2, "string"]);
}

passed("schema-boxes: rendben");

// ---- Érvényesítés élő adaton (schema-validate.js, structure-boxes.js dataProblems) ---------------------------------
{
  const {validate} = await import("../../Public/schema-validate.js?v=1");
  const {dataProblems, generateBoxes} = await import("../../Public/structure-boxes.js?v=17");
  const rules = {type: "object", required: ["name", "price"], additionalProperties: false, properties: {
    name: {type: "string", minLength: 2}, price: {type: "number", minimum: 0}, kind: {enum: ["a", "b"]},
    tags: {type: "array", items: {$ref: "#/$defs/tag"}, uniqueItems: true, maxItems: 3},
    size: {oneOf: [{type: "integer"}, {type: "string", pattern: "^[SML]$"}]}},
    $defs: {tag: {type: "string", maxLength: 4}},
    if: {properties: {kind: {const: "b"}}, required: ["kind"]}, then: {required: ["size"]}};
  const at = (data, path) => validate(rules, data).filter(item => JSON.stringify(item.path) === JSON.stringify(path)).map(item => item.message);
  assert.deepEqual(validate(rules, {name: "Alma", price: 1.5, kind: "a", tags: ["x", "y"], size: "M"}), []);
  assert.deepEqual(at({name: "Alma"}, []), ["hiányzik: price"]);
  assert.deepEqual(at({name: "A", price: -1}, ["name"]), ["legalább 2 karakter kell"]);
  assert.deepEqual(at({name: "A", price: -1}, ["price"]), ["legalább 0 kell"]);
  assert.equal(at({name: "Alma", price: "sok"}, ["price"])[0], "szám kell, itt szöveg áll");
  assert.equal(at({name: "Alma", price: 1, kind: "c"}, ["kind"])[0], 'csak ezek egyike lehet: "a", "b"');
  assert.deepEqual(at({name: "Alma", price: 1, extra: 1}, ["extra"]), ["a séma nem ismer ilyen tulajdonságot"]);
  assert.deepEqual(at({name: "Alma", price: 1, tags: ["ok", "hosszu"]}, ["tags", 1]), ["legfeljebb 4 karakter lehet"]);
  assert.deepEqual(at({name: "Alma", price: 1, tags: ["a", "a"]}, ["tags"]), ["az elemek nem ismétlődhetnek"]);
  assert.deepEqual(at({name: "Alma", price: 1, size: "XL"}, ["size"]), ["egyik megengedett változatnak sem felel meg"]);
  assert.deepEqual(at({name: "Alma", price: 1, kind: "b"}, []), ["hiányzik: size"]);
  // Ismeretlen kulcsszó és külső hivatkozás nem hiba; a logikai séma érvényes.
  assert.deepEqual(validate({format: "email", $ref: "https://example.com/x.json", unevaluatedProperties: false}, {a: 1}), []);
  assert.deepEqual(validate(true, 1), []);
  assert.equal(validate(false, 1).length, 1);
  assert.equal(validate({type: "integer"}, 2.0).length, 0);
  assert.equal(validate({type: "integer"}, 2.5).length, 1);
  // A hiba azon a dobozon áll, amelyik az értéket mutatja; a hiányzó tulajdonság a konténeren.
  const source = '{"$schema": "aru.schema.json", "name": "A", "price": 39.10, "tags": ["ok", "hosszu"], "box": {"w": 1}}\n';
  const schemaText = JSON.stringify({type: "object", required: ["id"], properties: {name: {minLength: 2}, price: {maximum: 10},
    tags: {items: {maxLength: 4}}, box: {required: ["h"]}}});
  const container = {id: "k", type: "box", position: {x: 0, y: 0}, width: 240, height: 120, text: "", fontSize: 16};
  const made = generateBoxes(source, container, {format: "json"});
  const sheet = [container, ...made.nodes.map(node => ({id: node.id, parent: node.parent, ...node.fields}))];
  const found = dataProblems(source, schemaText, sheet, "k");
  const named = name => sheet.find(node => node.name === name).id;
  assert.equal(found.count, 5);
  assert.deepEqual(found.boxes.get("k"), ["hiányzik: id"]);
  assert.deepEqual(found.boxes.get(named("name")), ["legalább 2 karakter kell"]);
  assert.deepEqual(found.boxes.get(named("price")), ["legfeljebb 10 lehet"]);
  assert.deepEqual(found.boxes.get(named("box")), ["hiányzik: h"]);
  const tagBoxes = sheet.filter(node => node.parent === named("tags"));
  assert.deepEqual(found.boxes.get(tagBoxes[1].id), ["legfeljebb 4 karakter lehet"]);
  assert.equal(found.boxes.has(tagBoxes[0].id), false);
  assert.equal(dataProblems("{hibás", schemaText, sheet, "k"), null);
  assert.equal(dataProblems(source, "nem json", sheet, "k"), null);
  assert.equal(dataProblems('{"id": 1}', schemaText, [container], "k").count, 0);
}
console.log("schema-validate: rendben");
