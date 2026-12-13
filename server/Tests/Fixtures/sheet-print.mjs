// A szinkronellenőrzés közös teszteseteinek előállítása (docs/szinkron-modositasok-plan.md, 8. fázis):
//   node Tests/Fixtures/sheet-print.mjs        → Tests/Fixtures/sheet-print.json
// A kanonikus alakok kézzel írt elvárások (a szkript ellenőrzi, hogy a JS megvalósítás ezeket adja); a lapkódokat a JS
// megvalósítás számolja a sheet-patch.json lapjaira – a Swift-pár (SheetFingerprintTests) ugyanezeket várja.
import {readFileSync, writeFileSync} from "node:fs";
import {canonical, printHash, sheetPrint} from "../../Public/sheet-patch.js";
import {decodeWorksheet} from "../../Public/worksheet-json.js";

const here = new URL("./", import.meta.url);
// `json`: a JSON szövege, ahogy a vezetéken megy (a két nyelv kódolója másképp írhatja: \/ és é is érvényes).
const canonicalCases = [
  {name: "rendezett kulcsok, hiányzó mező kimarad", json: '{"b":1,"a":"x","c":null}', canonical: '{"a":"x","b":1000}'},
  {name: "a számok ezredre kerekítve", json: '[0, 1, -1, 0.0004, 0.0005, -0.0005, -0.0006, 2214.9799739319637, 1e2, 1.5E-3, -0.0]', canonical: '[0,1000,-1000,0,1,0,-1,2214980,100000,2,0]'},
  {name: "egész és tört alak egyezik", json: '{"w":176.0,"h":80}', canonical: '{"h":80000,"w":176000}'},
  {name: "túl nagy szám", json: '[1e300, 9007199254740, 9007199254741]', canonical: '[x,9007199254740000,x]'},
  {name: "logikai és üres értékek", json: '{"t":true,"f":false,"e":{},"l":[],"s":""}', canonical: '{"e":{},"f":false,"l":[],"s":"","t":true}'},
  {name: "tömbben a null a helyén marad", json: '[1,null,{"a":null}]', canonical: '[1000,null,{}]'},
  {name: "feloldott szövegek", json: '{"a":"sor\\nvége\\t\\"idézet\\" \\\\ per\\/","b":"\\u00e9kezet \\u0151","c":"\\ud83d\\ude00 🙂"}', canonical: '{"a":"sor\nvége\t"idézet" \\ per/","b":"ékezet ő","c":"😀 🙂"}'},
  {name: "kulcsok sorrendje a tartalmuk szerint", json: '{"a b":1,"a":2,"a!":3,"ab":4,"Z":5,"é":6}', canonical: '{"Z":5000,"a":2000,"a b":1000,"a!":3000,"ab":4000,"é":6000}'},
  {name: "beágyazott szerkezet", json: '{"pos":{"y":32.25,"x":-64},"tags":["b","a"],"link":{"kind":"web","target":"a/b"}}', canonical: '{"link":{"kind":"web","target":"a/b"},"pos":{"x":-64000,"y":32250},"tags":["b","a"]}'},
  {name: "szóközök a JSON-ban", json: ' { "a" : [ 1 , 2 ] ,\n "b" : "x" } ', canonical: '{"a":[1000,2000],"b":"x"}'},
];
for (const item of canonicalCases) {
  const got = canonical(JSON.parse(item.json));
  if (got !== item.canonical) throw new Error(item.name + ": a JS kanonikus alakja eltér: " + got);
}
const hashes = [["", 2166136261], ["a", 3826002220], ["foobar", 3214735720]].map(([text, hash]) => {
  if (printHash(text) !== hash) throw new Error("FNV-1a eltér: " + JSON.stringify(text) + " → " + printHash(text));
  return {text, hash};
});
hashes.push({text: "ékezet ő 😀", hash: printHash("ékezet ő 😀")});

const sheets = [];
for (const item of JSON.parse(readFileSync(new URL("sheet-patch.json", here), "utf8"))) {
  for (const side of ["before", "after"]) {
    const print = sheetPrint(decodeWorksheet(structuredClone(item[side])));
    sheets.push({name: item.name + " / " + side, code: print.code, header: print.header, order: print.order,
      nodes: Object.fromEntries(print.nodes), edges: Object.fromEntries(print.edges)});
  }
}
writeFileSync(new URL("sheet-print.json", here), JSON.stringify({canonical: canonicalCases, hashes, sheets}, null, 1) + "\n");
console.log(`sheet-print.json: ${canonicalCases.length} kanonikus eset, ${hashes.length} kód, ${sheets.length} lap`);
