// Az útmutató (Public/utmutato.html) a docs/hotkeys.json-ból és a docs/guide.template.html-ből készül
// (tools/generate-guide.py): a kézzel szerkesztett HTML és a JSON ne térjen el. Futtatás a server/ mappából:
// node Tests/Editor/guide.mjs
import {assert, passed} from "./soft-assert.mjs";
import {spawnSync} from "node:child_process";

const run = spawnSync("python3", ["tools/generate-guide.py", "--check"], {encoding: "utf8"});
assert.equal(run.status, 0, (run.stdout + run.stderr).trim() || "a generátor nem futott");
passed("guide: rendben");
