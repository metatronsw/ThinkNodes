"""ThinkDemo projekt: bemutató (ThinkDefault), Themes mappa (témánként egy lap), Manual mappa (manual.py)."""
import json, math, os, shutil
from lib import Project, table
import assets

D = "/thinkdemo"


# ---------------------------------------------------------------- bemutató
def presentation(f):
    logo = f.add_file("ThinkNodes-logó.svg", assets.logo_svg(), media=True)
    s = f.sheet("thinkdemo", "ThinkDemo – gondolkodj gráfban",
                text="Bemutató: mi a ThinkNodes, hogyan működik, és mire jó a gráf alapú gondolkodás. Görgess lefelé: a lap fentről lefelé olvasható, mint egy diasor.")
    # 0. nyitány
    s.file("logo", "image", logo, "ThinkNodes-logó.svg", 160, 120, 260, 260, show=False, elevated=True)
    s.box("hero", 900, 120, 1080, 260, "# ThinkNodes\n\n**Gondolkodj gráfban.** Közös, végtelen vászon, ahol az ötletek **dobozok**, a kapcsolatok **nyilak**, és minden fájl – kép, hang, kód, táblázat, weboldal – ott él, ahol a gondolat.",
          fill=4, textCol=0, fs=22, elevated=True, align="left")
    s.box("scroll", 900, 330, 300, 44, "*görgess lefelé* ↓", fill=2, backgroundMode="free", fs=15, animation="hop")

    # 1. három pillér
    y = 760
    s.box("t1", 800, y - 230, 1200, 90, "## 1. Mi a ThinkNodes?", fill=2, backgroundMode="free", fs=26)
    s.box("core", 800, y, 230, 230, "**ThinkNodes**\nötletvászon", fill=15, textCol=0, shape="ellipse", fs=20, elevated=True, animation="pulse")
    pillars = [("p-canvas", -60, "### Vászon\n\nVégtelen, nagyítható felület. Dobozok, formák, konténerek, 6 vonaltípus, csomópontok, markdown szöveg.", 9, 4),
               ("p-team", 800, "### Együtt\n\nÉlő közös szerkesztés: látod, ki mit jelöl ki. Chat, Log (ticketek), mentett állapotok, előadás követése.", 10, 5),
               ("p-files", 1660, "### Fájlok\n\nMinden fájl a vásznon él: kép, hang, PDF, kód színezve, táblázat képletekkel, grafikon, élő weboldal.", 20, 16)]
    for id, x, text, fill, color in pillars:
        py = y + 330 if x == 800 else y
        s.box(id, x, py, 420, None, text, fill=fill, align="left", fs=16)
        s.wire("core", id, type="arc" if x != 800 else "straight", color=color, size=2, animated=True)

    # 2. miért gráf
    y = 1650
    s.box("t2", 800, y - 230, 1200, 90, "## 2. Miért gráf?", fill=2, backgroundMode="free", fs=26)
    s.box("list", 60, y + 60, 420, 360, "### Lista\n\n1. Lassú a betöltés\n2. Sok kép a lapon\n3. Gyorsítótár kell\n4. Mérés: Chrome-ban\n5. Döntés: bélyegképek\n\n*A sorrend megvan – a viszonyok elvesznek.*", fill=8, align="left", vAlign="top")
    s.box("arrow-vs", 380 + 200, y + 60, 120, 60, "**→**", fill=2, backgroundMode="free", fs=30)
    g = [("g-prob", 900, y - 60, "**Lassú a betöltés**", 7, 0), ("g-cause", 820, y + 170, "Sok kép a lapon", 18, 1),
         ("g-meas", 1260, y - 60, "Mérés Chrome-ban", 9, 1), ("g-idea", 1260, y + 170, "Gyorsítótár", 10, 1),
         ("g-dec", 1600, y + 60, "**Döntés:**\nbélyegképek", 5, 0)]
    for id, x, yy, text, fill, ink in g:
        s.box(id, x, yy, 220, 90, text, fill=fill, textCol=ink)
    s.wire("g-cause", "g-prob", label="okozza", color=7)
    s.wire("g-meas", "g-prob", label="igazolja", color=4, type="sCurve", appearance="dashed")
    s.wire("g-idea", "g-cause", label="kezeli", color=5)
    s.wire("g-meas", "g-dec", color=3, type="arc")
    s.wire("g-idea", "g-dec", color=3, type="arc")
    s.note("n-graph", 1260, y + 380, 800, "A gráfban a **kapcsolatnak is jelentése van**: *okozza*, *igazolja*, *kezeli*. A nyíl iránya, típusa és színe hordozza azt, amit a lista elhallgat. A gondolkodás láthatóvá válik – és mások is hozzá tudnak kapcsolódni.", ["g-dec"], fill=18, fs=16)

    # 3. hogyan működik
    y = 2700
    s.box("t3", 800, y - 260, 1200, 90, "## 3. Hogyan működik?", fill=2, backgroundMode="free", fs=26)
    s.box("c-client", 120, y + 60, 520, 460, "### Böngésző", fill=9, align="left", vAlign="top", container=True)
    s.box("c-ed", 120, y + 60, 380, 90, "**Szerkesztő**\nVue 3 · SVG vászon · D3 nagyítás", fill=2, fs=15, parent="c-client")
    s.box("c-map", 120, y + 200, 380, 90, "**Oldaltérkép**\nszerveroldali HTML, JS nélkül is", fill=2, fs=15, parent="c-client")
    s.box("c-server", 900, y + 60, 520, 460, "### Vapor szerver (Swift)", fill=15, textCol=0, align="left", vAlign="top", container=True)
    s.box("s-sync", 900, y + 30, 380, 80, "**Élő szinkron**\nWebSocket, jelenlét, zárolás", fill=2, fs=15, parent="c-server")
    s.box("s-render", 900, y + 150, 380, 80, "**Rajzolás**\ntiszta SVG, bélyegkép (librsvg)", fill=2, fs=15, parent="c-server")
    s.box("s-files", 900, y + 270, 380, 80, "**Fájlkezelés**\nfeltöltés, lomtár, ZIP-csomag", fill=2, fs=15, parent="c-server")
    s.box("c-disk", 1680, y + 60, 460, 460, "### Projektmappa", fill=18, align="left", vAlign="top", container=True)
    s.box("d-thnode", 1680, y + 30, 340, 80, "`lap.thnode`\nJSON: dobozok és vonalak", fill=2, fs=15, parent="c-disk")
    s.box("d-files", 1680, y + 150, 340, 80, "képek, hangok, kód,\n`.tntable`, `.web` mappák", fill=2, fs=15, parent="c-disk")
    s.box("d-set", 1680, y + 270, 340, 80, "`.settings.json`\njogok, főlap, nevek", fill=2, fs=15, parent="c-disk")
    s.wire("c-ed", "s-sync", startArrow=True, animated=True, color=4, size=2, label="WebSocket")
    s.wire("s-render", "c-map", color=11, type="sCurve", label="SVG / HTML")
    s.wire("s-sync", "d-thnode", color=14, animated=True, size=2)
    s.wire("s-files", "d-files", color=14)
    s.wire("s-files", "d-set", color=14, type="sCurve", endArrow=False)
    s.note("n-arch", 900, y + 420, 1300, "Egy lap = egy **JSON-fájl** a projektmappában; a fájlok mellette állnak. A szerkesztő a változást azonnal elküldi, a szerver menti és szétosztja a többi résztvevőnek. A bélyegképeket, az SVG-exportot és az oldaltérképet a **szerver rajzolja Swiftben** – a szerveren nem fut JavaScript.", ["s-render"], fs=15)

    # 4. felépítés
    y = 3700
    s.box("t4", 800, y - 250, 1200, 90, "## 4. Felépítés: projekt → mappa → lap → doboz", fill=2, backgroundMode="free", fs=26)
    s.box("h-proj", 800, y - 120, 260, 80, "**Projekt**\n`ThinkDemo`", fill=11, textCol=0)
    s.junction("h-j", 800, y, 14, fill=11)
    s.wire("h-proj", "h-j", endArrow=False, color=11)
    for i, (id, label) in enumerate([("h-f1", "**Mappa**\n`Themes`"), ("h-f2", "**Mappa**\n`Manual`"), ("h-f3", "**Főlap**\nez a bemutató")]):
        x = 380 + i * 420
        s.box(id, x, y + 130, 240, 80, label, fill=[19, 19, 13][i], textCol=0)
        s.wire("h-j", id, color=11, type="sCurve")
    for i, label in enumerate(["Liquid Glass", "Blueprint", "NCurses"]):
        s.box("h-l%d" % i, 120 + i * 200, y + 300, 170, 56, label, fill=20, fs=14)
        s.wire("h-f1", "h-l%d" % i, color=19, endArrow=False)
    for i, label in enumerate(["Szerkesztő", "Oldaltérkép"]):
        s.box("h-m%d" % i, 720 + i * 200, y + 300, 170, 56, label, fill=20, fs=14)
        s.wire("h-f2", "h-m%d" % i, color=19, endArrow=False)
    s.box("h-box", 1240, y + 300, 220, 56, "dobozok, vonalak", fill=9, fs=14)
    s.wire("h-f3", "h-box", color=13, endArrow=False)
    s.note("n-tree", 1760, y + 120, 520, "Minden mappának van **oldaltérképe** (`?map`): fa, lapkártyák bélyegképpel, fájlok, Log. A lapok **laplinkekkel** hivatkoznak egymásra – a gráf a lapok között is folytatódik.", ["h-f3"], fs=15)

    # 5. mire jó
    y = 4400
    s.box("t5", 800, y - 230, 1200, 90, "## 5. Mire jó?", fill=2, backgroundMode="free", fs=26)
    uses = [("Tervezés", "rendszerterv, folyamat, döntési fa", 9), ("Tanítás", "fogalomtérkép, magyarázó ábra", 10),
            ("Kutatás", "források, hipotézisek, bizonyítékok", 18), ("Prezentáció", ".web oldalak, előadás követése", 20),
            ("Dokumentáció", "kézikönyv kommentált képernyőkkel", 8), ("Adat és kód", "táblázat, grafikon, Swift/JSON séma", 2)]
    for i, (title, desc, fill) in enumerate(uses):
        x = 120 + (i % 3) * 680
        yy = y + (i // 3) * 200
        s.box("u%d" % i, x, yy, 560, 140, "### %s\n%s" % (title, desc), fill=fill, align="left")
    s.wire("u0", "u1", color=3, endArrow=False, appearance="dotted")
    s.wire("u1", "u2", color=3, endArrow=False, appearance="dotted")
    s.wire("u3", "u4", color=3, endArrow=False, appearance="dotted")
    s.wire("u4", "u5", color=3, endArrow=False, appearance="dotted")

    # 6. tovább
    y = 5150
    s.box("t6", 800, y - 250, 1200, 90, "## 6. Fedezd fel", fill=2, backgroundMode="free", fs=26)
    for i, (id, target, name, caption) in enumerate([
            ("go-themes", "themes/temak", "Themes", "Egy tartalom – hat látványvilág"),
            ("go-manual", "manual/manual", "Manual", "Minden felület, gomb és gyorsbillentyű"),
            ("go-test", "../test/test", "Test projekt", "Minden funkció külön lapon")]):
        s.link(id, 120 + i * 680, y, 520, 330, "sheet", target, caption, name=name, frame=True)
    s.note("n-go", 800, y + 300, 900, "A kártyák **laplinkek**: a jobb alsó hivatkozásjel vagy **Ctrl + kattintás** nyitja őket. Vissza a fejléc **Vissza** gombjával.", ["go-manual"], fs=15)
    return s


# ---------------------------------------------------------------- témák
def theme_index(f, pages):
    s = f.sheet("temak", "Themes – témák", theme=1, palette=3,
                text="Ugyanaz a vászon, más látványvilág. A téma a munkalap paneljén (jobb alsó nyíl → Megjelenés) választható, palettával együtt.")
    s.heading("h", 800, -60, 1100, "# Themes\n\nEgy téma a vászon teljes látványvilága: színpaletták, dobozkeret, vonalvastagság, rács, effektek (üveg, szabadkézi rajz, terminál). Minden kártya egy önálló lap más tartalommal.", fill=11)
    for i, (name, title, caption) in enumerate(pages):
        x = 800 + (i % 4 - 1.5) * 420
        y = 330 + (i // 4) * 340
        s.link("t-" + name, x, y, 380, 260, "sheet", name, caption, name=title, frame=True)
    s.note("n", 800, 330 + 2 * 340 - 40, 1100, "**Saját téma:** másold a `Public/themes/ThinkDefault.json`-t új néven, adj új azonosítót és palettát; a szerver induláskor beolvassa (leírás: `server/docs/themes.md`). A színek palettaszámok, így témaváltáskor minden doboz a megfelelő szerepszínt kapja.", ["t-%s" % pages[-1][0]])
    return s


def blueprint(f):
    s = f.sheet("blueprint", "Blueprint – okos üvegház", theme=3, palette=1,
                text="Rendszerterv a Blueprint témával: pauszpapír-hatás, letört sarkú dobozok, vékony műszaki vonalak.")
    s.box("title", 760, -200, 900, None, "# ÜVEGHÁZ-VEZÉRLŐ · RENDSZERTERV\n\nÉrzékelők → vezérlő → beavatkozók. Szaggatott: jel · vastag: táp · pontozott: hálózat.", fill=2, fs=18, align="left")
    s.box("ctrl", 760, 300, 260, 200, "**VEZÉRLŐ**\nESP32 · 240 MHz\nRS-485 · Wi-Fi", fill=4, textCol=0, shape="hexagon", fs=17, elevated=True)
    sensors = [("Hőmérséklet", "DS18B20 · ±0,5 °C"), ("Páratartalom", "SHT31 · I²C"), ("Talajnedvesség", "kapacitív · ADC"), ("Megvilágítás", "BH1750 · lux")]
    s.junction("bus-in", 420, 300, 10, fill=11, text="I²C / ADC")
    for i, (name, spec) in enumerate(sensors):
        id = "sen%d" % i
        s.box(id, 60, 60 + i * 160, 300, 100, "**%s**\n%s" % (name, spec), fill=9, fs=15, shape="rectangle")
        s.wire(id, "bus-in", endArrow=False, appearance="dashed", color=11, type="straight")
    s.wire("bus-in", "ctrl", appearance="dashed", color=11, label="jelek")
    actuators = [("Ventilátor", "12 V · PWM"), ("Öntözőszelep", "24 V · relé"), ("Árnyékoló", "léptetőmotor"), ("Fűtés", "230 V · SSR")]
    s.junction("bus-out", 1100, 300, 10, fill=12, text="kimenetek")
    s.wire("ctrl", "bus-out", appearance="dashed", color=12, endArrow=False)
    for i, (name, spec) in enumerate(actuators):
        id = "act%d" % i
        s.box(id, 1460, 60 + i * 160, 300, 100, "**%s**\n%s" % (name, spec), fill=10, fs=15, shape="rectangle")
        s.wire("bus-out", id, appearance="dashed", color=12)
    s.box("psu", 520, 760, 300, 100, "**TÁPEGYSÉG**\n230 V → 24 V / 12 V / 5 V", fill=7, textCol=0, fs=15, shape="rectangle")
    s.wire("psu", "ctrl", appearance="thick", color=7, label="5 V")
    s.wire("psu", "act1", appearance="thick", color=7, type="sCurve", label="24 V")
    s.box("cloud", 1000, 1010, 340, 110, "**MŰSZERFAL**\nböngésző · grafikonok · riasztás", fill=13, textCol=0, fs=15, shape="ellipse")
    s.wire("ctrl", "cloud", appearance="dotted", color=13, startArrow=True, type="arc", label="MQTT / TLS", animated=True)
    s.box("spec", 160, 1000, 420, None, "### Megjegyzések\n\n1. Az érzékelők közös I²C-buszon, 4,7 kΩ felhúzással.\n2. A fűtés csak zárt ablaknál kapcsolhat.\n3. Riasztás: 5 °C alatt és 40 °C fölött.", fill=8, fs=14, align="left", shape="rectangle")
    s.box("stamp", 1460, 1010, 300, 150, "**TERV:** ÜH-01\n**LAP:** 1 / 1\n**MÉRET:** M 1:1\n**DÁTUM:** 2026.12.03.", fill=2, fs=13, align="left", shape="rectangle")
    return s


def minimalist(f):
    s = f.sheet("minimalist", "Minimalist – könyv 12 hét alatt", theme=7, palette=1,
                text="Ütemterv a Minimalist témával: a leggyorsabb téma, effektek nélkül, nyugodt földszínekkel.")
    s.box("title", 1000, -160, 1000, None, "# Egy könyv 12 hét alatt\n\nCsendes ütemterv: hat szakasz, három mérföldkő, egy cél.", fill=2, fs=18)
    phases = [("Kutatás", "1–2. hét", "források, jegyzetek, kérdések", 13), ("Vázlat", "3. hét", "fejezetek, ív, szereplők", 14),
              ("Kézirat", "4–7. hét", "napi 1000 szó, javítás nélkül", 15), ("Szerkesztés", "8–9. hét", "szerkezet, ritmus, húzások", 16),
              ("Lektorálás", "10–11. hét", "két olvasó, egy szerkesztő", 17), ("Kiadás", "12. hét", "borító, tördelés, megjelenés", 18)]
    for i, (name, when, what, fill) in enumerate(phases):
        x = 100 + i * 360
        s.box("ph%d" % i, x, 150, 280, 150, "### %s\n**%s**\n%s" % (name, when, what), fill=fill, fs=15)
        if i: s.wire("ph%d" % (i - 1), "ph%d" % i, color=3)
    for i, (after, label) in enumerate([(1, "Váz kész"), (2, "Kézirat kész"), (5, "Megjelent")]):
        x = 100 + after * 360
        s.box("ms%d" % i, x, 400, 190, 120, label, fill=[4, 6, 10][i], textCol=0, shape="diamond", fs=14)
        s.wire("ph%d" % after, "ms%d" % i, endArrow=False, appearance="dotted", color=3)
    s.box("habit", 440, 610, 760, None, "**Napi szokás:** reggel 90 perc írás, telefon nélkül. Hét végén: egy oldal összefoglaló, mi működött.", fill=2, fs=15, backgroundMode="empty")
    s.box("rule", 400, 820, 520, None, "### Három szabály\n\n1. Előbb mennyiség, aztán minőség.\n2. Minden fejezet egy kérdésre felel.\n3. A húzás is írás.", fill=2, fs=15, align="left")
    s.box("risk", 1180, 820, 480, None, "### Kockázat\n\nA szerkesztés elnyúlik → a lektorálás rövidebb lesz. **Tartalék:** a 12. hét fele.", fill=19, fs=15, align="left")
    s.box("why", 1760, 820, 480, None, "### Miért Minimalist?\n\nNincs árnyék, üveg, fényudvar: a figyelem a tartalomé. Ez a leggyorsabb téma.", fill=13, fs=15, align="left")
    s.wire("risk", "ph3", appearance="dashed", color=10, type="sCurve")
    return s


def ncurses(f):
    s = f.sheet("ncurses", "NCurses – rendszerindítás", theme=8, palette=1,
                text="Retró DOS-képernyő a NCurses témával: kék asztal, szürke ablakok, dupla vonalú keret, kemény árnyék.")
    s.box("menu", 900, -260, 1800, 50, "**≡ Fájl   Szerkesztés   Nézet   Indítás   Súgó**", fill=2, fs=16, align="left", shape="rectangle")
    s.box("title", 900, -120, 900, 110, "**BOOT.EXE – A számítógép indulása**\nNyomd meg az ENTER-t a folytatáshoz_", fill=5, fs=17, shape="rectangle", elevated=True)
    steps = [("BIOS", "a firmware ébred", 2), ("POST", "RAM, CPU, video teszt", 2), ("MBR / EFI", "indítólemez keresése", 2),
             ("BOOTLOADER", "a kernel betöltése", 6), ("KERNEL", "meghajtók, memória", 6), ("INIT", "PID 1 elindul", 4),
             ("SZOLGÁLTATÁSOK", "hálózat, napló, szerver", 4), ("LOGIN:", "C:\\> _", 8)]
    for i, (name, desc, fill) in enumerate(steps):
        col, row = i % 4, i // 4
        x = 120 + col * 520 if row == 0 else 120 + (3 - col) * 520
        y = 120 + row * 260
        s.box("b%d" % i, x, y, 360, 120, "**%s**\n%s" % (name, desc), fill=fill, fs=16, shape="rounded" if i % 2 else "rectangle", elevated=(i in (0, 7)))
        if i: s.wire("b%d" % (i - 1), "b%d" % i, color=3 if i != 4 else 4, type="straight" if i != 4 else "sCurve", animated=(i == 7))
    s.box("dialog", 900, 700, 620, 170, "**Biztosan újraindítod a rendszert?**\n\n[ Igen ]      [ Nem ]      [ Mégse ]", fill=7, textCol=1, fs=16, shape="rectangle", elevated=True)
    s.box("mem", 120, 700, 360, 170, "**MEMÓRIA**\nAlap:    640K\nBővített: 15360K\nOK", fill=8, fs=15, align="left", shape="rectangle")
    s.box("err", 1680, 700, 360, 170, "**HIBA 0x0B**\nA billentyűzet nem található.\nNyomj F1-et.", fill=12, textCol=1, fs=15, shape="rectangle", animation="blink")
    s.wire("b7", "dialog", appearance="dashed", color=4)
    s.box("status", 900, 980, 1800, 50, "**F1** Súgó  **F2** Mentés  **F5** Újraindítás  **F10** Kilépés          12:00  NUM  CAPS", fill=5, fs=15, align="left", shape="rectangle")
    return s


def whiteboard(f):
    s = f.sheet("whiteboard", "WhiteBoard – csapat-retró", theme=6, palette=1,
                text="Csapat-retrospektív a WhiteBoard témával: filces, szabadkézi vonalak, cetlik, mint egy valódi táblán.")
    s.box("title", 900, -180, 900, None, "# Sprint-retró · 48. hét\n\nMi ment jól? Mi nem? Mit csinálunk másképp?", fill=2, fs=20, backgroundMode="free")
    cols = [("Ami jól ment", 5, ["Gyors kódátnézések", "A demó lenyűgözte az ügyfelet", "Pár-programozás csütörtökön"]),
            ("Ami nem ment", 7, ["Túl sok megszakítás", "Lassú tesztek (12 perc)", "Homályos követelmény a 3. feladatnál"]),
            ("Teendők", 4, ["Csendes délelőtt: 9–12", "Tesztek párhuzamosítása", "Elfogadási feltétel minden jegyre"])]
    for c, (head, color, items) in enumerate(cols):
        x = 200 + c * 700
        s.box("h%d" % c, x, 20, 420, 70, "## " + head, fill=2, backgroundMode="free", textCol=color)
        for i, text in enumerate(items):
            s.box("c%d-%d" % (c, i), x + (i % 2) * 30 - 15, 160 + i * 170, 340, 120, text, fill=[6, 9, 10, 13][(c + i) % 4], fs=17, angle=None)
    s.wire("c1-0", "c2-0", color=4, type="sCurve", label="megoldás")
    s.wire("c1-1", "c2-1", color=4, type="sCurve")
    s.wire("c1-2", "c2-2", color=4, type="sCurve")
    s.box("vote", 200, 760, 420, 120, "**Hangulat:** 7,5 / 10\n||||| ||||| |||||  ||", fill=2, backgroundMode="empty", fs=17)
    s.box("kudos", 900, 760, 420, 120, "**Köszönet** Annának a kiadási szkriptért!", fill=6, fs=17, animation="hop")
    s.box("next", 1600, 760, 420, 120, "Következő retró: **december 17.**", fill=2, backgroundMode="empty", fs=17)
    s.wire("c0-1", "kudos", color=11, type="arc", appearance="dashed")
    return s


def catppuccin(f):
    rows = [[{"v": "Módszer", "s": 1}, {"v": "Őrlés", "s": 1}, {"v": "Víz (°C)", "s": 1}, {"v": "Idő (s)", "s": 1}, {"v": "Arány", "s": 1}],
            ["Eszpresszó", "finom", 93, 28, "1 : 2"], ["Kotyogós", "közepes-finom", 95, 300, "1 : 7"],
            ["V60", "közepes", 94, 180, "1 : 16"], ["French press", "durva", 95, 240, "1 : 15"], ["Cold brew", "nagyon durva", 20, 64800, "1 : 8"]]
    tbl = f.add_file("Kávé-módszerek.tntable", table("tbl-coffee", "Kávé-módszerek", rows[:5] + [rows[5]],
                     [{}, {"b": 1, "fill": "#8839ef", "color": "#ffffff", "align": "center"}], widths=[120, 120, 80, 80, 70]))
    s = f.sheet("catppuccin", "Catppuccin – a tökéletes kávé", theme=1, palette=4,
                text="Folyamatábra a ThinkDefault téma Catppuccin palettájával (nappal Latte, este Mocha).")
    s.box("title", 800, -160, 1000, None, "# A tökéletes csésze\n\nA babtól a csészéig – hat lépés, négy változó.", fill=0, fs=20, backgroundMode="free")
    steps = [("Bab", "arabica · etióp", 16, "ellipse"), ("Pörkölés", "világos – közepes", 14, "rounded"), ("Őrlés", "a módszerhez igazítva", 6, "rounded"),
             ("Víz", "92–96 °C, lágy", 19, "rounded"), ("Kioltás", "1 : 16 · 3 perc", 5, "rounded"), ("Csésze", "élvezd melegen", 13, "ellipse")]
    for i, (name, desc, fill, shape) in enumerate(steps):
        x = 0 + i * 330
        y = 100 if i % 2 == 0 else 260
        s.box("s%d" % i, x, y, 260, 120, "### %s\n%s" % (name, desc), fill=fill, textCol=0, shape=shape, fs=15, elevated=(i == 5))
        if i: s.wire("s%d" % (i - 1), "s%d" % i, color=[16, 14, 6, 19, 5][i - 1], type="sCurve", size=2, animated=True)
    s.file("tbl", "table", tbl, "Kávé-módszerek.tntable", 300, 620, 520, 230)
    s.chart("chart", 950, 620, 440, 260, "bar", values=[2], labels=0)
    s.wire("tbl", "chart", endArrow=False, type="sCurve")
    s.box("tip", 1550, 620, 360, None, "### Tipp\n\nHa **savanyú**: finomabb őrlés vagy hosszabb idő. Ha **keserű**: durvább őrlés vagy hűvösebb víz.", fill=9, fs=15, align="left")
    s.wire("tip", "s2", appearance="dashed", color=3, type="arc")
    return s


def botanika(f):
    s = f.sheet("botanika", "Botanika – a növény életciklusa", theme=1, palette=2,
                text="Körfolyamat a ThinkDefault téma Botanika palettájával: zöldek, mohák, rügyek.")
    s.box("center", 0, 0, 300, 160, "# Életciklus\negy virágos növényé", fill=15, textCol=0, shape="ellipse", fs=18, elevated=True)
    stages = [("Mag", "nyugalmi állapot", 13), ("Csírázás", "víz + hő → gyökér", 16), ("Palánta", "első valódi levelek", 12),
              ("Növekedés", "fotoszintézis", 5), ("Virágzás", "porzó és termő", 18), ("Beporzás", "méh, szél, víz", 17),
              ("Termés", "a magház érik", 7), ("Szóródás", "szél, állat, víz", 14)]
    r = 520
    for i, (name, desc, fill) in enumerate(stages):
        a = -math.pi / 2 + i * 2 * math.pi / len(stages)
        s.box("st%d" % i, round(r * math.cos(a)), round(r * math.sin(a)), 220, 100, "**%s**\n%s" % (name, desc), fill=fill,
              textCol=0 if fill in (5, 7, 12, 13, 14, 15, 16, 17, 18) else 1, fs=15, shape="rounded" if i % 2 else "ellipse")
    for i in range(len(stages)):
        s.wire("st%d" % i, "st%d" % ((i + 1) % len(stages)), type="arc", color=5, size=2, animated=(i == 7))
    s.box("photo", 1020, -260, 440, None, "### Fotoszintézis\n\n`6 CO₂ + 6 H₂O → C₆H₁₂O₆ + 6 O₂`\n\nFényenergia → kémiai energia a levél zöld színtesteiben.", fill=10, fs=15, align="left")
    s.wire("photo", "st3", appearance="dashed", color=4, type="sCurve")
    s.box("bee", 1020, 260, 440, None, "### Beporzók\n\nA termőnövények ~75 %-a függ részben állati beporzóktól.", fill=20, fs=15, align="left")
    s.wire("bee", "st5", appearance="dashed", color=17, type="sCurve")
    s.box("title", 0, -760, 900, None, "# Körforgás\n\nA nyilak körbeérnek: az utolsó lépés az első feltétele.", fill=0, backgroundMode="free", fs=18)
    return s


def copy_liquidglass(root, f):
    """A LiquidGlass lap a Themes mappába, a fájljaival együtt. Forrása a generátor mellett van (tools/demo/liquidglass:
    a lap, a media.json – eszközazonosító → fájlnév – és a fájlok), az egykori liquidglass projektből mentve."""
    src = os.path.join(os.path.dirname(os.path.abspath(__file__)), "liquidglass")
    sheet = json.load(open(os.path.join(src, "liquidglass.thnode")))
    media = json.load(open(os.path.join(src, "media.json"))).get("mediaFiles", {})
    used = {n["file"]["asset"] for n in sheet["nodes"] if n.get("file")}
    for asset in used:
        name = media.get(asset)
        if not name: continue
        f.files[name] = open(os.path.join(src, name), "rb").read()
        f.media[asset] = name
    sheet["title"] = "LiquidGlass"
    sheet["revision"] = 1

    class Raw:
        name, title = "liquidglass", "LiquidGlass"
        def document(self, creator="admin"): return sheet
    f.sheets.append(Raw())


THEMES = [("liquidglass", "Liquid Glass", "Üveg, fénylő perem, úszó fények"),
          ("blueprint", "Blueprint", "Rendszerterv pauszpapíron"),
          ("minimalist", "Minimalist", "Ütemterv, csendes földszínek"),
          ("ncurses", "NCurses", "Retró DOS-képernyő"),
          ("whiteboard", "WhiteBoard", "Csapat-retró filccel"),
          ("catppuccin", "Catppuccin paletta", "Kávé-folyamat (ThinkDefault)"),
          ("botanika", "Botanika paletta", "Életciklus körben (ThinkDefault)")]


def build(root, manual=None):
    p = Project(root, "thinkdemo", "ThinkDemo")
    f = p.folder("", "ThinkDemo")
    presentation(f)
    p.main[""] = "thinkdemo"
    t = p.folder("themes", "Themes")
    theme_index(t, THEMES)
    copy_liquidglass(root, t)
    blueprint(t); minimalist(t); ncurses(t); whiteboard(t); catppuccin(t); botanika(t)
    p.main["themes"] = "temak"
    if manual:
        manual(p)
    p.write()
    return p
