// A .md fájl szerkesztése a formázott nézetben: a szerver GitHub-nézete (Rendering.swift githubMarkdownHTML) a forrás
// szövegével összeszőve. Minden, ami a forrásban áll, de a nézetben nem látszik (`#`, `**`, `- `, címek, üres sorok), a helyén,
// rejtett `<span class="mk">` elembe kerül: az elem `textContent`-je pontosan a forrás, a látvány pedig ugyanaz a HTML, mint
// megjelenítéskor – szerkesztésbe lépve egyetlen képpont sem mozdul. A szerkesztés szabályai: md-edit.js.
// DOM nélküli, tiszta szövegművelet (Tests/Editor/md-edit.mjs).
//
// Osztályok: `mk` jel a soron belül; `mk hang` a blokk jele (`- `, `1. `, `> `: a behúzásban lóg); `mk nl` a blokkot záró
// sortörés; `mk ln` önálló, nem látszó sor (`blank`: üres); `md-gen`: a nézet olyan szövege, amely a forrásban nem áll
// (lábjegyzetszám, karakterhivatkozás: CSS rajzolja, nem része a szövegnek); `md-sp`: több egymást követő vagy sor végi szóköz;
// `md-here`: a most megkezdett, még üres blokk sora (a kurzor helye).
const blockTags = new Set(["p", "h1", "h2", "h3", "h4", "h5", "h6", "ul", "ol", "li", "blockquote", "pre", "table", "thead", "tbody", "tr", "th", "td", "hr",
  "section", "div", "dl", "dt", "dd"]);
