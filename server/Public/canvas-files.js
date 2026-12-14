import {classify, mediaType, rootType} from "./node-types.js";
import {isHTMLFile, singlePageFolder, uploadFolderAsWeb} from "./folder-upload.js";

// Médiafájlok MIME-típusa kiterjesztés szerint (Model.swift canvasMediaTypes).
const extensions = {png: "image/png", jpg: "image/jpeg", jpeg: "image/jpeg", webp: "image/webp", gif: "image/gif",
  svg: "image/svg+xml", mp3: "audio/mpeg", wav: "audio/wav", ogg: "audio/ogg", flac: "audio/flac", m4a: "audio/mp4", aac: "audio/aac"};
export function attachmentURL(path, name) {
  return "/api/attachment/" + path + "?name=" + encodeURIComponent(name);
}

// A fájlt tároló munkalap útvonala: `file.source` a projekten belüli másik lap ("" = projekt gyökere), nélküle a saját lap.
export function fileSheet(path, file) {
  if (file?.source == null) return path;
  if (isCommonFile(file)) throw Error("A közös könyvtár fájljai nem módosíthatók.");
  const project = path.split("/")[0];
  return [project, ...(file.source ? file.source.split("/").map(part => encodeURIComponent(part)) : [])].join("/");
}

// Közös könyvtár (Public/common): `file.source` "@common" vagy "@common/almappa"; csak olvasható, statikus cím.
export const commonSource = "@common";
export const isCommonFile = file => file?.source === commonSource || file?.source?.startsWith(commonSource + "/");

// A fájl tartalmának címe a dobozon (saját lap, másik lap vagy közös könyvtár).
export function fileURL(path, file, asset = file.asset) {
  if (isCommonFile(file)) {
    return "/" + ["common", ...file.source.split("/").slice(1), asset].map(part => encodeURIComponent(part)).join("/");
  }
  return assetURL(fileSheet(path, file), asset);
}

// A kép címe a vásznon (docs/kepvaltozatok-plan.md): a szerver előre elkészített méretszintje (`display=<képpont>`, a
// hosszabbik oldal; 64 … 4096) – Safari a vászon képeit minden újrafestésnél újra kibontja, a fájl teljes felbontásában
// (PERF.md 2026-12-14). `level == null`: a teljes méret (`display=1`; JPEG-nél a progresszív helyett alap JPEG). A
// letöltés, a vágólap és az export az eredeti fájlt kapja (`fileURL`). A közös könyvtár statikus címe változatlan.
export const displayLevels = [64, 128, 256, 512, 1024, 2048, 4096];
const scaledImage = /\.(jpe?g|png|webp|heic|heif|tiff?|bmp)$/i;
// Kap-e a kép méretszinteket (a közös könyvtár, az SVG és a GIF nem).
export function scalesImage(file) {
  return !!file && !isCommonFile(file) && scaledImage.test(file.asset ?? "");
}
export function displayURL(path, file, level = null) {
  const url = fileURL(path, file);
  if (isCommonFile(file)) return url;
  if (level != null && scaledImage.test(file.asset ?? "")) return url + "&display=" + level;
  return /\.jpe?g$/i.test(file.asset ?? "") ? url + "&display=1" : url;
}

export function assetURL(path, asset) {
  return "/api/attachment/" + path + "?inline=1&name=" + encodeURIComponent(asset);
}

export function validImageStem(stem) {
  return Boolean(stem) && !stem.startsWith(".") && !/[\/\\:\u0000-\u001f\u007f-\u009f]/u.test(stem)
    && new TextEncoder().encode(stem).length <= 200;
}

export function imageStem(file) {
  return file.filename ?? file.asset.replace(/\.[^.]+$/, "");
}

// Fájlnév tő és kiterjesztés; képnél a tárolt tő + fileExtension.
export function fileNameParts(file, image = false) {
  if (image) return {stem: imageStem(file), extension: file.fileExtension ?? file.asset.split(".").at(-1)};
  const name = file.filename ?? file.asset;
  const dot = name.lastIndexOf(".");
  return dot > 0 ? {stem: name.slice(0, dot), extension: name.slice(dot + 1)} : {stem: name, extension: ""};
}

export function fileName(file, image = false) {
  const {stem, extension} = fileNameParts(file, image);
  return extension ? stem + "." + extension : stem;
}

