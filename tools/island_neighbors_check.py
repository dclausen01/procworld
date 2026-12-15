#!/usr/bin/env python3
"""T448: Hub-Seite der Inseltypen-Pruefung. Aufruf: island_neighbors_check.py <srv-ordner> <typen.json> (vom GDScript-Teil geschrieben).
(1) Python == GDScript: alle 25 Segmente fuer 200 Seeds (types2) sind gleich. (2) types1 im Hub unveraendert gegen den eingefrorenen Stand vor T448.
(3) hauptwelt (/var/lib/procworld/data/hauptwelt/save.json, nur lesend): gen ohne islands -> der Hub liefert ueberall heimat."""
import json, os, sys
srv, gd_path = sys.argv[1], sys.argv[2]
sys.path.insert(0, srv)
import island_types as it
fails = 0
def check(name, ok, val=""):
    global fails
    print("CHECK", name, "OK" if ok else "FAIL", val)
    if not ok:
        fails += 1
gd = json.load(open(gd_path))
diff = 0
n = 0
for seed, t in gd.items():
    py = {"%d_%d" % k: v for k, v in it.all_types(int(seed)).items()}
    for k, v in t.items():
        n += 1
        if py.get(k) != v:
            diff += 1
    if set(py) != set(t):
        diff += 1
check("Python == GDScript: %d Segmente aus %d Seeds, Abweichungen %d (Hub-Version %s)" % (n, len(gd), diff, it.VERSION), diff == 0 and len(gd) == 200 and it.VERSION == "types2")
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
snap = json.load(open(os.path.join(root, "tools", "data", "island_types1_snapshot.json")))["seeds"]
bad = 0
cnt = 0
for seed, t in snap.items():
    for k, v in t.items():
        i, j = (int(x) for x in k.split("_"))
        cnt += 1
        if it.island_type(int(seed), i, j, {"islands": "types1"}) != v:
            bad += 1
check("Hub: types1-Welten unveraendert (%d Segmente, Abweichungen %d)" % (cnt, bad), bad == 0 and cnt == 750)
path = "/var/lib/procworld/data/hauptwelt/save.json"
try:
    d = json.load(open(path))
    gen = d.get("gen", {})
    ok = all(it.island_type(int(d.get("seed", 1337)), i, j, gen) == "heimat" for i in range(-2, 3) for j in range(-2, 3)) if "islands" not in gen else True
    check("hauptwelt (gen %s): Inseltypen unveraendert (ohne islands-Feld ueberall heimat)" % ("mit islands=" + str(gen["islands"]) if "islands" in gen else "ohne islands"), ok)
    if "islands" in gen:
        check("hauptwelt hat types1 oder types2 im Spielstand", gen["islands"] in ("types1", "types2"))
except (OSError, ValueError) as e:
    print("INFO hauptwelt nicht lesbar (%s) - uebersprungen" % e)
sys.exit(1 if fails else 0)
