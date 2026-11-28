// Rajzeszközök (Public/laser.js): egy küldő sok, soha be nem fejezett vonással sem tölti fel a többiek vonáslistáját
// (küldőnként legfeljebb 64 vonás; CODEX F1), és a lezárt vonás, a kilépő küldő rajza eltűnik.
import {assert, passed} from "./soft-assert.mjs";

globalThis.requestAnimationFrame = () => 0;
const {sharedLaser} = await import("../../Public/laser.js");
const laser = sharedLaser(() => {}, "#365bd6");

for (let stroke = 0; stroke < 500; stroke++) laser.receive({laser: "rossz", stroke, kind: "marker", points: []});
assert.equal(laser.strokeCount(), 64, "küldőnként legfeljebb 64 vonás");
for (let stroke = 0; stroke < 10; stroke++) laser.receive({laser: "masik", stroke, kind: "marker", points: [stroke, stroke]});
assert.equal(laser.strokeCount(), 74, "a másik küldő vonásai megmaradnak");
for (let stroke = 0; stroke < 100; stroke++) laser.receive({laser: "lezer", stroke, points: [stroke, 0, stroke + 1, 1]});
assert.equal(laser.strokeCount(), 138, "a lézer is küldőnként korlátos");
laser.receive(null);
assert.equal(laser.strokeCount(), 0, "kapcsolatvesztéskor a többiek rajza eltűnik");
passed("laser.mjs: rendben");
