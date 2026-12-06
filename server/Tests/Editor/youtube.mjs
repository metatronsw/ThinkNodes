// YouTube-videó felismerése a linkből (Public/youtube.js) – a közös esetek (Tests/Fixtures/youtube.json) a Swift-párral
// (Sources/ThinkRender/YouTube.swift, youtubeLinksMatchSharedFixtures) egyezően. Futtatás a server/ mappából: node Tests/Editor/youtube.mjs
import {assert, passed} from "./soft-assert.mjs";
import {readFileSync} from "node:fs";
import {youtubeEmbedURL, youtubeID, youtubeList, youtubeStart, youtubeThumbSize, youtubeThumbURL} from "../../Public/youtube.js";

const cases = JSON.parse(readFileSync("Tests/Fixtures/youtube.json", "utf8"));
assert.ok(cases.length >= 15);
for (const {url, id} of cases) assert.equal(youtubeID(url), id, url);
assert.equal(youtubeThumbSize(320, 180), "mq");
assert.equal(youtubeThumbSize(321, 180), "max");
assert.equal(youtubeThumbSize(200, 400), "max");
assert.equal(youtubeThumbURL("projekt/lap", "dQw4w9WgXcQ", 640, 360), "/api/youtube/projekt/lap?id=dQw4w9WgXcQ&size=max");
assert.ok(youtubeEmbedURL("dQw4w9WgXcQ").startsWith("https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ?"));
// Kezdési idő és lejátszási lista a linkből (TODO: t=, start=, list=).
assert.equal(youtubeStart("https://youtu.be/dQw4w9WgXcQ?t=90"), 90);
assert.equal(youtubeStart("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=1m30s"), 90);
assert.equal(youtubeStart("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=1h2m3s"), 3723);
assert.equal(youtubeStart("https://www.youtube.com/embed/dQw4w9WgXcQ?start=42"), 42);
assert.equal(youtubeStart("https://www.youtube.com/watch?v=dQw4w9WgXcQ#t=15s"), 15);
assert.equal(youtubeStart("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=abc"), 0);
assert.equal(youtubeList("https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PLx0sYbCqOb8TBPRdmBHs5Iftvv9TPboYG"), "PLx0sYbCqOb8TBPRdmBHs5Iftvv9TPboYG");
assert.equal(youtubeList("https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=<x>"), null);
const embed = youtubeEmbedURL("dQw4w9WgXcQ", "http://localhost:8888", "https://youtu.be/dQw4w9WgXcQ?t=90&list=PLabc");
assert.ok(embed.includes("&start=90") && embed.includes("&list=PLabc") && embed.includes("&enablejsapi=1"), embed);
passed("youtube.mjs: ok (" + cases.length + " eset)");
