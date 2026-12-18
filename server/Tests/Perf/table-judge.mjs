// Táblázatdoboz állapotainak összevetése (safari-tablazat.py, chrome-tablazat.mjs közös értékelője): a nyugalmi, a
// kijelölt, a szerkesztett és az újra nyugalmi kép a doboz területén képpontra egyezzen (a szerkesztésnél az aktív cella
// kerete kivétel), a doboz és a rács között ne legyen hézag, a fejlécsávok illeszkedjenek, a görgetősáv ne változzon.
// Parancssorból: node Tests/Perf/table-judge.mjs MAPPA – a mappában a meres.json és a képek; a kivágott képek és az
// eltérések képe (…-diff-*.png) ugyanide kerül.
import {decode} from "./png-compare.mjs";
import {readFileSync, writeFileSync} from "node:fs";
import {deflateSync} from "node:zlib";

const crcTable = Array.from({length: 256}, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
const crc = buffer => { let c = 0xffffffff; for (const byte of buffer) c = crcTable[(c ^ byte) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
export function encode({width, height, data, channels}) {
  const chunk = (name, body) => { const head = Buffer.alloc(8); head.writeUInt32BE(body.length); head.write(name, 4, "latin1");
    const tail = Buffer.alloc(4); tail.writeUInt32BE(crc(Buffer.concat([Buffer.from(name, "latin1"), body]))); return Buffer.concat([head, body, tail]); };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(width); ihdr.writeUInt32BE(height, 4); ihdr[8] = 8; ihdr[9] = channels === 4 ? 6 : 2;
  const raw = Buffer.alloc(height * (width * channels + 1));
  for (let y = 0; y < height; y++) Buffer.from(data.buffer, data.byteOffset + y * width * channels, width * channels).copy(raw, y * (width * channels + 1) + 1);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", ihdr), chunk("IDAT", deflateSync(raw)), chunk("IEND", Buffer.alloc(0))]);
}

// A kép egy téglalapja (CSS-képpontban; `scale`: eszközképpont / CSS-képpont).
function cut(image, {l, t, r, b}, scale) {
  const [x0, y0] = [Math.floor(l * scale), Math.floor(t * scale)], w = Math.ceil(r * scale) - x0, h = Math.ceil(b * scale) - y0, c = image.channels;
  const data = new Uint8Array(w * h * c);
  for (let y = 0; y < h; y++) data.set(image.data.subarray(((y0 + y) * image.width + x0) * c, ((y0 + y) * image.width + x0 + w) * c), y * w * c);
  return {width: w, height: h, data, channels: c, x0, y0};
}

// Eltérő képpontok (bármely színcsatorna `tolerance`-nál többel tér el), a `masks` téglalapjain kívül; az eltérések képe pirossal.
function differ(a, b, masks, scale, tolerance = 6) {
  const c = a.channels, diff = new Uint8Array(a.width * a.height * c);
  let count = 0, box = null;
  const masked = (x, y) => masks.some(m => m && x >= m.l * scale - a.x0 - 1 && x <= m.r * scale - a.x0 + 1 && y >= m.t * scale - a.y0 - 1 && y <= m.b * scale - a.y0 + 1);
  for (let y = 0; y < Math.min(a.height, b.height); y++) for (let x = 0; x < Math.min(a.width, b.width); x++) {
    const i = (y * a.width + x) * c, j = (y * b.width + x) * c;
    let worst = 0;
    for (let k = 0; k < 3; k++) worst = Math.max(worst, Math.abs(a.data[i + k] - b.data[j + k]));
    const grey = (a.data[i] + a.data[i + 1] + a.data[i + 2]) / 3;
    if (worst > tolerance && !masked(x, y)) {
      count++;
      box = box ? {l: Math.min(box.l, x), t: Math.min(box.t, y), r: Math.max(box.r, x), b: Math.max(box.b, y)} : {l: x, t: y, r: x, b: y};
      diff[i] = 255; diff[i + 1] = 0; diff[i + 2] = 0;
    } else { diff[i] = diff[i + 1] = diff[i + 2] = 255 - (255 - grey) / 4; }
    if (c === 4) diff[i + 3] = 255;
  }
  return {count, box: box && {l: +(box.l / scale).toFixed(1), t: +(box.t / scale).toFixed(1), r: +(box.r / scale).toFixed(1), b: +(box.b / scale).toFixed(1)}, image: {...a, data: diff}};
}

export function judgeTable(dir, record, log = console.log) {
  const {id, inner, states} = record, faults = [];
  const images = {};
  for (const name of Object.keys(states)) { try { images[name] = decode(readFileSync(`${dir}/${id}-${name}.png`)); } catch { /* nincs kép */ } }
  const first = images["1-passziv"];
  if (!first) { log(`✘ ${id}: nincs nyugalmi kép`); return 1; }
  const scale = first.width / inner, base = states["1-passziv"];
  // Az összevetés a doboz teljes belsejében (1 képpontnyi élsimítás kivételével): a doboz kerete és a kijelölés a rácson kívül
  // áll, a rácsból semmit nem takarhat. A mentett kép a fejlécsávokkal együtt.
  const areaOf = box => box && {l: box.l + 1, t: box.t + 1, r: box.r - 1, b: box.b - 1};
  const viewOf = box => box && {l: box.l - 64, t: box.t - 64, r: box.r + 40, b: box.b + 30};
  writeFileSync(`${dir}/${id}-k1-passziv.png`, encode(cut(first, viewOf(base.box), scale)));
  // Ha a doboz a kijelöléskor a rácshoz zsugorodott (túl nagyra mentett doboz), az alap az azonos méretű nyugalmi kép.
  const same = (a, b) => a && b && Math.abs(a.l - b.l) < .5 && Math.abs(a.t - b.t) < .5 && Math.abs(a.w - b.w) < .5 && Math.abs(a.h - b.h) < .5;
  // `prefer`: a tartalom a szerkesztéskor változott (safari-tablaszerk.py), az alap csak az utána készült nyugalmi kép.
  const baseFor = box => (record.prefer ?? ["1-passziv", "4-ujra-passziv"]).find(name => images[name] && same(states[name]?.box, box));
  const report = [];
  for (const [name, state] of Object.entries(states)) {
    if (name === "1-passziv" || !images[name]) continue;
    const area = areaOf(state.box), ground = baseFor(state.box);
    writeFileSync(`${dir}/${id}-k${name}.png`, encode(cut(images[name], viewOf(state.box), scale)));
    if (!ground) { report.push(`${name} (nincs azonos méretű nyugalmi kép)`); faults.push(`${name}: a doboz mérete egyik nyugalmi képével sem egyezik`); continue; }
    if (ground === name) continue;
    // Túl nagyra mentett doboz a rácshoz zsugorodik (szándékos): jelzés, nem hiba.
    if (ground !== "1-passziv" && !same(base.box, state.box)) report.push(`(${name}: doboz ${base.box.w}×${base.box.h} → ${state.box.w}×${state.box.h})`);
    const passive = cut(images[ground], area, scale), shot = cut(images[name], area, scale);
    // Szerkesztésben az aktív cella kerete (és a beviteli mező) kivétel.
    const masks = state.editing ? [state.active] : [];
    const d = differ(passive, shot, masks, scale);
    writeFileSync(`${dir}/${id}-diff-${name}.png`, encode(d.image));
    report.push(`${name} ${d.count}px${d.box ? " [" + [d.box.l, d.box.t, d.box.r, d.box.b].join(",") + "]" : ""}`);
    if (d.count > 0) faults.push(`${name}: ${d.count} eltérő képpont, a doboz ${d.box.l}–${d.box.r} × ${d.box.t}–${d.box.b} részén`);
  }
  for (const [name, state] of Object.entries(states)) {
    const g = state.gap;
    if (g && (Math.abs(g.left) > .5 || Math.abs(g.top) > .5)) faults.push(`${name}: a táblázat nem a doboz sarkában (bal ${g.left}, fent ${g.top})`);
    if (g && (g.right > 1.5 || g.bottom > 1.5)) faults.push(`${name}: hézag a doboz és a rács között (jobbra ${g.right}, lent ${g.bottom})`);
    if (state.editing) {
      if (+state.colShift > .5) faults.push(`${name}: az oszlopfejlécek elcsúsznak (${state.colShift} px)`);
      if (+state.rowShift > .5) faults.push(`${name}: a sorfejlécek elcsúsznak (${state.rowShift} px)`);
      const s = state.strips ?? {};
      if (s.colGap != null && Math.abs(s.colGap) > .5) faults.push(`${name}: rés az oszlopfejlécek és a doboz között (${s.colGap} px)`);
      if (s.rowGap != null && Math.abs(s.rowGap) > .5) faults.push(`${name}: rés a sorfejlécek és a doboz között (${s.rowGap} px)`);
      if (state.name) faults.push(`${name}: a táblázat neve látszik szerkesztés közben`);
    }
    for (const bar of state.bars ?? []) if (Math.max(bar.w, bar.h) < 50 - 4 - .5) faults.push(`${name}: rövid görgetősáv (${bar.cls}: ${bar.w} × ${bar.h})`);
  }
  // A sorok helye és a táblázat mérete állapotonként ugyanaz (gépelés, szerkesztő nyitása / zárása nem mozdítja a rácsot).
  // Ha mindkét állapot sorai sorszámot visznek (data-row, ablakozott nézet), a közös sorszámok szerint.
  const layouts = Object.entries(states).filter(([, s]) => s.rows?.length && s.table);
  for (const [name, s] of layouts.slice(1)) {
    const [first, ground] = layouts[0], keyed = Object.keys(s.rowAt ?? {}).filter(k => ground.rowAt?.[k] != null);
    if (keyed.length) {
      const moved = keyed.find(k => Math.abs(s.rowAt[k] - ground.rowAt[k]) > .3);
      if (moved != null) faults.push(`${name}: a(z) ${+moved + 1}. sor helye ${ground.rowAt[moved]} → ${s.rowAt[moved]} (${first} után)`);
    } else {
      const moved = s.rows.findIndex((top, i) => ground.rows[i] != null && Math.abs(top - ground.rows[i]) > .3);
      if (moved >= 0) faults.push(`${name}: a(z) ${moved + 1}. sor helye ${ground.rows[moved]} → ${s.rows[moved]} (${first} után)`);
    }
    if (Math.abs(s.table.w - ground.table.w) > .3 || Math.abs(s.table.h - ground.table.h) > .3) faults.push(`${name}: a táblázat mérete ${ground.table.w}×${ground.table.h} → ${s.table.w}×${s.table.h} (${first} után)`);
  }
  // A görgetősáv mérete és a sáv helye (a görgetés irányára merőlegesen) állapotonként ugyanaz; a hüvelyk helye a görgetéssel
  // (pl. a kijelölt cellához görgetve) változhat.
  // A nyugalmi képen (és a kijelölt doboz átadó képén) a sáv a kép része, nincs mit mérni: csak az élő nézetek számítanak.
  const sizes = Object.entries(states).filter(([, s]) => !s.image || s.editing).map(([name, s]) => [name, (s.bars ?? []).map(b => `${b.cls}:${Math.round(b.w)}x${Math.round(b.h)}@${/\by\b/.test(b.cls) ? Math.round(b.l - s.box.l) : Math.round(b.t - s.box.t)}`).sort().join(" ")]);
  if (new Set(sizes.map(([, v]) => v)).size > 1) faults.push("a görgetősáv állapotonként más: " + sizes.map(([n, v]) => `${n}=${v || "nincs"}`).join("; "));
  if (states["3-szerkesztett"]?.scroller?.nativeX > 0 || states["3-szerkesztett"]?.scroller?.nativeY > 0) faults.push("szerkesztéskor a böngésző görgetősávja látszik");
  log(`${faults.length ? "✘" : "✔"} ${id.padEnd(16)} ${report.join("  ")}${faults.length ? "\n    " + faults.join("\n    ") : ""}`);
  return faults.length;
}

if (process.argv[1]?.endsWith("table-judge.mjs")) {
  const dir = process.argv[2];
  let failed = 0;
  for (const record of JSON.parse(readFileSync(dir + "/meres.json", "utf8"))) failed += judgeTable(dir, record) ? 1 : 0;
  console.log(failed ? `\n${failed} doboz hibás` : "\nMinden táblázat rendben.");
  process.exit(failed ? 1 : 0);
}
