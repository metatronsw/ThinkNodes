// Szkriptes .web jóváhagyás-próba a szerkesztő oldalán (chrome-web-scripts.mjs; docs/web-plan.md C) rész). Kifejezés,
// amely ígéretet ad: {before, after}. A `web-live` projekt `js-proba.web` oldala jóváhagyás előtt (csak a híd fut), majd
// a szerkesztő API-ján át jóváhagyva (a .web saját szkriptjei futnak, a `../` szkript nem). Tesztmódú szerver kell
// (minden munkamenet adminisztrátor-tesztelő).
(async () => {
  const live = await import("/web-live.js");
  const states = {};
  const frames = live.liveFrames({onState: (id, state) => { states[id] = state; }});
  const markers = ["inline-ran", "file-ran", "handler-ran", "eval-ran", "outside-ran"];
  const run = async id => {
    const frame = document.createElement("iframe");
    for (const [name, value] of Object.entries(live.frameAttributes)) frame.setAttribute(name, value);
    Object.assign(frame.style, {position: "fixed", left: "0", top: "0", width: "400px", height: "600px", opacity: "0.01", pointerEvents: "none"});
    frame.src = "/test/web-live/js-proba.web/";
    document.body.appendChild(frame);
    frames.attach(id, frame);
    for (let i = 0; i < 100 && states[id] !== "ready" && states[id] !== "failed"; i++) await new Promise(r => setTimeout(r, 100));
    await new Promise(r => setTimeout(r, 500));
    const readyState = states[id];
    const captured = await frames.request(id, "capture", "captured", {}, 8000);
    frames.attach(id, null);
    frame.remove();
    const markup = captured?.markup ?? "";
    return {state: readyState, bridge: !!captured, static: markup.includes("static-ok"),
            ran: markers.filter(marker => markup.includes(marker))};
  };
  const before = await run("before");
  const csrf = document.querySelector("#editor").dataset.csrf;
  const response = await fetch("/api/web-approve/test/web-live/web-live", {method: "POST",
    headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({reference: "web-live/js-proba.web"})});
  const approval = {status: response.status, body: await response.text()};
  const after = await run("after");
  return {before, approval, after};
})()
