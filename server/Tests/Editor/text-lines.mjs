// Szöveg helyett vonalak (Public/text-lines.js): soronként egy sáv, a szöveg helyén és a dobozon belül.
// Futtatás a server/ mappából, Node 22+.
import {assert, passed} from "./soft-assert.mjs";
const {labelLayout, sourceLabelLayout} = await import("../../Public/geometry.js?v=78");
const {textLinesPath} = await import("../../Public/text-lines.js?v=1");

const bars = path => [...path.matchAll(/M(-?[\d.]+) (-?[\d.]+)h([\d.]+)v([\d.]+)h-[\d.]+z/g)].map(m => m.slice(1).map(Number));
const node = extra => ({id: "a", type: "box", shape: "rectangle", position: {x: 0, y: 0}, width: 300, height: 200, fontSize: 14, text: "", ...extra});
const block = (text, format = {}) => ({text, runs: [{text}], ...format});
const long = "Egy hosszabb bekezdés, amely több sorba tördelődik a doboz szélességében, hogy több sáv legyen.";

for (const alignment of ["left", "center", "right"]) for (const verticalAlignment of ["top", "center", "bottom"]) {
  const box = node({text: long, alignment, verticalAlignment}), layout = labelLayout(box, [block(long)]);
  const drawn = bars(textLinesPath(layout.lines));
  assert.ok(layout.lines.length > 1, "több sor");
  assert.equal(drawn.length, layout.lines.length, "ahány sor, annyi sáv (" + alignment + ")");
  for (const [x, y, w, h] of drawn) {
    assert.ok(w > 0 && x >= -150.1 && x + w <= 150.1, "vízszintesen a dobozon belül: " + [alignment, x, w]);
    assert.ok(y >= -100.1 && y + h <= 100.1, "függőlegesen a dobozon belül: " + [verticalAlignment, y, h]);
  }
  for (let i = 1; i < drawn.length; i++) assert.ok(drawn[i][1] > drawn[i - 1][1] + drawn[i - 1][3], "a sávok nem érnek össze");
}
const source = sourceLabelLayout(node({text: "# Cím\n\n  behúzott sor"}), "# Cím\n\n  behúzott sor");
const rows = bars(textLinesPath(source.lines));
assert.equal(rows.length, 2, "az üres sornak nincs sávja");
assert.ok(rows[1][0] > rows[0][0], "a behúzott sor sávja beljebb kezdődik");
assert.equal(textLinesPath([]), "");
assert.equal(textLinesPath(undefined), "");
passed("text-lines");
