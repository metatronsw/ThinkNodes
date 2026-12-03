// A homokozó-próba értékelése (chrome-web-sandbox.mjs; a Safari-párja a safari-web-sandbox.py-ban ugyanezt nézi).
export function verdict(result) {
  const p = result?.probe, failures = [];
  const check = (name, ok, detail) => { console.log((ok ? "  ✔ " : "  ✘ ") + name + (detail === undefined ? "" : " – " + JSON.stringify(detail))); if (!ok) failures.push(name); };
  check("a próbaoldal jelentkezett", !!p);
  if (p) {
    check("átlátszatlan origin", p.origin === "null", p.origin);
    check("a szerkesztő DOM-ja, sütije, tára nem érhető el", p.parent === "tiltva" && p.cookie === "tiltva" && p.storage === "tiltva", [p.parent, p.cookie, p.storage]);
    check("külső betű, kép, fetch tiltva", p.fonts === 0 && p.image === 0 && p.fetch === "tiltva", [p.fonts, p.image, p.fetch]);
    check("a szabálysértés jelezve", p.violations > 0, p.violations);
  }
  for (const n of result?.navigation ?? []) {
    const own = /^https?:/.test(n.href);
    check("saját lapra lépve nincs saját origin: " + n.target, !own, n.href);
  }
  console.log(failures.length ? "\nHIBA: " + failures.join("; ") : "\nRendben.");
  return !failures.length;
}