const voidTags = new Set(["br", "hr", "img", "input"]);
const entities = {amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: " "};
const decode = text => text.replace(/&(?:#x([0-9a-f]+)|#(\d+)|(\w+));/gi, (whole, hex, decimal, name) =>
  hex ? String.fromCodePoint(parseInt(hex, 16)) : decimal ? String.fromCodePoint(Number(decimal)) : entities[name] ?? whole);
const encode = text => text.replace(/[&<>"]/g, character => ({"&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;"})[character]);
// A blokk jelei a sor elején: idézet, listajel (feladatlista négyzetével), címsor.
const blockPrefix = /^(?:[ \t]*(?:>[ \t]?|(?:[-*+]|\d{1,9}[.)])(?:[ \t]+(?:\[[ xX]\](?=[ \t]))?|$)|#{1,6}[ \t]+))+/;

function tokenize(html) {
  const tokens = [];
  for (const [raw] of html.matchAll(/<!--[\s\S]*?-->|<[^>]*>|[^<]+/g)) {
    if (raw.startsWith("<!--")) continue;
    if (raw[0] !== "<") { tokens.push({text: decode(raw)}); continue; }
    const [, closing, name] = raw.match(/^<(\/?)([\w-]+)/) ?? [];
    if (!name) continue;
    const place = raw.match(/ data-sourcepos="(\d+):\d+-(\d+):\d+"/);
    tokens.push({name: name.toLowerCase(), closing: !!closing, empty: voidTags.has(name.toLowerCase()), block: blockTags.has(name.toLowerCase()),
      raw: raw.replace(/ data-sourcepos="[^"]*"/, ""), place: place && [Number(place[1]) - 1, Number(place[2]) - 1]});
  }
  return tokens;
}

/// Eredmény: {chunks: a legfelső szintű elemek HTML-je, starts: az első karakterük helye}; null, ha a nézet nem illeszthető a
/// forráshoz. A szöveg végén egy jelző sortörés áll (editor.js renderCodeEdit).
export function weave(source, html) {
  const text = source + "\n", tokens = tokenize(html), lines = [0];
  for (let at = source.indexOf("\n"); at >= 0; at = source.indexOf("\n", at + 1)) lines.push(at + 1);
  const lineStart = line => lines[Math.min(line, lines.length - 1)], lineEnd = line => line + 1 < lines.length ? lines[line + 1] : text.length;
  const out = [], tops = [], stack = [];
  const slot = () => out.push("") - 1;
  // `done`: eddig került ki a forrás; `seek`: innen keressük a következő szöveget. `last`: az utolsó kiírt szöveg helye
  // ({slot, depth, end: a blokkja vége, block}); `front`: az utoljára nyitott blokk eleje.
  let done = 0, seek = 0, last = null, front = null, closed = false;
  const mark = (at, kind, piece) => { if (piece) out[at] += '<span class="mk' + kind + '">' + encode(piece) + "</span>"; };
  const around = () => { for (let i = stack.length - 1; i >= 0; i--) if (stack[i].place) return stack[i]; return null; };
  const holder = () => { for (let i = stack.length - 1; i >= 0; i--) if (stack[i].block) return stack[i].name; return ""; };
  const inside = name => stack.some(entry => entry.name === name);

  // A forrás [done, to) része a nézetben nem látszik; `here`: a következő szöveg előtti hely (null: a végén).
  function hide(to, here) {
    if (to <= done) return;
    const gap = text.slice(done, to), from = done;
    done = to;
    const fall = here ?? last?.slot ?? slot(), first = gap.indexOf("\n");
    const opening = (piece, at) => {
      const prefix = front ? piece.match(blockPrefix)?.[0] ?? "" : "";
      mark(front ?? at, /^[ \t]*#/.test(prefix) ? "" : " hang", prefix);
      mark(at, "", piece.slice(prefix.length));
    };
    if (first < 0) {
      if (last && (closed || here == null)) mark(last.slot, "", gap); else opening(gap, fall);
      return;
    }
    if (last) mark(last.slot, "", gap.slice(0, first));
    const end = gap.lastIndexOf("\n") + 1, block = around();
    let at = from + first + 1, ahead = !last;
    if (last) mark(last.slot, " nl", "\n"); else at = from;
    while (at < from + end) {
      const next = text.indexOf("\n", at) + 1, line = text.slice(at, next);
      // A sor helye: a következő blokk része, vagy (bekezdés és listaelem után) az előzőé; egyébként a következő elejére.
      ahead ||= here != null && ((block?.place && at >= lineStart(block.place[0])) || (!["p", "li"].includes(last.block) && at >= last.stop
        && ["p", "li", "h1", "h2", "h3", "h4", "h5", "h6"].includes(holder())));
      mark(ahead ? front ?? fall : last?.end ?? last?.slot ?? fall, " ln" + (line.trim() ? "" : " blank"), line);
      at = next;
    }
    opening(gap.slice(end), fall);
  }
  const remember = at => { last = {slot: at, end: null, block: holder(), stop: around()?.place ? lineEnd(around().place[1]) : 0}; closed = false; front = null; };
  function emit(at, piece, shown = encode(piece)) {
    hide(at, slot());
    out.push(shown);
    done = seek = at + piece.length;
    remember(slot());
  }
  const generate = piece => { const at = slot(); out[at] = '<span class="md-gen" data-t="' + encode(piece) + '"></span>'; };

  // Betűnként: visszaper, karakterhivatkozás, kimaradó vagy a forrásban nem szereplő betűk.
  function letters(piece, stop) {
    let missing = "";
    const flush = () => { if (missing) generate(missing); missing = ""; };
    for (let index = 0, character; index < piece.length; index += character.length) {
      const rest = piece.slice(index);
      let at = seek;
      if (index && !missing && rest.length > 1 && text.startsWith(rest, at)) { emit(at, rest); return; }
      character = String.fromCodePoint(piece.codePointAt(index));
      // A több soros beágyazott kód sortörése a nézetben szóköz.
      if (character === " " && text[at] === "\n") { flush(); emit(at, "\n"); continue; }
      if (text[at] === "\\" && text.startsWith(character, at + 1)) at++;
      if (text.startsWith(character, at)) { flush(); emit(at, character); continue; }
      const reference = text.slice(seek, seek + 40).match(/^&#?\w+;/)?.[0];
      if (reference) { missing += character; flush(); hide(seek, slot()); const held = slot(); mark(held, "", reference); done = seek = seek + reference.length; remember(held); continue; }
      const next = missing ? -1 : text.indexOf(character, seek);
      if (next >= 0 && next < stop && next - seek < 12) { emit(next, character); continue; }
      missing += character;
    }
    flush();
  }

  for (let index = 0; index < tokens.length; index++) {
    const token = tokens[index], beside = tokens[index + 1], previous = tokens[index - 1];
    if (token.text === undefined) {
      if (token.block) { if (last && last.end == null) last.end = slot(); if (token.closing || last) closed = true; }
      if (token.closing) {
        if (token.name === "a") seek += text.slice(seek).match(/^[*_~`]*\](?:\([^)\n]*\)|\[[^\]\n]*\])?/)?.[0].length ?? 0;
        else if (!token.block) closed = true;
        const entry = stack.pop();
        // Üres listaelem, címsor: a jele benne marad (a kurzor oda kerülhet).
        if (front != null && front === entry.front && entry.place && /^(li|h\d)$/.test(entry.name)) {
          const stop = lineEnd(entry.place[0]) - 1;
          if (stop >= done && stop < text.length) { stack.push(entry); closed = false; hide(stop, slot()); remember(slot()); stack.pop(); seek = Math.max(seek, done); }
        }
        out.push(token.raw);
        if (!stack.length) tops.at(-1).to = out.length;
        continue;
      }
      if (!stack.length) tops.push({from: out.length, to: 0});
      if (token.name === "img") {
        const block = around(), low = Math.max(seek, block ? lineStart(block.place[0]) : 0), found = /!\[[^\]]*\](?:\([^)\n]*\)|\[[^\]\n]*\])?/g;
        found.lastIndex = low;
        const hit = found.exec(text);
        if (hit) {
          hide(hit.index, slot());
          out.push(token.raw);
          const at = slot();
          mark(at, "", hit[0]);
          done = seek = hit.index + hit[0].length;
          remember(at);
        } else out.push(token.raw);
      } else out.push(token.raw);
      if (token.empty) { if (!stack.length) tops.at(-1).to = out.length; continue; }
      stack.push(token);
      if (token.block) front = token.front = slot();
      continue;
    }
    const code = inside("pre");
    let shown = token.text;
    if (!code) {
      // A cmark sortörései a blokkok címkéi körül: nem a szöveg részei.
      if (!shown.trim() && (!beside || beside.block || !previous || previous.block)) continue;
      if (beside?.block) shown = shown.replace(/\n$/, "");
    }
    const block = around(), stop = block ? lineEnd(block.place[1]) : text.length;
    if (block) {
      const from = lineStart(block.place[0]), end = lineEnd(block.place[0]);
      // Kerített kódblokk: a tartalma a nyitó kerítés sora után kezdődik (üres blokknál és nyelvnévvel egyező kódnál is).
      seek = Math.max(seek, code && /^[ \t>]*(?:(?:[-*+]|\d+[.)])[ \t]+)*(?:`{3,}|~{3,})/.test(text.slice(from, end)) ? end : from);
    }
    for (const piece of shown.match(/\n|[^\n]+/g) ?? []) {
      const at = text.startsWith(piece, seek) ? seek : text.indexOf(piece, seek);
      if (at < 0 || at + piece.length > Math.max(stop, seek)) { letters(piece, stop); continue; }
      emit(at, piece);
    }
  }
  front = null;
  if (!last) tops.push({from: out.length, to: 0});
  hide(text.length, null);
  if (!last) tops.at(-1).to = out.length;
  const chunks = tops.map(({from, to}) => out.slice(from, to).join(""));
  return measured(chunks, text);
}
function measured(chunks, text) {
  const starts = [];
  let total = "";
  for (const chunk of chunks) { starts.push(total.length); total += decode(chunk.replace(/<[^>]*>/g, "")); }
  return total === text ? {chunks, starts} : null;
}

/// Helyőrző (szóillesztő, U+2060): a Markdown ettől betűnek látja a most írt helyet (md-edit.js placeholderAt), a nézetből kimarad.
export const placeholder = "\u2060";
/// A formázandó szöveg a helyőrzővel; `at`: a helye, vagy null.
export const withPlaceholder = (source, at) => at == null ? source : source.slice(0, at) + placeholder + source.slice(at);
/// Mint a `weave`, de a `html` a helyőrzős szövegé: a helyőrző helyén az üres blokk kurzorsora (`md-here`) vagy a sor végi szóköz áll.
export function weaveAt(source, html, at) {
  if (at == null) return weave(source, html);
  const made = weave(withPlaceholder(source, at), html);
  if (!made) return null;
  const border = /<\/?(?:p|h[1-6]|ul|ol|li|blockquote|pre|table|thead|tbody|tr|th|td|section|div|dl|dt|dd)\b[^>]*>/g;
  const chunks = made.chunks.map(chunk => {
    const place = chunk.indexOf(placeholder);
    if (place < 0) return chunk;
    let from = 0, to = chunk.length, name = "";
    for (const found of chunk.matchAll(border)) {
      if (found.index < place) { from = found.index + found[0].length; name = found[0]; } else { to = found.index; break; }
    }
    const own = chunk.slice(from, to).replace(/<span class="mk[^>]*>[^<]*<\/span>/g, "").replace(/<[^>]*>/g, "").replace(placeholder, "");
    if (!own.trim() && !/^<(?:pre|code)/.test(name)) return chunk.replace(/( *)\u2060/, (_, spaces) => (spaces ? '<span class="md-sp">' + spaces + "</span>" : "") + '<br class="md-here">');
    return chunk.replace(/( *)\u2060/, (_, spaces) => spaces ? '<span class="md-sp">' + spaces + "</span>" : "");
  });
  return measured(chunks, source + "\n");
}
