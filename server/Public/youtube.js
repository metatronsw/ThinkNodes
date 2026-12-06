// YouTube-videó linkes dobozban (docs/node-types.md, link képesség): a külső link, ha YouTube-videóra mutat, a dobozon a
// videó bélyegképét és egy lejátszás gombot mutat; lejátszáskor a dobozban a YouTube beágyazott lejátszója fut (egyszerre
// csak egy). A Swift párja: Sources/ThinkRender/YouTube.swift (ugyanaz a felismerés és méretválasztás; közös esetek:
// Tests/Fixtures/youtube.json).

const idPattern = /^[A-Za-z0-9_-]{11}$/;

// A videó azonosítója a webcímből (youtube.com/watch?v=, youtu.be/, /shorts/, /embed/, /live/, /v/), különben null.
export function youtubeID(address) {
  let url;
  try { url = new URL(String(address ?? "").trim()); } catch { return null; }
  if (!/^https?:$/.test(url.protocol)) return null;
  const host = url.hostname.toLowerCase().replace(/^(www\.|m\.|music\.)/, "");
  let id = null;
  if (host === "youtu.be") id = url.pathname.split("/")[1];
  else if (host === "youtube.com" || host === "youtube-nocookie.com") {
    const parts = url.pathname.split("/").filter(Boolean);
    if (parts[0] === "watch") id = url.searchParams.get("v");
    else if (["shorts", "embed", "live", "v"].includes(parts[0])) id = parts[1];
  }
  return id && idPattern.test(id) ? id : null;
}

// A tárolt bélyegkép mérete a doboz méretéhez: "mq" (320 × 180) a kis dobozhoz, egyébként "max" (1280 × 720).
export function youtubeThumbSize(width, height) {
  return width <= 320 && height <= 180 ? "mq" : "max";
}

// A bélyegkép címe a szerveren (a lap mappájában tárolva, Server.swift /api/youtube).
export function youtubeThumbURL(path, id, width, height) {
  return "/api/youtube/" + path + "?id=" + id + "&size=" + youtubeThumbSize(width, height);
}

// A beágyazott lejátszó címe (adatvédelmi mód, automatikus indítás, a végén csak a csatorna videói). `origin` megadásakor
// a lejátszó üzenetekkel vezérelhető (enablejsapi): a közös lejátszás (editor.js receiveVideo) ezzel indít, állít meg, teker.
export const youtubeOrigin = "https://www.youtube-nocookie.com";
export function youtubeEmbedURL(id, origin) {
  return youtubeOrigin + "/embed/" + id + "?autoplay=1&rel=0&playsinline=1" + (origin ? "&enablejsapi=1&origin=" + encodeURIComponent(origin) : "");
}

// A lejátszó parancsa (IFrame Player API, postMessage): pl. playVideo, pauseVideo, seekTo [másodperc, true].
export function youtubeCommand(frame, func, args = []) {
  frame?.contentWindow?.postMessage(JSON.stringify({event: "command", func, args}), youtubeOrigin);
}

// Feliratkozás a lejátszó eseményeire (onReady, onStateChange, infoDelivery): a lejátszó ezután `id`-vel küldi őket.
export function youtubeListen(frame, id) {
  frame?.contentWindow?.postMessage(JSON.stringify({event: "listening", id, channel: "widget"}), youtubeOrigin);
}
