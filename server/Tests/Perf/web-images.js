// .web közös kép próba a szerkesztő oldalán (chrome-web-images.mjs; docs/web-kepek-plan.md). Kifejezés, amely ígéretet
// ad. `window.__webImagesStep`: "capture" – a `kozos-kep.web` képe rejtett ablakból (a `../kozos/kep.png` beágyazva,
// nincs hiány), és ugyanez lejárt bérlettel (a hiány átmeneti: `missing`); "version" – az oldal változata; "stored" – a
// szerkesztő saját előnézete a böngésző tárában (csak teljes kép kerül oda).
(async () => {
  const step = window.__webImagesStep;
  const state = async () => (await (await fetch("/test/web-live/kozos-kep.web/_tn-preview?w=304&h=200&state=1", {cache: "no-store"})).json()).page;
  if (step === "version") return {page: await state()};
  if (step === "stored") {
    const db = await new Promise(resolve => { const request = indexedDB.open("thinknodes-web-previews", 1); request.onsuccess = () => resolve(request.result); request.onerror = () => resolve(null); });
    if (!db) return {keys: []};
    const keys = await new Promise(resolve => { const request = db.transaction("images").objectStore("images").getAllKeys(); request.onsuccess = () => resolve(request.result); request.onerror = () => resolve([]); });
    db.close();
    return {page: await state(), keys: keys.filter(key => String(key).includes("kozos-kep.web"))};
  }
  const live = await import("/web-live.js"), snapshot = await import("/web-snapshot.js");
  const states = {};
  const frames = live.liveFrames({onState: (id, value) => { states[id] = value; }});
  const frame = document.createElement("iframe");
  for (const [name, value] of Object.entries(live.frameAttributes)) frame.setAttribute(name, value);
  Object.assign(frame.style, {position: "fixed", left: "0", top: "0", width: "400px", height: "300px", opacity: "0.01", pointerEvents: "none"});
  frame.src = "/test/web-live/kozos-kep.web/";
  document.body.appendChild(frame);
  frames.attach("kep", frame);
  for (let i = 0; i < 100 && states.kep !== "ready" && states.kep !== "failed"; i++) await new Promise(r => setTimeout(r, 100));
  await new Promise(r => setTimeout(r, 400));
  const ready = states.kep;
  const captured = await frames.request("kep", "capture", "captured", {}, 8000);
  frames.attach("kep", null);
  frame.remove();
  if (!captured || captured.error) return {error: captured?.error ?? "nincs válasz", state: ready};
  const whole = await snapshot.selfContained(captured, {project: "test"});
  // Lejárt bérlet: a bérlet azonosítója helyett mindenhol (alap, jelölés, stílusok) egy ismeretlen.
  const lease = captured.base.match(/_tn-assets\/([0-9A-Fa-f-]{36})\//)?.[1];
  const stale = lease ? JSON.parse(JSON.stringify(captured).replaceAll(lease, crypto.randomUUID().toUpperCase())) : captured;
  const broken = await snapshot.selfContained(stale, {project: "test"});
  return {state: ready, leased: /_tn-assets\/[0-9A-Fa-f-]{36}\//.test(captured.base),
    whole: {resources: whole.resources, missing: whole.missing, embedded: whole.svg.includes("data:image/png")},
    stale: {changed: stale.base !== captured.base, resources: broken.resources, missing: broken.missing, embedded: broken.svg.includes("data:image/png")}};
})()
