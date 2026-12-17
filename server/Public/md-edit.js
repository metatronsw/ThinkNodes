// A .md doboz szerkesztésének szabályai a formázott nézetben (md-weave.js): mit tesz a forrással az Enter, a törlés, a gépelés és a
// kurzor léptetése, ha a Markdown jelei nem látszanak. DOM nélküli, tiszta szövegműveletek (Tests/Editor/md-edit.mjs).
//
// A jelek szerkesztés közben is rejtve maradnak (nem bukkannak elő és nem tolják el a sort); a forrást a „Nyers nézet” mutatja.
//
// `parts`: a nézet szövegdarabjai a forrás sorrendjében (editor.js wovenParts): {start, end, hidden, tag: a blokk neve, block: a
// blokk azonosítója, inline: a körülvevő kiemelések [{id, name}]}. Egy módosítás: {from, to, insert, caret} – a [from, to) rész cseréje.

const marker = /[ \t]*(?:>[ \t]?|(?:[-*+]|\d{1,9}[.)])[ \t]+(?:\[[ xX]\][ \t]+)?|#{1,6}[ \t]+)/y;
const rule = /^[ \t]*([-*_])(?:[ \t]*\1){2,}[ \t]*$/;
const fence = /^[ \t]*(`{3,}|~{3,})/;
const closedTags = new Set(["pre", "td", "th"]);

const lineStart = (text, at) => text.lastIndexOf("\n", at - 1) + 1;
const lineEnd = (text, at) => { const end = text.indexOf("\n", at); return end < 0 ? text.length : end; };
const sizeBefore = (text, at) => /[\uDC00-\uDFFF]/.test(text[at - 1] ?? "") && /[\uD800-\uDBFF]/.test(text[at - 2] ?? "") ? 2 : 1;
const sizeAfter = (text, at) => /[\uD800-\uDBFF]/.test(text[at] ?? "") && /[\uDC00-\uDFFF]/.test(text[at + 1] ?? "") ? 2 : 1;

/// A sor eleji blokkjelek (idézet, lista, címsor): a végük és az utolsó jel kezdete.
export function linePrefix(text, start) {
  const end = lineEnd(text, start);
  let at = start, last = start;
  for (;;) {
    marker.lastIndex = at;
    const found = marker.exec(text.slice(0, end));
    if (!found) return {end: at, last};
    last = at;
    at = marker.lastIndex;
  }
}

/// Kódblokk belsejében áll-e a sor (a fölötte álló kerítések szerint).
export function inFence(text, start) {
  let open = null;
  for (const line of text.slice(0, start).split("\n").slice(0, -1)) {
    const found = line.replace(/^[ \t]*(?:>[ \t]?)*/, "").match(fence)?.[1];
    if (!open) open = found ?? null;
    else if (found && found[0] === open[0] && found.length >= open.length && /^[ \t>]*[`~]+[ \t]*$/.test(line)) open = null;
  }
  return !!open;
}

