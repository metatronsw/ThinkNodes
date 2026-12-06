// Homokozó-próba a szerkesztő oldalán (safari-web-sandbox.py, chrome-web-sandbox.mjs; docs/web-plan.md). Kifejezés,
// amely ígéretet ad: {probe, navigation}. A .web ablakok a szerkesztő attribútumaival (web-live.js frameAttributes) és
// betöltésfigyelőjével (liveFrames.attach → escaped) nyílnak, a `web-live` projekt két próbaoldalával.
(async () => {
  const live = await import("/web-live.js");
  const states = {};
  const frames = live.liveFrames({onState: (id, state) => { states[id] = state; }});
  const open = (id, src) => {
    const frame = document.createElement("iframe");
    for (const [name, value] of Object.entries(live.frameAttributes)) frame.setAttribute(name, value);
    Object.assign(frame.style, {position: "fixed", left: "0", top: "0", width: "320px", height: "200px", opacity: "0.01", pointerEvents: "none"});
    frame.src = src;
    document.body.appendChild(frame);
    frames.attach(id, frame);
    return frame;
  };
  const probe = new Promise(resolve => {
    addEventListener("message", event => { if (event.data?.sandboxProbe) resolve(event.data.sandboxProbe); });
    setTimeout(() => resolve(null), 12000);
  });
  open("probe", "/test/web-live/sandbox-proba.web/");
  const targets = ["/", "/test/web-live/?map", "/admin", "/utmutato.html", "/editor.js", "/test/web-live/statikus.web/"];
  const navigation = targets.map((target, index) => ({target, frame: open("nav" + index, "/test/web-live/sandbox-nav.web/#" + encodeURIComponent(target))}));
  const result = {probe: await probe};
  await new Promise(resolve => setTimeout(resolve, 2500));
  result.navigation = navigation.map(({target, frame}, index) => {
    let href;
    try { href = frame.contentWindow.location.href; } catch { href = "nem olvasható"; }
    return {target, href, state: states["nav" + index]};
  });
  return result;
})()
