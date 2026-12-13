// Virtuális résztvevő a közös szerkesztés terheléses és konvergencia-próbáihoz (docs/szinkron-modositasok-plan.md,
// 0. fázis): böngésző nélkül megnyit egy lapot, jelen van (hosszú lekérdezés + WebSocket), kijelöl, dobozt mozgat és
// ment – ugyanazzal a hálózati forgalommal, mint a szerkesztő, és ugyanazzal a különbség-kóddal (Public/sheet-patch.js).
// Méri a forgalmat (bájt, fajtánként) és a körútidőket. Tesztmódban (`run.sh --test`) minden példány külön „TesterN”;
// fiókkal: TN_USER és TN_PASSWORD környezeti változó (a jelszót a futtató adja meg, a szkript nem tárolja).
import {applyPatch, decodePatch, diffSheet, emptyPatch, encodePatch, printDifference, printHash, sameContent, sheetPrint} from "../../Public/sheet-patch.js";
import {decodeWorksheet, encodeWorksheet} from "../../Public/worksheet-json.js";
import {longFrame, shortFrame} from "../../Public/frame-keys.js";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const copy = value => JSON.parse(JSON.stringify(value));
const hex = bytes => Array.from(crypto.getRandomValues(new Uint8Array(bytes)), b => b.toString(16).padStart(2, "0")).join("");

export class VirtualClient {
  // `sync`: "patch" (alap: a mentés különbségként megy fel, más mentése különbségként érkezik) vagy "full" (a régi út:
  // a teljes lap megy fel, és minden változásnál teljes letöltés).
  // `upload`: "patch" vagy "full" (alapból a `sync` szerint); "full" a `sync: "patch"` mellett a 2. fázis állapota
  // (más mentése különbségként érkezik, a saját mentés teljes lapként megy fel).
  constructor(base, sheet, {rate = 100, sync = "patch", upload = sync, timeout = 20000} = {}) {
    Object.assign(this, {base, sheet, rate, sync, upload, timeout});
    this.cookies = new Map();
    this.client = hex(16);
    this.stats = {sent: {}, received: {}, count: {}, times: {select: [], save: []}};
    this.queue = Promise.resolve();
    this.participants = [];
    this.holdSeq = 0;
    this.closed = false;
  }
  count(name, amount = 1) { this.stats.count[name] = (this.stats.count[name] ?? 0) + amount; }
  bytes(direction, kind, amount) { this.stats[direction][kind] = (this.stats[direction][kind] ?? 0) + amount; }
  get cookie() { return [...this.cookies].map(([name, value]) => name + "=" + value).join("; "); }
  takeCookies(response) {
    for (const line of response.headers.getSetCookie?.() ?? []) {
      const [pair] = line.split(";"), at = pair.indexOf("=");
      this.cookies.set(pair.slice(0, at).trim(), pair.slice(at + 1).trim());
    }
  }
  // Oldal letöltése az átirányítások követésével (a munkamenet sütije közben érkezik).
  async page(address, options = {}) {
    let url = new URL(address, this.base);
    for (let hop = 0; hop < 8; hop++) {
      const response = await fetch(url, {...options, redirect: "manual", headers: {...options.headers, Cookie: this.cookie}});
      this.takeCookies(response);
      const location = response.headers.get("location");
      if (response.status >= 300 && response.status < 400 && location) { url = new URL(location, url); options = {}; continue; }
      return {response, text: await response.text()};
    }
    throw new Error("Túl sok átirányítás: " + address);
  }
  async request(kind, method, address, body, headers = {}) {
    const text = body == null ? null : JSON.stringify(body);
    if (text) this.bytes("sent", kind, Buffer.byteLength(text));
    const response = await fetch(new URL(address, this.base), {method, body: text, signal: AbortSignal.timeout(this.timeout),
      headers: {...(text ? {"Content-Type": "application/json"} : {}), Cookie: this.cookie, "X-CSRF-Token": this.csrf,
        "X-Worksheet-Client": this.client, ...headers}});
    const answer = await response.text();
    this.bytes("received", kind, Buffer.byteLength(answer));
    this.count(kind);
    let json = null;
    try { json = answer ? JSON.parse(answer) : null; } catch {}
    return {status: response.status, json};
  }
  enqueue(task) {
    const next = this.queue.then(task);
    this.queue = next.catch(() => {});
    return next;
  }

