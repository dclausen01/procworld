#!/usr/bin/env bash
# T120: Zellschluessel im Spiel (Builder.cell_key) und im Hub (hub.cell_key) muessen fuer dieselben Eingaben identisch sein.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
godot --headless --path . --script res://tools/cell_key_check.gd 2>&1 | grep '^CASE ' > "${TMPDIR:-/tmp}/cell_keys.txt"
python3 - "$SRV" "${TMPDIR:-/tmp}/cell_keys.txt" <<'PY'
import json, sys
sys.path.insert(0, sys.argv[1])
import hub
mods = json.load(open(sys.argv[1] + "/modules.json"))["modules"]
bad = n = 0
for line in open(sys.argv[2]):
    _, mid, x, y, z, rot, key = line.split()
    n += 1
    want = hub.cell_key(mods[mid]["place"], (float(x), float(y), float(z)), int(rot))
    if want != key:
        bad += 1
        print("ABWEICHUNG %s %s %s %s rot %s: Spiel %s, Hub %s" % (mid, x, y, z, rot, key, want))
print("CHECK Zellschluessel Spiel == Hub (%d Faelle, %d Abweichungen) %s" % (n, bad, "OK" if bad == 0 and n > 0 else "FAIL"))
sys.exit(0 if bad == 0 and n > 0 else 1)
PY
