"""Bemutató csevegés és Log-bejegyzések a ThinkDemo projektbe (a projekt megírása után hívandó).

A csevegés a projekt `.chat.jsonl` fájlja (soronként egy üzenet), a Log a `.log/tickets/<id>.json` fájlokból áll; az
indexet a szerver első olvasáskor felépíti. A szereplők kitalált nevek (anna, bence, csilla, dani).
"""
import json, os, uuid
from datetime import datetime, timedelta, timezone

BASE = datetime(2026, 12, 1, 8, 30, tzinfo=timezone.utc)


def stamp(minutes):
    return (BASE + timedelta(minutes=minutes)).strftime("%Y-%m-%dT%H:%M:%SZ")


def ident(*parts):
    return uuid.uuid5(uuid.NAMESPACE_URL, "thinkdemo/" + "/".join(map(str, parts)))


CHAT = [
    ("anna", 0, "Sziasztok! Elkészült a ThinkDemo váza: a főlap a projekt lényegét meséli el, a Themes mappában minden témának saját lapja van."),
    ("bence", 6, "Megnéztem a Blueprint lapot: az üvegház-rendszer pont jó példa a csomópontokra és a feliratos nyilakra. 👍"),
    ("csilla", 11, "A Minimalist könyvterv nagyon tiszta. A Catppuccin kávés táblázatát kiegészítettem két sorral, a diagram magától frissült."),
    ("anna", 15, "@dani a Manual lapjaihoz kellene még egy kör ellenőrzés: minden gomb neve stimmel?"),
    ("dani", 22, "Megyek sorban: oldaltérkép, szerkesztő, Log. Ha eltérést látok, Log-bejegyzést nyitok róla."),
    ("bence", 40, "Tipp: a szerkesztőben a H az egész lapot a képernyőre igazítja, Ctrl + húzás dobozból új vonalat húz."),
    ("csilla", 63, "Előadás módban (bal alsó gomb) mindenki az én nézetemet követi – holnap ezzel mutatom be a csapatnak."),
    ("anna", 70, "Szuper! A bemutató végén a Test projekt lapjaira is linkeltem, ott minden funkciónak külön próbalapja van."),
]

# (szerző, perc, fajta, állapot, cím, szöveg, fontos, kitűzött, határidő, felelős, címzettek, hozzászólások, reakciók)
TICKETS = [
    ("anna", 5, "task", "open", "Manual: minden felület kommentálása",
     "Minden fő felülethez (oldaltérkép, szerkesztő, Log, csevegés, fájlok, admin) egy lap, a gombokra mutató nyilakkal és a "
     "gyorsbillentyűkkel. Kiindulás: @/manual/manual", True, True, "2026-12-10", "dani", ["dani"],
     [("dani", 30, "A szerkesztő és az oldaltérkép kész, a Log lapot most rajzolom."),
      ("anna", 45, "Köszi! A helyi menüről (jobb gomb a dobozon) is legyen egy kép.")], {"like": ["bence", "csilla"]}),
    ("bence", 12, "idea", "open", "Előadás-forgatókönyv a főlaphoz",
     "A ThinkDemo főlapjának szakaszait (1–6) érdemes előadás módban, sorban végigjárni. Jó lenne hozzá egy rövid "
     "forgatókönyv-doboz a lap alján: melyik szakasznál mit mondjunk.", False, False, None, None, [],
     [("csilla", 20, "+1, és a Themes lapokat a végén gyors körben.")], {"heart": ["anna"]}),
    ("csilla", 25, "bug", "done", "Catppuccin: a diagram tengelyfelirata túl halvány volt",
     "Sötét módban a tengelyfeliratok alig látszottak a kávés diagramon. @/themes/catppuccin", False, False, None, "csilla", [],
     [("csilla", 50, "Javítva: a paletta erősebb szövegszínt kapott.")], {"party": ["anna", "bence"]}),
    ("dani", 33, "question", "open", "Melyik témát használjuk a belső oktatáshoz?",
     "Blueprint (műszaki), WhiteBoard (kötetlen) vagy a ThinkDefault? Szavazzatok reakcióval!", False, False, None, None, ["anna", "bence", "csilla"],
     [("bence", 38, "WhiteBoard – a retro-lap is azzal készült, barátságos."),
      ("anna", 41, "Szerintem ThinkDefault, a Botanika palettával.")], {"wow": ["csilla"]}),
    ("anna", 52, "note", "approved", "Témák lapjai elkészültek",
     "Blueprint, Minimalist, NCurses, WhiteBoard, Catppuccin, Botanika és a LiquidGlass – mindegyik saját tartalommal. "
     "Áttekintés: @/themes/temak", False, False, None, None, [], [], {"like": ["bence", "csilla", "dani"]}),
    ("bence", 58, "warning", "inactive", "A teljesítménylapok nehezek régi gépen",
     "A Test projekt 1000 dobozos lapja (@/../test/perf/doboz-1000) régi laptopon lassabban nyílik. Csak mérésre való, nem "
     "bemutatóra.", False, False, None, None, [], [], None),
]


def write(root):
    project = os.path.join(root, "thinkdemo")
    with open(os.path.join(project, ".chat.jsonl"), "w", encoding="utf-8") as f:
        for i, (author, minute, text) in enumerate(CHAT):
            f.write(json.dumps({"id": str(ident("chat", i)), "author": author, "time": stamp(minute), "text": text},
                               ensure_ascii=False) + "\n")
    tickets = os.path.join(project, ".log", "tickets")
    os.makedirs(tickets, exist_ok=True)
    for number, spec in enumerate(TICKETS, 1):
        author, minute, kind, status, title, text, important, pinned, due, assignee, recipients, comments, reactions = spec
        tid = ident("ticket", number).hex
        history = [{"field": "created", "time": stamp(minute), "user": author}]
        notes = []
        for j, (who, at, body) in enumerate(comments):
            cid = str(ident("comment", number, j))
            notes.append({"id": cid, "author": who, "created": stamp(at), "text": body})
            history.append({"field": "comment", "time": stamp(at), "user": who, "to": cid})
        if status != "open":
            history.append({"field": "status", "time": stamp(minute + 60), "user": author, "from": "open", "to": status})
        last = max([minute] + [at for _, at, _ in comments] + ([minute + 60] if status != "open" else []))
        ticket = {"id": tid, "number": number, "kind": kind, "title": title, "text": text, "author": author,
                  "created": stamp(minute), "updated": stamp(last), "rev": number, "activity": len(history),
                  "lastActor": history[-1]["user"], "status": status, "important": important, "pinned": pinned,
                  "recipients": recipients, "comments": notes, "history": history}
        if due: ticket["due"] = due
        if assignee: ticket["assignee"] = assignee
        if reactions: ticket["reactions"] = reactions
        with open(os.path.join(tickets, tid + ".json"), "w", encoding="utf-8") as f:
            json.dump(ticket, f, ensure_ascii=False, sort_keys=True)
