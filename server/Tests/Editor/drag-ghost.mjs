// Lassú csoportos húzás egyszerűsítése (Public/drag-ghost.js): mikor lassú a húzás, és mekkora rész rajzolódik ki.
import assert from "node:assert/strict";
import {dragPace, ghostFrame} from "../../Public/drag-ghost.js";

const run = (times, options) => { const slow = dragPace(options); return times.map(time => slow(time)); };
assert.equal(run([300, 200, 17, 17, 17, 17, 17, 17]).includes(true), false, "az indulás egyszeri akadása nem számít");
assert.deepEqual(run([300, 200, 60, 60, 60, 60, 60]).indexOf(true), 6, "öt lassú képkocka után vált");
assert.equal(run([20, 20, 17, 90, 17, 17, 17, 17, 17]).includes(true), false, "egyetlen kiugró képkocka nem elég");
assert.equal(run([20, 20, 2000, 2000, 2000, 2000, 2000]).includes(true), false, "a háttérbe tett lap szünete nem számít");
assert.equal(run([20, 20, 33, 33, 33, 33, 33, 33]).includes(true), false, "30 képkocka/mp még elfogadható");

assert.deepEqual(ghostFrame([10, 20, 110, 70], [0, 0, 1000, 800], 2), {left: 10, top: 20, ratio: 2, width: 200, height: 100});
const wide = ghostFrame([-50000, -50000, 50000, 50000], [0, 0, 1000, 800], 1);
assert.deepEqual([wide.left, wide.top, wide.width, wide.height], [-1000, -800, 3000, 2400], "legfeljebb egy képernyőnyi ráhagyás");
assert.equal(ghostFrame([0, 0, 20000, 100], [0, 0, 20000, 10000], 1).width, 4096, "a vászon mérete korlátos");
assert.equal(ghostFrame([5000, 0, 5100, 10], [0, 0, 1000, 800], 1), null, "a láthatótól messze lévő csoportból nincs mit rajzolni");
console.log("drag-ghost: rendben");