// Az objektum rövid neve (Model.swift Idea.name): fájlnév, illetve a szöveg első sora formázójelek nélkül.
export function nodeName(node) {
  if (node?.file) return fileName(node.file, rootType(node.type) === "image");
  if (node?.name?.trim()) return node.name.trim().slice(0, 120);
  return plainFirstLine(node?.text ?? "");
}

export function plainFirstLine(text) {
  const line = text.split(/\r?\n/).find(row => row.trim()) ?? "";
  return line.trim().replace(/^[#>*+\- ]+/, "").replace(/^\d+[.)]\s+/, "")
    .replace(/[*_`~]|\[([^\]]*)\]\([^)]*\)/g, "$1").trim().slice(0, 120);
}

export function objectURL(path, id) {
  // A lap útvonala a `/open` címen át (a szerver a lap címére irányít; a `#object-` horgony megmarad).
  return new URL("/open?path=" + path + "#object-" + id, location.origin).href;
}

export async function writeText(text) {
  if (navigator.clipboard?.writeText) return navigator.clipboard.writeText(text);
  const field = document.createElement("textarea");
  field.value = text;
  document.body.append(field);
  field.select();
  try {
    if (!document.execCommand("copy")) throw Error("A böngésző nem engedélyezte a másolást.");
  } finally { field.remove(); }
}

export function checkText(text) {
  if (new TextEncoder().encode(text).length > 100000) throw Error("A szöveg legfeljebb 100 000 bájt lehet.");
  return text;
}

// Keep number literals and string escapes intact while adding indentation.
function formatJSON(source) {
  try { JSON.parse(source); } catch { throw Error("Érvénytelen JSON-dokumentum."); }
  const tokens = source.match(/"(?:\\.|[^"\\])*"|[{}\[\],:]|[^\s{}\[\],:"]+/g) ?? [];
  const output = [];
  let depth = 0;
  const newline = () => "\n" + "  ".repeat(Math.min(depth, 16));
  tokens.forEach((token, index) => {
    const open = token === "{" || token === "[";
    const close = token === "}" || token === "]";
    if (close) {
      depth--;
      if (!["{","["].includes(tokens[index-1])) output.push(newline());
    }
    output.push(token);
    if (open) {
      depth++;
      if (!["}","]"].includes(tokens[index+1])) output.push(newline());
    } else if (token === ",") output.push(newline());
    else if (token === ":") output.push(" ");
  });
  return output.join("");
}

export async function storeAttachment(blob, path, csrf, name) {
  if (blob.size > 12*1024*1024) throw Error("A fájl legfeljebb 12 MiB lehet.");
  const response = await fetch(attachmentURL(path, name), {
    method: "POST", headers: {"Content-Type": "application/octet-stream", "X-CSRF-Token": csrf}, body: blob,
  });
  if (!response.ok) {
    const detail = await response.json().catch(() => ({}));
    throw Error(detail.reason || "A fájl feltöltése sikertelen (" + response.status + ").");
  }
  return response.headers.get("X-ThinkNodes-Asset") ?? name;
}

// Importált fájlból objektum (docs/node-types.md): kép és hang médiaként, minden más tartalom szerint szöveg vagy dokumentum.
// `htmlAsWeb`: az önálló HTML saját .web lesz (feltöltés); a meglévő fájldoboz másolásánál fájl marad.
// `source`: a lap mappája a projekten belül (a tallózó `source`-a; a gyökérmappa ""): a 12 MiB fölötti kép és hang a
// mappában a valódi nevén áll, a doboza erre hivatkozik (mint a tallózóból beillesztett, azonosító nélküli médiáé).
export async function importFile(blob, path, csrf, {htmlAsWeb = true, source} = {}) {
  const name = blob.name || (blob.type.startsWith("image/") ? "Beillesztett kép.png" : "Dokumentum");
  const ext = name.includes(".") ? name.split(".").pop().toLowerCase() : "";
  if (ext === "thnode") {
    if (blob.size > 12*1024*1024) throw Error("A fájl legfeljebb 12 MiB lehet.");
    const response = await fetch("/api/worksheet-file/" + path + "?name=" + encodeURIComponent(name), {
      method: "POST", headers: {"Content-Type": "application/octet-stream", "X-CSRF-Token": csrf}, body: blob,
    });
    if (!response.ok) {
      const detail = await response.json().catch(() => ({}));
      throw Error(detail.reason || "A munkalap feltöltése sikertelen.");
    }
    // Az új allapra mutató laplinkes doboz (docs/node-types.md: a munkalap-hivatkozás a doboz `link` képessége).
    const created = (await response.json().catch(() => ({}))).path;
    if (!created) return null;
    const sheet = decodeURIComponent(created.split("/").pop());
    return {text: sheet, link: {kind: "sheet", target: sheet}, width: 220, height: 90};
  }
  // Önálló HTML: azonnal saját .web mappa, a vásznon webdoboz (docs/web-frissites-plan.md 2.).
  if (htmlAsWeb && (ext === "html" || ext === "htm") && isHTMLFile(blob) && blob.size <= 100*1024*1024) {
    const item = await uploadFolderAsWeb(singlePageFolder(blob), path, csrf);
    return {text: item.title, link: {kind: "web", target: item.reference}, webView: "live", width: 320, height: 200};
  }
  const zipHeader = ext === "zip" && blob.size <= 100*1024*1024
    ? new Uint8Array(await blob.slice(0, 4).arrayBuffer()).join() === "80,75,3,4" : false;
  if (zipHeader) {
    // Teljes weboldal: a szerver ellenőrzi, kicsomagolja és „név.web” mappát készít belőle.
    // Ha nincs benne weboldal (index.html), a ZIP sima mellékletként töltődik fel.
    const response = await fetch("/api/web-archive/" + path + "?name=" + encodeURIComponent(name), {
      method: "POST", headers: {"Content-Type": "application/zip", "X-CSRF-Token": csrf}, body: blob,
    });
    if (response.ok) {
      const item = await response.json();
      return {text: item.title, link: {kind: "web", target: item.reference}, webView: "live", width: 320, height: 200};
    }
    if (!response.headers.has("X-ThinkNodes-Not-Website")) {
      const detail = await response.json().catch(() => ({}));
      throw Error(detail.reason || "A weboldal feltöltése sikertelen.");
    }
  }
  const pastedImage = !ext && blob.type.startsWith("image/");
  if (blob.size > 12*1024*1024) {
    // Nagy fájl (12 MiB fölött): ugyanúgy streamelve kerül a lap mappájába, mint az oldaltérképen (/api/folder-upload,
    // legfeljebb 4 GiB). A kép és a hang a vásznon médiadoboz (a mappában a saját nevén, mint a tallózóból választott
    // fájl), minden más dokumentumdoboz (letöltés). Kiterjesztés nélküli beillesztett kép csak 12 MiB-ig.
    if (pastedImage) throw Error("A beillesztett kép legfeljebb 12 MiB lehet.");
    if (blob.size > 4*1024*1024*1024) throw Error("A fájl legfeljebb 4 GiB lehet.");
    // A kép és a hang foglalt névnél sorszámot kap (`unique=1`, „név 2.png”): a kisebb médiának belső azonosítója van,
    // az is újra ráhúzható. A többi fájl a kisebbekhez hasonlóan foglalt névre nem töltődik fel.
    const media = mediaType(ext) && source != null;
    let stored = name.normalize("NFC");
    const response = await fetch("/api/folder-upload/" + path + "?name=" + encodeURIComponent(stored) + (media ? "&unique=1" : ""), {
      method: "POST", headers: {"Content-Type": "application/octet-stream", "X-CSRF-Token": csrf}, body: blob,
    });
    if (!response.ok) {
      const detail = await response.json().catch(() => ({}));
      throw Error(detail.reason || "A fájl feltöltése sikertelen (" + response.status + ").");
    }
    stored = (await response.json().catch(() => ({}))).name || stored;
    if (media) return sharedFileBox(stored, path, source);
    return {type: "document", file: {asset: stored, filename: stored, showFilename: true}, width: 260, height: 120};
  }
  const media = pastedImage ? "image" : mediaType(ext);
  if (media) {
    const mime = pastedImage ? blob.type : extensions[ext];
    const image = media === "image";
    let dimensions = {width: 320, height: 130};
    let filename;
    if (image) {
      const previewBlob = mime === "image/svg+xml" && blob.type !== mime ? blob.slice(0, blob.size, mime) : blob;
      const url = URL.createObjectURL(previewBlob);
      try {
        const preview = new Image();
        preview.src = url;
        await preview.decode();
        const width = preview.naturalWidth || 300, height = preview.naturalHeight || 150;
        const scale = 320 / Math.max(width, height);
        dimensions = {width: Math.max(64, Math.round(width * scale)),
          height: Math.max(40, Math.round(height * scale))};
      } catch { throw Error("A böngésző nem tudja megjeleníteni ezt a képet."); }
      finally { URL.revokeObjectURL(url); }
      filename = name.replace(/\.[^.]+$/, "").trim();
      if (!validImageStem(filename)) throw Error("Érvénytelen képfájlnév.");
    }
    const original = name.includes(".") ? name.split(".").pop() : "";
    const extension = extensions[original.toLowerCase()] === mime ? original : Object.keys(extensions).find(key => extensions[key] === mime);
    const mediaName = image ? filename + "." + extension : name;
    const upload = "/api/media/" + path + "?filename=" + encodeURIComponent(mediaName);
    const response = await fetch(upload, {method: "POST", headers: {"Content-Type": mime, "X-CSRF-Token": csrf}, body: blob});
    if (!response.ok) {
      const detail = await response.json().catch(() => ({}));
      throw Error(detail.reason || "A fájl feltöltése sikertelen (" + response.status + ").");
    }
    const {asset} = await response.json();
    const file = image ? {asset, filename, fileExtension: extension, showFilename: false} : {asset, filename: mediaName, showFilename: true};
    return {type: media, file, ...dimensions};
  }
  let bytes = new Uint8Array(await blob.arrayBuffer());
  const type = classify(name, bytes);
  if (rootType(type) !== "text") {
    const asset = await storeAttachment(blob, path, csrf, name);
    return {type, file: {asset, filename: name, showFilename: true}, width: 260, height: 120};
  }
  let upload = blob;
  if (ext === "json") {
    const formatted = formatJSON(new TextDecoder().decode(bytes));
    upload = new Blob([formatted], {type: "application/json"});
  }
  const asset = await storeAttachment(upload, path, csrf, name);
  return {type, file: {asset, filename: name, showFilename: true}, fontSize: 13, width: 340, height: 240};
}

export async function pngForClipboard(url) {
  const image = new Image();
  image.src = url;
  await image.decode();
  if (image.naturalWidth * image.naturalHeight > 32_000_000) throw Error("A kép túl nagy a PNG-átalakításhoz.");
  const canvas = document.createElement("canvas");
  canvas.width = image.naturalWidth;
  canvas.height = image.naturalHeight;
  canvas.getContext("2d").drawImage(image, 0, 0);
  return new Promise((resolve, reject) => canvas.toBlob(blob => blob ? resolve(blob) : reject(Error("A kép másolása sikertelen.")), "image/png"));
}

// Tallózóból választott, már feltöltött fájl doboza (nincs feltöltés). `sheet`: a tulajdonos lap útvonala.
export async function sharedFileBox(name, sheet, source, asset = name) {
  const ext = name.includes(".") ? name.split(".").pop() : "";
  const media = mediaType(ext);
  const url = source != null && (source === commonSource || source.startsWith(commonSource + "/"))
    ? fileURL("", {source, asset}) : assetURL(sheet, asset);
  if (media === "image") {
    const image = new Image();
    image.src = url;
    let dimensions = {width: 320, height: 200};
    try {
      await image.decode();
      const width = image.naturalWidth || 300, height = image.naturalHeight || 150, scale = 320 / Math.max(width, height);
      dimensions = {width: Math.max(64, Math.round(width * scale)), height: Math.max(40, Math.round(height * scale))};
    } catch { /* a méret alapértéken marad */ }
    return {type: media, file: {asset, source, filename: name.replace(/\.[^.]+$/, ""), fileExtension: ext, showFilename: false}, ...dimensions};
  }
  if (media) return {type: media, file: {asset, source, filename: name, showFilename: true}, width: 320, height: 130};
  const response = await fetch(url, {headers: {Range: "bytes=0-65535"}});
  if (!response.ok && response.status !== 206) throw Error("A fájl nem olvasható.");
  const type = classify(name, new Uint8Array(await response.arrayBuffer()));
  return rootType(type) === "text"
    ? {type, file: {asset: name, source, filename: name, showFilename: true}, fontSize: 13, width: 340, height: 240}
    : {type, file: {asset: name, source, filename: name, showFilename: true}, width: 260, height: 120};
}
