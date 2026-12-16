// A helyi menü háttere a gombsorok körvonala (Public/menu-shape.js). Futtatás a server/ mappából.
import {assert, passed} from "./soft-assert.mjs";
const {rowsOutline} = await import("../../Public/menu-shape.js");
const row = (left, top, right) => ({left, top, right, bottom: top + 32});
const plain = {padding: 5, radius: 0};
assert.equal(rowsOutline([]), "");
assert.equal(rowsOutline([row(5, 5, 105)], plain), "M110 0L110 42L0 42L0 0Z", "egy sor: téglalap");
assert.equal(rowsOutline([row(5, 5, 105), row(5, 41, 105)], plain), "M110 0L110 78L0 78L0 0Z", "egyforma sorok: nincs lépcső");
assert.equal(rowsOutline([row(5, 5, 105), row(5, 41, 55)], plain), "M110 0L110 42L60 42L60 78L0 78L0 0Z", "rövidebb alsó sor: a széles sor aljánál lép be");
assert.equal(rowsOutline([row(5, 5, 55), row(5, 41, 105)], plain), "M60 0L60 36L110 36L110 78L0 78L0 0Z", "szélesebb alsó sor: a széles sor tetejénél lép ki");
assert.equal(rowsOutline([row(5, 41, 105), row(55, 5, 105)], plain), "M110 0L110 78L0 78L0 36L50 36L50 0Z", "jobbra zárt sorok, fordított sorrendben");
const round = rowsOutline([row(5, 5, 105), row(5, 41, 55)], {padding: 5, radius: 8});
assert.equal((round.match(/0 0 1 /g) ?? []).length, 5, "öt külső sarok");
assert.equal((round.match(/0 0 0 /g) ?? []).length, 1, "egy belső sarok");
assert.ok(!/NaN|Infinity/.test(round));
assert.match(rowsOutline([row(5, 5, 105), row(5, 41, 101)], {padding: 5, radius: 8}), /A2 2 /, "kis lépcsőnél kisebb ív");
passed("menu-shape.mjs");
