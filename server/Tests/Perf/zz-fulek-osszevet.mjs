// A zz-safari-fulek.py képeinek összevetése: a doboz alsó sávja (fülsor) képenként kivágva (…-fulek.png), és az eltérés
// a nyugalmi képhez képest. Használat: node Tests/Perf/zz-fulek-osszevet.mjs MAPPA
import {decode, compare} from "./png-compare.mjs";
import {readFileSync, writeFileSync} from "node:fs";
import {deflateSync} from "node:zlib";

const dir = process.argv[2], meta = JSON.parse(readFileSync(dir + "/meta.json", "utf8"));
const crc = buffer => { let c, table = []; for (let n = 0; n < 256; n++) { c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; table[n] = c >>> 0; }
  let value = 0xffffffff; for (const byte of buffer) value = table[(value ^ byte) & 0xff] ^ (value >>> 8); return (value ^ 0xffffffff) >>> 0; };
const chunk = (type, data) => { const head = Buffer.alloc(8); head.writeUInt32BE(data.length); head.write(type, 4, "latin1");
  const tail = Buffer.alloc(4); tail.writeUInt32BE(crc(Buffer.concat([Buffer.from(type, "latin1"), data]))); return Buffer.concat([head, data, tail]); };
function png(width, height, gray) {
  const raw = Buffer.alloc((width + 1) * height);
  for (let y = 0; y < height; y++) gray.subarray(y * width, (y + 1) * width).forEach((v, x) => { raw[y * (width + 1) + 1 + x] = v; });
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(width); ihdr.writeUInt32BE(height, 4); ihdr[8] = 8; ihdr[9] = 0;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", ihdr), chunk("IDAT", deflateSync(raw)), chunk("IEND", Buffer.alloc(0))]);
}
// A sáv: a doboz bal alsó része, a doboz aljától 44 CSS-képponttal feljebb, legfeljebb 460 széles (az első kép helye szerint).
const base = meta["1-nyugalmi"], [left, top, width, height] = base.surface, dpr = base.dpr;
const box = {x: Math.round((left - 4) * dpr), y: Math.round((top + height - 44) * dpr), w: Math.round(Math.min(width + 8, 460) * dpr), h: Math.round(48 * dpr)};
const crop = name => {
  const image = decode(readFileSync(dir + "/" + name + ".png")), gray = new Uint8Array(box.w * box.h);
  for (let y = 0; y < box.h; y++) for (let x = 0; x < box.w; x++) gray[y * box.w + x] = image.gray[(box.y + y) * image.width + box.x + x];
  writeFileSync(dir + "/" + name + "-fulek.png", png(box.w, box.h, gray));
  return {width: box.w, height: box.h, gray};
};
const reference = crop("1-nyugalmi");
for (const name of Object.keys(meta).filter(name => name !== "1-nyugalmi" && !name.startsWith("7") && !name.startsWith("8") && !name.startsWith("5") && !name.startsWith("6")))
  console.log(name, JSON.stringify(compare(reference, crop(name), 8)));
// Munkalapváltás után: a nyugalmi és a kijelölt kép egymáshoz.
if (meta["5-valtva-kijelolt"] && meta["6-valtva-nyugalmi"]) console.log("váltva: kijelölt ↔ nyugalmi", JSON.stringify(compare(crop("6-valtva-nyugalmi"), crop("5-valtva-kijelolt"), 8)));
