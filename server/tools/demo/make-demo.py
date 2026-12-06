#!/usr/bin/env python3
"""A Test és a ThinkDemo projekt előállítása a helyi adatkönyvtárba (alapból: ../projects).

Használat (a server/ mappából, LEÁLLÍTOTT szerverrel – a .web jóváhagyásokat a szerver memóriában tartja):
    python3 tools/demo/make-demo.py [ADATKÖNYVTÁR]
A Manual mappa képeit előbb a `tools/demo/capture-ui.mjs` készíti (futó, tesztmódú szerverrel); ha még nincsenek meg,
a Manual lapjai kép nélkül készülnek. Mindkét projektet újraírja (a korábbi tartalmuk elvész); a Test nem generált,
témánkénti próbamappái (pl. test/gorgetes, test/web-live) megmaradnak.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import approve_webs, prune_web_state
import test_project, demo_project, demo_activity, manual

root = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "../../../projects"))
_, webs = test_project.build(root)
demo_project.build(root, manual=manual.build)
demo_activity.write(root)
approve_webs(root, webs)
prune_web_state(root)
print("Kész:", root)
