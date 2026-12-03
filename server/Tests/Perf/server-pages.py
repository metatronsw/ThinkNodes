#!/usr/bin/env python3
"""A szerver oldalkészítési ideje (PERF.md): bejelentkezve lekéri a főoldalt, az oldaltérképeket, egy lap
szerkesztőjét és a lap JSON-ját, címenként N-szer, és a mediánt / legrosszabbat írja ki ezredmásodpercben.

Használat: python3 Tests/Perf/server-pages.py JELSZÓ [--base http://localhost:8888] [--runs 7]
Az adatmappa: Tests/Perf/make-structure.py (a szerver `--project:` kapcsolóval arra indítva).
"""
import http.cookiejar, re, statistics, sys, time, urllib.parse, urllib.request

args = sys.argv[1:]
if not args or args[0].startswith("--"):
    sys.exit(__doc__)
password = args[0]
base = args[args.index("--base") + 1] if "--base" in args else "http://localhost:8888"
runs = int(args[args.index("--runs") + 1]) if "--runs" in args else 7

jar = http.cookiejar.CookieJar()
opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar))
page = opener.open(base + "/login").read().decode()
csrf = re.search(r'name="csrf" value="([^"]+)"', page).group(1)
opener.open(base + "/login", urllib.parse.urlencode({"name": "admin", "password": password, "csrf": csrf}).encode()).read()

targets = [
    ("főoldal", "/"),
    ("oldaltérkép: kis projekt", "/p01/?map"),
    ("oldaltérkép: nagy projekt", "/nagy/?map"),
    ("oldaltérkép: almappa", "/nagy/al10/?map"),
    ("szerkesztő: lap", "/open?path=nagy/al10/lap05"),
    ("lap JSON", "/api/worksheet/nagy/al10/lap05"),
    ("fájlok oldala", "/nagy/?file"),
]
print("%-28s %9s %9s" % ("cím", "medián", "legrosszabb"))
for label, path in targets:
    opener.open(base + path).read()  # bemelegítés
    times = []
    for _ in range(runs):
        start = time.perf_counter()
        opener.open(base + path).read()
        times.append((time.perf_counter() - start) * 1000)
    print("%-28s %7.1f ms %7.1f ms" % (label, statistics.median(times), max(times)))
