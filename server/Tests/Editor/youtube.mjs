// YouTube-videó felismerése a linkből (Public/youtube.js) – a közös esetek (Tests/Fixtures/youtube.json) a Swift-párral
// (Sources/ThinkRender/YouTube.swift, youtubeLinksMatchSharedFixtures) egyezően. Futtatás a server/ mappából: node Tests/Editor/youtube.mjs
import {assert, passed} from "./soft-assert.mjs";
import {readFileSync} from "node:fs";
import {youtubeEmbedURL, youtubeID, youtubeThumbSize, youtubeThumbURL} from "../../Public/youtube.js";

const cases = JSON.parse(readFileSync("Tests/Fixtures/youtube.json", "utf8"));
assert.ok(cases.length >= 15);
for (const {url, id} of cases) assert.equal(youtubeID(url), id, url);
assert.equal(youtubeThumbSize(320, 180), "mq");
assert.equal(youtubeThumbSize(321, 180), "max");
assert.equal(youtubeThumbSize(200, 400), "max");
assert.equal(youtubeThumbURL("projekt/lap", "dQw4w9WgXcQ", 640, 360), "/api/youtube/projekt/lap?id=dQw4w9WgXcQ&size=max");
assert.ok(youtubeEmbedURL("dQw4w9WgXcQ").startsWith("https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ?"));
passed("youtube.mjs: ok (" + cases.length + " eset)");
