// Példányok tömör alakja a kliensen (worksheet-json.js): betöltve teljes dobozok, mentve a közös rész egyszer.
import assert from "node:assert/strict";
const {decodeWorksheet, encodeWorksheet, sharedPart} = await import("../../Public/worksheet-json.js");

const stored = {
  title: "Példány",
  instances: [{id: "g1", type: "box", text: "Közös", name: "Szerver", pos: {x: 0, y: 0}, w: 176, h: 80, fill: "@5"}],
  nodes: [
    {id: "a", type: "box", instance: "g1", no: 1, pos: {x: 10, y: 20}},
    {id: "b", type: "box", instance: "g1", no: 2, pos: {x: 300, y: 20}, comment: "tartalék", tags: ["teszt"]},
    {id: "c", type: "box", text: "Sima", pos: {x: 0, y: 300}, w: 100, h: 50},
    {id: "d", type: "box", instance: "nincs", no: 1, text: "Árva", pos: {x: 0, y: 0}},
  ],
  edges: [],
};
const sheet = decodeWorksheet(structuredClone(stored));
assert.equal(sheet.instances, undefined);
const [a, b, c, d] = sheet.nodes;
assert.deepEqual([a.text, a.name, a.width, a.fill, a.position], ["Közös", "Szerver", 176, "@5", {x: 10, y: 20}]);
assert.deepEqual([b.text, b.comment, b.tags, b.no, b.position.x], ["Közös", "tartalék", ["teszt"], 2, 300]);
assert.equal(c.text, "Sima");
// Csoport nélküli jelölés: önálló doboz.
assert.deepEqual([d.instance, d.no, d.text], [undefined, undefined, "Árva"]);
assert.deepEqual(sharedPart(a), sharedPart({...b}));
// A két példány nem osztozik objektumon.
a.extra = {x: 1};
assert.notEqual(sheet.nodes[0], sheet.nodes[1]);

const again = encodeWorksheet(sheet);
assert.equal(again.instances.length, 1);
assert.deepEqual([again.instances[0].id, again.instances[0].text, again.instances[0].w], ["g1", "Közös", 176]);
assert.deepEqual(again.nodes[1], {type: "box", id: "b", pos: {x: 300, y: 20}, tags: ["teszt"], comment: "tartalék", instance: "g1", no: 2});
assert.equal(again.nodes[2].text, "Sima");
// Példány nélküli lap: változatlan alak.
assert.equal(encodeWorksheet({title: "x", nodes: [c], edges: []}).instances, undefined);
console.log("instances: rendben");