/// Hová kell helyőrző a formázáshoz, hogy a most írt hely látsszon: az új, még üres bekezdés, listaelem, cella és a sor végi szóköz a
/// Markdownban eltűnne, a félig beírt jel (`-`, `---`, három visszaper) pedig átrendezné a lapot. `null`: nem kell.
export function placeholderAt(text, caret) {
  const start = lineStart(text, caret), end = lineEnd(text, caret), before = text.slice(start, caret), after = text.slice(caret, end);
  if (inFence(text, start)) return null;
  if (fence.test(text.slice(start, end))) return start + /^[ \t]*/.exec(text.slice(start, end))[0].length;
  if (!after.trim() && (!before || /[ \t]$/.test(before) || /^[ \t]*(?:[-*+=_]+|\d{1,9}[.)]|#{1,6}|>)$/.test(before))) return caret;
  if (/^[ \t]*\|/.test(text.slice(start, end)) && /\|[ \t]*$/.test(before) && /^[ \t]*\|/.test(after)) return caret;
  return null;
}

/// A hely darabja: a látszó, amelynek a végén vagy a belsejében áll; különben a rejtett.
export function partAt(parts, at) {
  let best = null, score = -1;
  for (const part of parts) {
    if (part.start > at) break;
    if (part.end < at) continue;
    const value = (part.hidden ? 0 : 4) + (part.start < at && part.end >= at ? part.hidden ? 0 : 2 : 1);
    if (value > score) { best = part; score = value; }
  }
  return best;
}
function visibleBefore(parts, at) {
  for (let index = parts.length - 1; index >= 0; index--) if (!parts[index].hidden && parts[index].start < at) return {at: Math.min(parts[index].end, at), part: parts[index]};
  return null;
}
function visibleAfter(parts, at, length) {
  for (const part of parts) if (!part.hidden && part.end > at && Math.max(part.start, at) < length) return {at: Math.max(part.start, at), part};
  return null;
}

/// Balra / jobbra nyíl: a következő látszó hely; blokk határán a szomszédos blokk vége, illetve eleje.
export function step(text, parts, at, right) {
  if (right) {
    const next = visibleAfter(parts, at, text.length);
    if (!next) return at;
    return text.slice(at, next.at).includes("\n") || (next.part.block !== partAt(parts, at)?.block && next.at > at) ? next.at : next.at + sizeAfter(text, next.at);
  }
  const previous = visibleBefore(parts, at);
  if (!previous) return at;
  return text.slice(previous.at, at).includes("\n") || (previous.part.block !== partAt(parts, at)?.block && previous.at < at) ? previous.at : previous.at - sizeBefore(text, previous.at);
}

// Két blokk összevonása: a látszó `left` és `right` közötti rejtett rész kivétele (a kiemelések jelei maradnak).
function join(text, parts, left, right) {
  const before = visibleBefore(parts, left + (left ? 0 : 1)), here = partAt(parts, right);
  if (before && closedTags.has(before.part.tag) && left > 0) return null;
  if (closedTags.has(here?.tag)) return null;
  const gap = text.slice(left, right), first = left + gap.indexOf("\n"), last = lineStart(text, right);
  const middle = text.slice(first + 1, last).split("\n").slice(0, -1);
  const line = middle.findLastIndex(item => item.replace(/^[ \t]*(?:>[ \t]?)*/, "").trim());
  if (line >= 0) {
    // Vízszintes vonal: az tűnik el; más rejtett sor (hivatkozás, megjegyzés, kerítés) marad.
    if (!rule.test(middle[line])) return null;
    const from = first + 1 + middle.slice(0, line).reduce((sum, item) => sum + item.length + 1, 0);
    return {from, to: from + middle[line].length + 1, insert: "", caret: right - middle[line].length - 1};
  }
  const from = left + text.slice(left, first).trimEnd().length, to = Math.min(right, Math.max(last, linePrefix(text, last).end));
  return {from, to, insert: "", caret: from};
}

/// Egy kijelölt rész törlése: a látszó betűk, a kiürülő kiemelések jelei és a teljesen kijelölt blokkhatárok tűnnek el.
export function remove(text, parts, start, end) {
  const visible = parts.filter(part => !part.hidden && part.start < Math.min(end, text.length) && part.end > start);
  if (!visible.length) {
    const left = visibleBefore(parts, start)?.at ?? 0;
    return text.slice(start, end).includes("\n") ? join(text, parts, Math.min(left, start), end) : null;
  }
  const all = parts.filter(part => !part.hidden && text.slice(part.start, part.end).trim());
  if (all.length && start <= all[0].start && end >= Math.min(all.at(-1).end, text.length)) return {from: 0, to: text.length, insert: "", caret: 0};
  // A sor eleji jel a kijelölés elején megmarad (a listaelem szövege cserélhető, a pontja nem tűnik el).
  const opening = parts.find(part => part.start <= start && part.end > start);
  if (opening?.hidden && linePrefix(text, lineStart(text, start)).end > start) start = visible[0].start;
  const tables = new Set(visible.filter(part => part.tag === "td" || part.tag === "th").map(part => part.block));
  const fences = parts.filter(part => part.hidden && part.start >= start && part.end <= end && text.slice(part.start, part.end).split("\n").some(line => fence.test(line))).length;
  const keepBlocks = tables.size > 1 || (tables.size && visible.some(part => part.tag !== "td" && part.tag !== "th")) || fences % 2 === 1;
  // Kiemelés: a jelei akkor tűnnek el, ha minden látszó betűje törlődik.
  const emptied = new Set(), elements = new Map();
  for (const part of parts) for (const {id} of part.inline) (elements.get(id) ?? elements.set(id, []).get(id)).push(part);
  for (const [id, list] of elements) if (list.filter(part => !part.hidden).every(part => part.start >= start && part.end <= end)) emptied.add(id);
  let link = null;
  const gone = [];
  for (const part of parts) {
    if (!part.hidden) {
      link = part.inline.find(({name}) => name === "a")?.id ?? null;
      const from = Math.max(part.start, start), to = Math.min(part.end, end);
      if (from < to) gone.push([from, to]);
      continue;
    }
    const piece = text.slice(part.start, part.end);
    if (part.inline.length) { if (emptied.has(part.inline.at(-1).id)) gone.push([part.start, part.end]); continue; }
    if (piece[0] === "]" && link != null) { if (emptied.has(link)) gone.push([part.start, part.end]); continue; }
    if (piece === "\\") { if (part.end >= start && part.end < end) gone.push([part.start, part.end]); continue; }
    if (!keepBlocks && part.start >= start && part.end <= end) gone.push([part.start, part.end]);
  }
  if (!gone.length) return null;
  const from = gone[0][0], to = Math.min(gone.at(-1)[1], text.length);
  let insert = "", at = from, caret = from;
  for (const [low, high] of gone) {
    insert += text.slice(at, low);
    if (low <= start) caret = from + insert.length;
    at = high;
  }
  return {from, to, insert, caret};
}

/// Backspace: a blokk elején a jelét (pont, szám, `#`, `>`) veszi el, jel nélkül az előző blokkhoz fűz; egyébként az előző látszó betűt törli.
export function backspace(text, parts, at) {
  const start = lineStart(text, at), prefix = linePrefix(text, start), here = partAt(parts, at);
  const literal = parts.some(part => !part.hidden && part.start < at && part.end >= at);
  if (!literal && prefix.end > start && prefix.end === at && here?.tag !== "pre") {
    const outer = text.slice(start, prefix.last), above = start > 0 && text.slice(lineStart(text, start - 1), start - 1).replace(/^[ \t]*(?:>[ \t]?)*/, "").trim();
    const insert = (above ? outer.trimEnd() + "\n" : "") + outer;
    return {from: start, to: at, insert, caret: start + insert.length};
  }
  const previous = visibleBefore(parts, at), left = previous?.at ?? 0;
  if (text.slice(left, at).includes("\n")) {
    if (here?.tag === "pre") {
      // Üres kódblokk: az egész eltűnik.
      const block = parts.filter(part => part.block === here.block);
      if (block.some(part => !part.hidden && text.slice(part.start, part.end).trim())) return null;
      const from = block[0].start, to = Math.min(text.length, block.at(-1).end);
      return {from, to, insert: "\n", caret: from};
    }
    return join(text, parts, left, at);
  }
  if (!previous || (previous.part.block !== here?.block && left < at)) return null;
  const change = remove(text, parts, left - sizeBefore(text, left), left);
  return change && left < at && change.to <= left ? {...change, caret: at - (change.to - change.from) + change.insert.length} : change;
}

/// Delete: a következő látszó betű; a blokk végén a következő blokk idefűzése.
export function deleteForward(text, parts, at) {
  const next = visibleAfter(parts, at, text.length);
  if (!next) return null;
  if (text.slice(at, next.at).includes("\n")) {
    if (closedTags.has(next.part.tag)) return null;
    const change = join(text, parts, at, next.at);
    return change && {...change, caret: Math.min(at, change.from)};
  }
  if (next.at > at && next.part.block !== partAt(parts, at)?.block) return null;
  const change = remove(text, parts, next.at, next.at + sizeAfter(text, next.at));
  return change && {...change, caret: Math.min(at, change.from + change.insert.length)};
}

/// Beírt szöveg helye: szóköz a kiemelés belső szélén a jelen kívülre kerül (belül a Markdown már nem venné kiemelésnek).
export function insertionPoint(text, parts, at, data) {
  if (!/^[ \t]/.test(data)) return at;
  const here = parts.find(part => !part.hidden && part.start < at && part.end >= at);
  if (here?.end === at) {
    let out = at;
    for (const part of parts) if (part.start === out && part.hidden && part.inline.length && here.inline.some(({id}) => id === part.inline.at(-1).id)) out = part.end;
    if (out > at) return out;
  }
  const next = parts.find(part => !part.hidden && part.start === at);
  if (next && !here) {
    let out = at;
    for (const part of [...parts].reverse()) if (part.end === out && part.hidden && part.inline.length && next.inline.some(({id}) => id === part.inline.at(-1).id)) out = part.start;
    return out;
  }
  return at;
}

const cells = row => row.replace(/\\\|/g, "").split("|").length - 2;
const emptyRow = count => "|" + "  |".repeat(Math.max(1, count));

/// Enter: új bekezdés; listában és idézetben új elem (üres elemen a lista vége), táblázatban új sor, kódban sortörés. `soft`: Shift +
/// Enter, sortörés a bekezdésen belül. `null`: nincs teendő (a hely már üres bekezdés).
export function enter(text, parts, at, soft = false) {
  const here = partAt(parts, at), start = lineStart(text, at), end = lineEnd(text, at), line = text.slice(start, end);
  const place = (from, to, insert, caret = from + insert.length) => ({from, to, insert, caret});
  const opened = /^([ \t]*)(`{3,}|~{3,})[^`]*$/.exec(line), inside = inFence(text, start);
  // Kódblokk nyitó kerítése: ha nincs párja, a záró is elkészül.
  if (opened && !inside && text.slice(end).split("\n").filter(item => fence.test(item)).length % 2 === 0) return place(end, end, "\n" + opened[1] + "\n" + opened[1] + opened[2], end + 1 + opened[1].length);
  if (here?.tag === "pre" || inside) {
    const closing = /^\n[ \t]*(`{3,}|~{3,})[ \t]*(?=\n|$)/.exec(text.slice(end));
    // Üres utolsó sor: kilépés a kódblokkból.
    if (!soft && !line.trim() && closing && start > 0 && !fence.test(text.slice(lineStart(text, start - 1), start - 1))) return place(start - 1, end + closing[0].length, closing[0] + "\n\n");
    const indent = line.trim() ? /^[ \t]*/.exec(text.slice(start, at))[0] : "";
    return place(at, at, "\n" + indent);
  }
  if (/^[ \t]*\|.*\|[ \t]*$/.test(line)) {
    const count = cells(line);
    if (here?.tag !== "td" && here?.tag !== "th") return count > 0 ? place(end, end, "\n|" + " --- |".repeat(count) + "\n" + emptyRow(count), end + ("\n|" + " --- |".repeat(count) + "\n| ").length) : place(at, at, "\n\n");
    if (!line.replace(/[|\s]/g, "") && !/^\n[ \t]*\|/.test(text.slice(end))) return place(start, end, "\n");
    const below = /^\n[ \t]*\|?[ \t:|-]*-[ \t:|-]*(?=\n|$)/.exec(text.slice(end)), row = here.tag === "th" && below ? end + below[0].length : end;
    return place(row, row, "\n" + emptyRow(count), row + 3);
  }
  if (here?.tag === "td" || here?.tag === "th") return null;
  const prefix = linePrefix(text, start), outer = text.slice(start, prefix.last), own = text.slice(prefix.last, prefix.end);
  const content = text.slice(prefix.end, end);
  if (soft) return content.trim() || start ? place(at, at, "  \n" + " ".repeat(/^[ \t]*(?:[-*+]|\d)/.test(own) ? prefix.end - start : 0)) : null;
  const list = /^([ \t]*)([-*+]|\d{1,9}[.)])([ \t]+)(\[[ xX]\][ \t]+)?$/.exec(own), quote = /^[ \t]*>[ \t]?$/.test(own);
  if ((list || quote) && at >= prefix.end) {
    if (!content.trim()) {
      // Üres elem: beágyazott listában egy szinttel kijjebb, különben a lista vége.
      if (list && list[1].length) {
        for (let above = start; above > 0;) {
          above = lineStart(text, above - 1);
          const parent = linePrefix(text, above), item = /^([ \t]*)([-*+]|\d{1,9}[.)])([ \t]+)/.exec(text.slice(parent.last, parent.end));
          if (item && item[1].length < list[1].length) return place(start, end, outer + item[1] + following(item[2]) + item[3]);
        }
      }
      const above = start > 0 ? text.slice(lineStart(text, start - 1), start - 1) : "";
      if (quote && above.trim() === ">") return place(lineStart(text, start - 1), end, "\n");
      return place(start, end, (start > 0 && above.trim() ? outer.trimEnd() + "\n" : "") + outer);
    }
    const rest = /^[ \t]*/.exec(text.slice(at, end))[0].length, kept = text.slice(prefix.end, at).trimEnd().length + prefix.end;
    if (quote) return split(text, parts, kept, at + rest, "\n" + outer + ">\n" + outer + "> ");
    return split(text, parts, kept, at + rest, "\n" + outer + list[1] + following(list[2]) + list[3] + (list[4] ? "[ ] " : ""));
  }
  if (!line.trim()) return null;
  // A bekezdés elején: üres bekezdés fölé.
  if (at <= prefix.end) return place(start, start, "\n\n", start);
  const rest = /^[ \t]*/.exec(text.slice(at, end))[0].length, kept = start + text.slice(start, at).trimEnd().length;
  return split(text, parts, kept, at + rest, "\n\n");
}
const following = mark => /^\d/.test(mark) ? Number.parseInt(mark) + 1 + mark.at(-1) : mark;

// Kettévágás: a kettévágott kiemelés az első részben lezárul, a másodikban újranyílik; hivatkozás közepén a hivatkozás után.
function split(text, parts, from, to, insert) {
  const here = parts.find(part => !part.hidden && part.start < from && part.end >= from);
  let close = "", open = "", tail = from;
  for (const {id, name} of [...(here?.inline ?? [])].reverse()) {
    const own = parts.filter(part => part.inline.some(item => item.id === id)), marks = own.filter(part => part.hidden && part.inline.at(-1).id === id);
    const inner = own.filter(part => !part.hidden).at(-1)?.end ?? from;
    if (marks.length < 2 || name === "a") { if (name === "a") tail = Math.max(tail, own.at(-1).end + (/^\](?:\([^)\n]*\)|\[[^\]\n]*\])?/.exec(text.slice(own.at(-1).end))?.[0].length ?? 0)); continue; }
    // A kiemelés végén a jel után törik.
    if (to >= inner) { tail = Math.max(tail, marks.at(-1).end); continue; }
    close += text.slice(marks.at(-1).start, marks.at(-1).end);
    open = text.slice(marks[0].start, marks[0].end) + open;
  }
  if (tail > from) return {from: tail, to: Math.max(tail, to), insert, caret: tail + insert.length};
  return {from, to, insert: close + insert + open, caret: from + close.length + insert.length + open.length};
}
