// Behúzás a forrás- és kódszerkesztőben (editor.js codeEditKey, text-editor.js): Tab és Shift + Tab.
// - Kijelölés nélkül a Tab a kurzorhoz szúr be egy behúzást (`unit`).
// - Több sorra kiterjedő kijelölésnél a Tab minden (nem üres) sort behúz, a Shift + Tab minden sor elejéről leveszi
//   (legfeljebb egy `unit`-nyi szóközt, vagy egy tabulátort); kijelölés nélkül a Shift + Tab a kurzor sorát húzza vissza.
// Eredmény: a cserélendő szakasz (`from`–`to`), az új szöveg (`insert`) és az új kijelölés (`selection`: [eleje, vége]);
// változás nélkül null.
export function indentLines(text, start, end, outdent = false, unit = "  ") {
  if (start > end) [start, end] = [end, start];
  const multiline = text.slice(start, end).includes("\n");
  if (!outdent && !multiline) return {from: start, to: end, insert: unit, selection: [start + unit.length, start + unit.length]};
  const lineStart = text.lastIndexOf("\n", start - 1) + 1;
  // A kijelölés a következő sor elején ér véget: az a sor nem tartozik bele.
  const last = end > start && text[end - 1] === "\n" ? end - 1 : end;
  const found = text.indexOf("\n", last), lineEnd = found < 0 ? text.length : found;
  const lines = text.slice(lineStart, lineEnd).split("\n");
  const deltas = lines.map(line => {
    if (!outdent) return line.length ? unit.length : 0;
    if (line.startsWith("\t")) return -1;
    let n = 0;
    while (n < unit.length && line[n] === " ") n++;
    return -n;
  });
  if (deltas.every(delta => delta === 0)) return null;
  const insert = lines.map((line, i) => deltas[i] >= 0 ? (deltas[i] ? unit : "") + line : line.slice(-deltas[i])).join("\n");
  const total = deltas.reduce((sum, delta) => sum + delta, 0);
  const first = Math.max(lineStart, start + deltas[0]);
  const selection = start === end ? [first, first] : [first, Math.max(first, end + total)];
  return {from: lineStart, to: lineEnd, insert, selection};
}
