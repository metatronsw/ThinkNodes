// Hibatűrő ellenőrzés a JS-tesztekhez: a node:assert/strict minden függvénye, de a sikertelen ellenőrzés nem állítja le
// a tesztet, hanem feljegyződik (fájl:sor és üzenet), és a teszt fut tovább. A végén a feljegyzett hibák összesítése
// kiíródik, és a folyamat kilépési kódja 1. A `step(név, fn)` egy szakaszt futtat: ha benne kivétel keletkezik (pl. egy
// elem nem található, TypeError), a szakasz hátralévő része kimarad, de a következő szakasz lefut; a sosem teljesülő
// ígéret időtúllépésként jegyződik fel. STEP_LOG=1: a szakaszok neve induláskor kiíródik (hibakereséshez).
import strict from "node:assert/strict";
import {basename} from "node:path";
import {inspect} from "node:util";
// A tesztek a globális setTimeout-ot gyorsíthatják (gestures.mjs); az időkorlát a valódi órát használja.
import {setTimeout as realTimeout, clearTimeout as clearRealTimeout} from "node:timers";

const failures = [];
let current = null, steps = 0;

function location(error) {
  const lines = String(error?.stack ?? "").split("\n").slice(1);
  const own = lines.find(line => /Tests\/Editor\/[^/]+\.mjs/.test(line) && !line.includes("soft-assert.mjs"));
  const match = own?.match(/([^/\s(]+\.mjs):(\d+)/);
  return match ? match[1] + ":" + match[2] : "";
}

function record(error, section = current) {
  const where = location(error);
  let message = String(error?.message ?? error).split("\n")[0];
  // Az ellenőrzés kapott és várt értéke röviden (a hosszú, többsoros különbség helyett).
  if (error instanceof strict.AssertionError && error.operator !== "==" && (error.actual !== undefined || error.expected !== undefined)) {
    const brief = value => inspect(value, {depth: 2, breakLength: Infinity, maxArrayLength: 8, maxStringLength: 80}).slice(0, 160);
    message += " (kapott: " + brief(error.actual) + ", várt: " + brief(error.expected) + ")";
  }
  failures.push({section, where, message});
  console.error("✘ " + [section && "[" + section + "]", where, message].filter(Boolean).join(" "));
}

const guarded = fn => (...args) => {
  try {
    const result = fn(...args);
    return result && typeof result.then === "function" ? result.catch(error => record(error)) : result;
  } catch (error) {
    record(error);
  }
};

// A hamis DOM elemei (tag + children + parent) egymásra hivatkoznak: a node:assert hibaüzenete a teljes fát próbálná
// kiírni, ami percekig tart és elfogyasztja a memóriát. Ilyen értéknél az összehasonlítás itt történik, rövid üzenettel.
const isElement = value => value && typeof value === "object" && "tag" in value && Array.isArray(value.children);
const describe = value => isElement(value) ? "<" + value.tag + (value.props?.["aria-label"] ? " " + JSON.stringify(value.props["aria-label"]) : "") + ">"
  : typeof value === "string" ? JSON.stringify(value) : String(value);
const identity = (same, verb) => (actual, expected, message) => {
  if (!isElement(actual) && !isElement(expected)) return strict[verb](actual, expected, message);
  if (Object.is(actual, expected) === same) return;
  throw new strict.AssertionError({message: message ?? describe(actual) + (same ? " !== " : " === ") + describe(expected),
    actual: describe(actual), expected: describe(expected), operator: verb});
};
const shortcuts = {equal: identity(true, "equal"), strictEqual: identity(true, "strictEqual"),
  notEqual: identity(false, "notEqual"), notStrictEqual: identity(false, "notStrictEqual")};

export const assert = new Proxy(guarded(strict), {
  get(_, key) {
    const value = shortcuts[key] ?? strict[key];
    return typeof value === "function" ? guarded(shortcuts[key] ?? value.bind(strict)) : value;
  },
});

/// Egy szakasz: a benne keletkező kivétel feljegyződik, a futás a következő szakasszal folytatódik.
/// `limit`: legfeljebb ennyi ideig (valódi ms) futhat; ha egy ígéret sosem teljesül, időtúllépésként jegyződik fel.
export async function step(name, fn, limit = 20_000) {
  const previous = current;
  current = name;
  steps++;
  if (process.env.STEP_LOG) console.error("▶ " + name);
  let timer;
  try {
    const timeout = new Promise((_, reject) => { timer = realTimeout(() => reject(Error("időtúllépés (" + limit / 1000 + " s)")), limit); });
    await Promise.race([fn(), timeout]);
  } catch (error) {
    record(error, name);
  } finally {
    clearRealTimeout(timer);
    current = previous;
  }
}

export const failureCount = () => failures.length;
export const stepCount = () => steps;

/// Sikerüzenet: csak akkor íródik ki, ha eddig egy ellenőrzés sem bukott el.
export function passed(message) {
  if (!failures.length) console.log(message);
}

process.on("exit", code => {
  // Befejezetlen szakasz (pl. teljesületlen ígéret a legfelső szinten): ez is hiba.
  if (current) record(Error("a szakasz nem fejeződött be (kilépési kód " + code + ")"), current);
  if (!failures.length) return;
  const file = basename(process.argv[1] ?? "teszt");
  console.error(`\n${file}: ${failures.length} sikertelen ellenőrzés`);
  process.exitCode = 1;
});
