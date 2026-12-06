// A .web-próbák (chrome-web-update.mjs, chrome-web-folder.mjs) saját próbamappája a Test projektben (`test/webproba`;
// minden próba a Test projekt alatt, témánként külön mappában – AGENTS.md). Ha még nincs, a Test `liveweb` lapjából és
// két .web oldalából készül – azokat csak olvassa. A Test újragenerálása (make-demo.py) a próbamappát megtartja.
import {existsSync, mkdirSync, cpSync, readFileSync, writeFileSync} from "node:fs";

export const PROJECT = "test/webproba";
// A .web hivatkozása a projektben (a szerver `web=` paramétere és az oldaltérkép így várja): a próbamappa + név.
export const WEB = name => PROJECT.split("/").slice(1).concat(name).join("/");

export function ensureWebProject() {
  const projects = new URL("../../../projects/", import.meta.url), own = new URL(PROJECT + "/", projects);
  if (!existsSync(own)) {
    mkdirSync(own, {recursive: true});
    // A lap .web hivatkozásai a projekthez képest értendők: a próbamappában a mappa neve elé kerül.
    const sheet = JSON.parse(readFileSync(new URL("test/liveweb.thnode", projects), "utf8"));
    for (const node of sheet.nodes ?? []) if (node.link?.kind === "web") node.link.target = WEB(node.link.target);
    writeFileSync(new URL("liveweb.thnode", own), JSON.stringify(sheet, null, 1));
    for (const web of ["elo-oldal.web", "statikus.web"]) cpSync(new URL("test/" + web, projects), new URL(web, own), {recursive: true});
    writeFileSync(new URL(".settings.json", own), JSON.stringify({title: "Web-frissítés próba"}, null, 2) + "\n");
  }
  return own;
}
