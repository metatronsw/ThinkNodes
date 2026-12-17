// Két PNG összevetése fejlesztői próbákhoz (külső csomag nélkül): eltérő képpontok aránya és a tartalom elmozdulása.
// Parancssorból: node Tests/Perf/png-compare.mjs A.png B.png
import {inflateSync} from "node:zlib";
import {readFileSync} from "node:fs";
import {pathToFileURL} from "node:url";

export function decode(buffer) {
  let at = 8, width, height, type; const parts = [];
  while (at < buffer.length) {
    const size = buffer.readUInt32BE(at), name = buffer.toString("latin1", at + 4, at + 8), data = buffer.subarray(at + 8, at + 8 + size);
    if (name === "IHDR") { width = data.readUInt32BE(0); height = data.readUInt32BE(4); type = data[9]; if (data[8] !== 8 || data[12]) throw Error("Nem támogatott PNG"); }
    if (name === "IDAT") parts.push(data);
    at += size + 12;
  }
  const channels = {0: 1, 2: 3, 6: 4}[type], raw = inflateSync(Buffer.concat(parts)), stride = width * channels, out = new Uint8Array(height * stride);
  for (let y = 0; y < height; y++) {
    const filter = raw[y * (stride + 1)], from = y * (stride + 1) + 1, to = y * stride;
    for (let x = 0; x < stride; x++) {
      const a = x >= channels ? out[to + x - channels] : 0, b = y ? out[to + x - stride] : 0, c = x >= channels && y ? out[to + x - stride - channels] : 0;
      let guess = 0;
      if (filter === 1) guess = a; else if (filter === 2) guess = b; else if (filter === 3) guess = (a + b) >> 1;
      else if (filter === 4) { const p = a + b - c, pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c); guess = pa <= pb && pa <= pc ? a : pb <= pc ? b : c; }
      out[to + x] = raw[from + x] + guess;
    }
  }
  const gray = new Uint8Array(width * height);
  for (let i = 0; i < gray.length; i++) gray[i] = channels < 3 ? out[i * channels] : (out[i * channels] * 3 + out[i * channels + 1] * 6 + out[i * channels + 2]) / 10;
  return {width, height, gray, channels, data: out};
}

// {differing: az eltérő képpontok %-a (24-nél nagyobb különbség), shift: [x, y] az az eltolás (képpont), amellyel a két
// kép a legjobban egyezik, left: az eltérő képpontok %-a ezzel az eltolással}
export function compare(first, second, reach = 14) {
  const width = Math.min(first.width, second.width), height = Math.min(first.height, second.height);
  const score = (dx, dy, step) => { let bad = 0, all = 0;
    for (let y = reach; y < height - reach; y += step) for (let x = reach; x < width - reach; x += 1) { all++;
      if (Math.abs(first.gray[y * first.width + x] - second.gray[(y + dy) * second.width + x + dx]) > 24) bad++; }
    return all ? 100 * bad / all : 0; };
  const differing = score(0, 0, 1);
  let best = [0, 0, differing];
  if (differing > .5) for (let dy = -reach; dy <= reach; dy++) for (let dx = -reach; dx <= reach; dx++) { const s = score(dx, dy, 3); if (s < best[2] - .05) best = [dx, dy, s]; }
  return {differing: +differing.toFixed(2), shift: best.slice(0, 2), left: +score(best[0], best[1], 1).toFixed(2)};
}

// Szövegsoronkénti elcsúszás: a két kép sorai (háttértől eltérő sávok) vízszintesen negyedekre bontva, mindegyikhez a legjobban
// illő eltolás. Eredmény: a legnagyobb vízszintes és függőleges eltérés (képpont) és a sávja: {x, y, at: [sor teteje, negyed]}.
export function rowShift(first, second, reach = 10) {
  const width = Math.min(first.width, second.width), height = Math.min(first.height, second.height);
  const A = (x, y) => first.gray[y * first.width + x], B = (x, y) => second.gray[y * second.width + x];
  const counts = new Uint32Array(256);
  for (let i = 0; i < first.gray.length; i += 3) counts[first.gray[i]]++;
  const paper = counts.indexOf(Math.max(...counts)), right = width - 30;   // a jobb szélen a görgetősáv áll
  const bands = [];
  let start = -1;
  for (let y = reach; y < height - reach; y++) {
    let ink = 0;
    for (let x = reach; x < right; x++) if (Math.abs(A(x, y) - paper) > 40) ink++;
    if (ink > 1 && ink < right * .6) { if (start < 0) start = y; } else if (start >= 0) { if (y - start > 8) bands.push([start, y]); start = -1; }
  }
  let worst = {x: 0, y: 0, at: null};
  for (const [top, bottom] of bands) for (let part = 0; part < 4; part++) {
    const from = Math.round(reach + (right - 2 * reach) * part / 4), to = Math.round(reach + (right - 2 * reach) * (part + 1) / 4);
    const cost = (dx, dy) => { let sum = 0; for (let y = top; y < bottom; y++) for (let x = from; x < to; x++) sum += Math.abs(A(x, y) - B(x + dx, y + dy)); return sum; };
    let ink = 0;
    for (let y = top; y < bottom; y++) for (let x = from; x < to; x++) if (Math.abs(A(x, y) - paper) > 40) ink++;
    if (ink < 60) continue;
    let best = [0, 0, cost(0, 0) * .97 - 1];
    for (let dy = -6; dy <= 6; dy++) for (let dx = -reach; dx <= reach; dx++) { const value = cost(dx, dy); if (value < best[2]) best = [dx, dy, value]; }
    if (Math.abs(best[0]) + Math.abs(best[1]) > Math.abs(worst.x) + Math.abs(worst.y)) worst = {x: best[0], y: best[1], at: [top, part]};
  }
  return worst;
}

if (process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url)
  console.log(JSON.stringify(compare(...process.argv.slice(2, 4).map(name => decode(readFileSync(name))))));