  async open() {
    if (process.env.TN_USER) {
      const login = await this.page("/login");
      const token = /name="csrf" value="([^"]+)"/.exec(login.text)?.[1];
      await this.page("/login", {method: "POST", headers: {"Content-Type": "application/x-www-form-urlencoded"},
        body: new URLSearchParams({name: process.env.TN_USER, password: process.env.TN_PASSWORD ?? "", csrf: token ?? ""}).toString()});
    }
    const {response, text} = await this.page("/open?path=" + this.sheet.split("/").map(encodeURIComponent).join("/"));
    const editor = /<main id="editor"[^>]*>/.exec(text)?.[0];
    if (!response.ok || !editor) throw new Error("A szerkesztő nem nyílt meg (" + response.status + "): " + this.sheet);
    if (/data-readonly="true"/.test(editor)) throw new Error("A lap csak olvasható ennek a résztvevőnek: " + this.sheet);
    this.csrf = /data-csrf="([^"]+)"/.exec(editor)[1];
    // A lap kifejezett címe a kérésből, nem az oldalból: a mappa címére átirányított megnyitás (főlap) más lapot adhat,
    // ha közben a mappa főlapja megváltozott (rögzített létrehozási idő nélküli próbalapoknál a fájl ideje dönt).
    this.path = this.sheet.split("/").map(encodeURIComponent).join("/");
    if (/data-path="([^"]+)"/.exec(editor)?.[1] !== this.path) this.count("más lap nyílt meg (főlap-váltás)");
    await this.download();
    const state = await this.presence("poll", {editing: true, away: false});
    this.takeState(state.json);
    this.polling = this.pollLoop();
    this.openSocket();
    return this;
  }
  async download() {
    const {status, json} = await this.request("lap letöltése", "GET", "/api/worksheet/" + this.path);
    if (status !== 200) throw new Error("A lap nem tölthető le: " + status);
    const latest = decodeWorksheet(json);
    if (!this.baseline || latest.revision > this.baseline.revision) this.baseline = latest;
  }
  presence(action, fields = {}) { return this.request("jelenlét", "POST", "/api/presence/" + this.path, {action, ...fields}); }
  takeState(state) {
    if (!state) return;
    this.version = state.version;
    // A WebSocketen már megkapott újabb foglalásokat (`hold` keret) a régebbi állapot nem írja felül (3b fázis).
    const stale = state.holds < this.holdSeq, known = new Map(this.participants.map(p => [p.id, p]));
    this.participants = (state.participants ?? []).map(p => stale && !p.mine && known.has(p.id) ? {...p, node: known.get(p.id).node} : p);
    if (!stale && state.holds != null) this.holdSeq = state.holds;
    this.mine = this.participants.find(p => p.mine);
    if (state.revision > this.baseline.revision) this.enqueue(() => state.revision > this.baseline.revision ? this.catchUp() : null).catch(() => {});
  }
  async pollLoop() {
    while (!this.closed) {
      try {
        const {status, json} = await this.request("jelenlét", "POST", "/api/presence/" + this.path,
          {action: "poll", since: this.version, editing: true, away: false, ...this.syncFields()});
        if (this.closed) return;
        if (status === 200) { this.takeState(json); await this.takeSync(json); this.openSocket(); }
        else { this.count("lekérdezési hiba"); await sleep(1000); this.version = undefined; }
      } catch { if (!this.closed) { this.count("lekérdezési hiba"); await sleep(1000); this.version = undefined; } }
    }
  }
  // Szinkronellenőrzés (8. fázis), mint a szerkesztőben: a lekérdezés viszi a nyugtázott lap sorszámát és kódját;
  // eltérésnél (`drift`) a teljes lap letöltődik, és a következő kérés jelenti, mi tért el.
  syncFields() {
    const fields = {};
    if (this.healed) { fields.healed = this.healed; this.healed = null; }
    if (this.checking !== false && this.sync !== "full") {
      const code = sheetPrint(this.baseline).code;
      // Amíg a lap kódja az, amit a szerver egyezőnek talált, nem megy újra.
      if (this.syncOk?.revision !== this.baseline.revision || this.syncOk.code !== code) {
        fields.check = {revision: this.baseline.revision, code};
        this.count("szinkronellenőrzés: küldve");
      }
    }
    return fields;
  }
  async takeSync(state) {
    if (state?.drift != null) await this.heal(state.drift);
    else if (state?.synced && (state.synced.revision !== this.syncOk?.revision || state.synced.code !== this.syncOk.code)) { this.syncOk = state.synced; this.strikes = 0; this.count("szinkronellenőrzés: egyezik"); }
  }
  heal(revision) {
    return this.enqueue(async () => {
      if (this.checking === false || this.baseline.revision !== revision) return;
      const before = sheetPrint(this.baseline);
      const {status, json} = await this.request("lap letöltése", "GET", "/api/worksheet/" + this.path);
      if (status !== 200) return;
      const latest = decodeWorksheet(json);
      if (latest.revision < this.baseline.revision) return;
      const fresh = sheetPrint(latest);
      this.baseline = latest;
      if (latest.revision !== revision) this.healed = {revision, kind: "moved"};
      else if (fresh.code === before.code) { this.checking = false; this.healed = {revision, kind: "codec"}; }
      else {
        const {nodes, edges, sheet, order} = printDifference(before, fresh);
        this.healed = {revision, kind: "drift", nodes: nodes.slice(0, 20), edges: edges.slice(0, 20), sheet: sheet || undefined, order: order || undefined};
      }
      this.strikes = (this.strikes ?? 0) + 1;
      if (this.strikes >= 3 && this.checking !== false) { this.checking = false; this.healed = {revision, kind: "repeat"}; }
      this.lastHealed = this.healed;
      this.count("szinkroneltérés: " + (this.healed.kind === "drift" ? "javítva" : this.healed.kind === "codec" ? "a kódolók nem egyeznek" : this.healed.kind === "repeat" ? "ismétlődik, kikapcsolva" : "a lap közben változott"));
    }).catch(() => this.count("javítási hiba"));
  }
  // Azonnali ellenőrzés (várakozás nélküli lekérdezés): "synced" | "drift" | "unknown". Eltérésnél javít is.
  async verify() {
    await this.queue;
    const revision = this.baseline.revision;
    const {status, json} = await this.presence("poll", {editing: true, away: false, ...this.syncFields()});
    if (status !== 200) return "unknown";
    this.takeState(json);
    await this.takeSync(json);
    return json.drift === revision ? "drift" : this.syncOk?.revision === revision && this.syncOk.code === sheetPrint(this.baseline).code ? "synced" : "unknown";
  }

  openSocket() {
    if (this.socket || this.closed) return;
    const url = new URL("/api/motion/" + this.path, this.base);
    url.protocol = url.protocol === "https:" ? "wss:" : "ws:";
    const socket = this.socket = new WebSocket(url);
    socket.onopen = () => socket.send(this.client);
    socket.onmessage = event => {
      const frame = longFrame(JSON.parse(event.data));
      const kind = frame.patch ? "WebSocket: különbség" : frame.hold ? "WebSocket: foglalás" : frame.cursor ? "WebSocket: kurzor" : frame.typing ? "WebSocket: gépelés" : frame.delta || frame.node ? "WebSocket: mozgás" : "WebSocket: egyéb";
      this.bytes("received", kind, Buffer.byteLength(event.data));
      this.count(kind);
      if (frame.patch) this.receivePatch(frame.patch);
      else if (frame.hold && frame.seq >= this.holdSeq) {
        this.holdSeq = frame.seq;
        this.participants = this.participants.map(p => p.id === frame.hold && !p.mine ? {...p, node: frame.node ?? null} : p);
      }
    };
    socket.onclose = () => { if (this.socket === socket) { this.socket = null; this.count("WebSocket bezárult"); } };
    socket.onerror = () => {};
  }
  send(kind, frame) {
    if (this.socket?.readyState !== 1) return false;
    const text = JSON.stringify(shortFrame(frame));
    this.bytes("sent", kind, Buffer.byteLength(text));
    this.socket.send(text);
    return true;
  }
  // Gépelt szöveg élő kerete (nem mentés): a fogott doboz `key` mezőjének eltérése a nyugtázott (mentett) szövegtől.
  typing(node, key, value) {
    const before = this.baseline.nodes.find(item => item.id === node)?.[key] ?? "";
    let start = 0;
    while (start < before.length && start < value.length && before[start] === value[start]) start++;
    return this.send("WebSocket: gépelés", {typing: true, node, key, at: start, cut: before.length - start, add: value.slice(start),
      size: before.length, sum: printHash(before)});
  }
  adoptPatch(patch) {
    if (patch.from !== this.baseline.revision) return false;
    const latest = applyPatch(this.baseline, decodePatch(patch));
    latest.revision = patch.rev;
    this.baseline = latest;
    this.count("alkalmazott különbség");
    return true;
  }
  // Pótlás: a szobanaplóból (csak a különbségek), vagy ha az nem ér vissza addig, a teljes lap.
  async catchUp() {
    if (this.sync !== "full") {
      const {status, json} = await this.request("pótlás", "GET", "/api/worksheet-changes/" + this.path + "?since=" + this.baseline.revision);
      if (status === 200) {
        for (const patch of json.patches) this.adoptPatch(patch);
        if (this.baseline.revision >= json.revision) return;
      }
    }
    await this.download();
  }
  receivePatch(patch) {
    this.enqueue(async () => {
      if (patch.rev <= this.baseline.revision) return;
      if (this.sync === "full" || !this.adoptPatch(patch)) await this.catchUp();
    }).catch(() => this.count("pótlási hiba"));
  }

  // Kijelölés (foglalás): true, ha megkaptuk. A körútidő a kattintás és a szerver válasza között.
  async select(node) {
    const start = performance.now();
    const {status, json} = await this.presence("select", {node});
    this.stats.times.select.push(performance.now() - start);
    if (status === 200) { this.takeState(json); return true; }
    this.count(status === 423 ? "foglalt doboz" : "kijelölési hiba");
    return false;
  }
  // Mentés: a `change(lap)` a nyugtázott lap másolatán dolgozik; sorszám-ütközésnél (412) pótlás után újra lefut.
  // Alapból különbségként megy fel (3. fázis); a szerver objektumonként dönt, az elutasított objektum a szerver
  // állapotán marad (a visszatérési érték ekkor false). `sync: "full"`: a teljes lap megy (PUT).
  save(change) {
    return this.enqueue(async () => {
      for (let attempt = 0; attempt < 5; attempt++) {
        const board = copy(this.baseline);
        if (change(board) === false) return false;
        const start = performance.now();
        let status, json;
        if (this.upload !== "full") {
          const patch = diffSheet(this.baseline, board);
          if (emptyPatch(patch)) return false;
          const body = encodePatch({...patch, id: hex(12), base: this.baseline.revision});
          // Időtúllépés vagy megszakadt kapcsolat: ugyanaz a különbség megy újra, ugyanazzal az azonosítóval.
          for (let resend = 0; ; resend++) {
            try { ({status, json} = await this.request("mentés", "POST", "/api/worksheet-patch/" + this.path, body)); break; }
            catch (error) { this.count("újraküldött mentés"); if (resend >= 4) throw error; await sleep(300); }
          }
          this.stats.times.save.push(performance.now() - start);
          if (status === 200) {
            if (json.sheet) this.baseline = decodeWorksheet(json.sheet);
            for (const item of json.patches ?? []) if (item.rev > this.baseline.revision) this.adoptPatch(item);
            if (this.baseline.revision < json.revision) await this.download();
            const rejected = json.rejected ? (json.rejected.nodes?.length ?? 0) + (json.rejected.edges?.length ?? 0) : 0;
            if (rejected) this.count("elutasított objektum", rejected);
            return !rejected;
          }
        } else {
          ({status, json} = await this.request("mentés", "PUT", "/api/worksheet/" + this.path, encodeWorksheet(board),
            {"If-Match": '"' + this.baseline.revision + '"'}));
          this.stats.times.save.push(performance.now() - start);
          if (status === 200) { this.baseline = decodeWorksheet(json); return true; }
        }
        if (status === 412) { this.count("sorszám-ütközés (412)"); await this.catchUp(); continue; }
        this.count(status === 423 ? "mentés foglalt dobozon (423)" : "mentési hiba " + status);
        if (status === 409) { await this.presence("poll", {editing: true, away: false}); continue; }
        return false;
      }
      this.count("feladott mentés");
      return false;
    });
  }
  // Doboz megfogása, húzása `steps` lépésben (a küldés ütemében, a WebSocketen) és letétele (mentés), majd elengedés.
  async drag(node, dx, dy, steps = 5) {
    if (!await this.select(node)) return false;
    for (let step = 1; step <= steps; step++) {
      this.send("WebSocket: mozgás", {node, revision: this.baseline.revision, delta: {x: dx * step / steps, y: dy * step / steps}});
      await sleep(this.rate);
    }
    const saved = await this.save(board => {
      const target = board.nodes.find(item => item.id === node);
      if (!target) return false;
      target.position = {x: target.position.x + dx, y: target.position.y + dy};
    });
    this.send("WebSocket: mozgás", {node, revision: this.baseline.revision});
    await this.select(null);
    return saved;
  }
  // A mások által éppen nem fogott dobozok (a szabad mozgatáshoz).
  freeNodes() {
    const taken = new Set(this.participants.filter(p => !p.mine && p.node).map(p => p.node));
    return this.baseline.nodes.filter(node => !taken.has(node.id) && node.type === "box" && !node.locked);
  }
  // Megvárja, hogy a sorban álló műveletek lefussanak, és a résztvevő utolérje a szervert (legfeljebb `limit` ms-ig).
  async settle(revision, limit = 15000) {
    const until = Date.now() + limit;
    while (Date.now() < until) {
      await this.queue;
      if (revision == null || this.baseline.revision >= revision) return true;
      await sleep(100);
    }
    return false;
  }
  // Egyezik-e a résztvevő nyugtázott lapja a megadott (a szerverről frissen letöltött) lappal.
  matches(sheet) { return this.baseline.revision === sheet.revision && sameContent(encodeWorksheet(this.baseline), encodeWorksheet(sheet)); }
  async close() {
    this.closed = true;
    try { await this.presence("leave"); } catch {}
    this.socket?.close();
  }
}

// Összesítés: átlag, 95%-os érték, legnagyobb (ms).
export function timing(values) {
  if (!values.length) return {count: 0};
  const sorted = [...values].sort((a, b) => a - b), round = value => Math.round(value * 10) / 10;
  return {count: sorted.length, avg: round(sorted.reduce((sum, value) => sum + value, 0) / sorted.length),
    p95: round(sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * 0.95))]), max: round(sorted.at(-1))};
}
