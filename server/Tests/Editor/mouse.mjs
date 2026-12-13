// Megosztott egérmutató (Public/mouse.js): ha az egér áll, de a nézet változik (pásztázás, nagyítás, a kijelöléskor
// nyíló panel miatt átméreteződő vászon), a mutató új munkalappontja is elmegy. Korábban csak a következő egérmozdulat
// javította, addig a többieknél a mutató valótlan helyen állt.
import {assert, passed} from "./soft-assert.mjs";

const element = () => ({setAttribute() {}, append() {}, remove() {}, replaceChildren() {}, querySelector: () => null,
  addEventListener() {}, insertBefore() {}, closest: () => null, contains: () => true, classList: {contains: () => false}});
globalThis.document = {hidden: false, hasFocus: () => true, createElementNS: element, createElement: element, addEventListener() {}};
globalThis.window = {addEventListener() {}};
globalThis.localStorage = {getItem: () => null, setItem() {}};
globalThis.requestAnimationFrame = () => 0;
// Csak nagyítás és eltolás (a mutató ennyit használ): a, d lépték; e, f eltolás.
globalThis.DOMMatrix = class {
  constructor([a, b, c, d, e, f]) { Object.assign(this, {a, b, c, d, e, f}); }
  inverse() { return new DOMMatrix([1 / this.a, 0, 0, 1 / this.d, -this.e / this.a, -this.f / this.d]); }
};
globalThis.DOMPoint = class {
  constructor(x, y) { this.x = x; this.y = y; }
  matrixTransform(m) { return {x: m.a * this.x + m.e, y: m.d * this.y + m.f}; }
};
const {sharedMouse} = await import("../../Public/mouse.js");

const sent = [], marks = [];
let view = {k: 1, x: 0, y: 0};
// Munkalap → képernyő: nagyítás és eltolás (a szerkesztő worldScreenMatrix-a helyett).
const matrix = () => new DOMMatrix([view.k, 0, 0, view.k, view.x, view.y]);
const mouse = sharedMouse((point, anchor, marquee) => { sent.push(point); marks.push(marquee ?? null); }, {pace: 5});
mouse.bind(element(), element(), null, null, matrix);
const wait = () => new Promise(resolve => setTimeout(resolve, 20));

mouse.track(100, 50);
await wait();
assert.deepEqual(sent.at(-1), {x: 100, y: 50}, "a mozdulat pontja megy");
const count = sent.length;
mouse.retrack();
await wait();
assert.equal(sent.length, count, "változatlan nézetnél nem megy újra");

view = {k: 1, x: -40, y: 0};
mouse.retrack();
await wait();
assert.deepEqual(sent.at(-1), {x: 140, y: 50}, "pásztázás után az álló egér új pontja megy");

view = {k: 2, x: -40, y: 0};
mouse.track(100, 50);
mouse.retrack();
await wait();
assert.deepEqual(sent.at(-1), {x: 70, y: 25}, "a pont a küldés pillanatának nézetéből számolódik");

mouse.anchor({x: 1, y: 1}, {follow: "box"});
const anchored = sent.length;
view = {k: 1, x: 0, y: 0};
mouse.retrack();
await wait();
assert.equal(sent.length, anchored, "húzás közben (horgonnyal) a nézetváltás nem küld");
mouse.release();
assert.deepEqual(sent.at(-1), {x: 100, y: 50}, "elengedéskor a mostani pont megy");

// Kijelölő téglalap: a kezdőpontja a mutatókerettel megy (nem külön keret); a vége (álló egérnél is) azonnal elmegy.
mouse.track(100, 50);
mouse.mark({x: 10, y: 20});
await wait();
assert.deepEqual(marks.at(-1), [10, 20], "a téglalap kezdőpontja a mutatóval megy");
const framed = sent.length;
mouse.track(120, 60);
await wait();
assert.equal(sent.length, framed + 1, "egy mozdulat egy keret: mutató és téglalap együtt");
assert.deepEqual([sent.at(-1), marks.at(-1)], [{x: 120, y: 60}, [10, 20]]);
mouse.mark({x: 10, y: 20}, true);
await wait();
assert.deepEqual(marks.at(-1), [10, 20, 1], "érintő mód");
mouse.mark(null);
await wait();
assert.equal(marks.at(-1), null, "a téglalap vége álló egérnél is elmegy");

// Fogadás: a téglalap a küldő színével rajzolódik a kezdőpont és a mutató között.
const drawn = [];
const host = {addPainter(painter) { host.painter = painter; }, invalidate() {}};
const viewer = sharedMouse(() => {}, {pace: 5});
viewer.paintOn(host);
viewer.receive({cursor: "abc123", color: "#d63636", point: {x: 50, y: 40}, marquee: [10, 20]});
const context = new Proxy({}, {get: (target, key) => key in target ? target[key] : (...args) => drawn.push([key, ...args]),
  set: (target, key, value) => { target[key] = value; if (key === "fillStyle" || key === "strokeStyle") drawn.push([key, value]); return true; }});
host.painter.paint(context, {matrix: new DOMMatrix([1, 0, 0, 1, 0, 0]), ratio: 1, left: 0, top: 0});
assert.ok(drawn.some(([op, ...args]) => op === "strokeRect" && args.join() === "10,20,40,20"), "a téglalap a kezdőpont és a mutató között");
assert.ok(drawn.some(([op, value]) => op === "strokeStyle" && value === "#d63636"), "a küldő színével");
drawn.length = 0;
viewer.receive({cursor: "abc123", point: {x: 50, y: 40}});
host.painter.paint(context, {matrix: new DOMMatrix([1, 0, 0, 1, 0, 0]), ratio: 1, left: 0, top: 0});
assert.ok(!drawn.some(([op]) => op === "strokeRect"), "a téglalap nélküli keret után eltűnik");

mouse.stop();
assert.equal(sent.at(-1), null, "a vászon elhagyásakor a mutató eltűnik");
const after = sent.length;
view = {k: 1, x: 10, y: 0};
mouse.retrack();
await wait();
assert.equal(sent.length, after, "a vásznon kívül a nézetváltás nem hozza vissza a mutatót");
passed("mouse.mjs: rendben");
