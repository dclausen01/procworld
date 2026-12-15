#!/usr/bin/env bash
# T404: Welten im Startmenue loeschen (Einzelspieler mit Papierkorb, Hub mit Anlege-Passwort). Wegwerf-Hub mit hauptwelt und testwelt (eigene Daten),
# eigener Papierkorb und eigenes user:// je Lauf. Exit 1 bei FAIL. SRV=<pfad zu procworld-server>.
# SRV=<ordner mit hub.py> (Standard: /opt/procworld-server = der Betriebs-Code; nur wenn es ihn nicht gibt: ../procworld-server).
# Der Hub laeuft immer mit eigenem temporaerem Datenordner (PW_DATA, mktemp) und eigenem Port (PORT, Standard 18983), nie mit echten Welten.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$here"
if [ -z "${SRV:-}" ]; then
  if [ -f /opt/procworld-server/hub.py ]; then SRV=/opt/procworld-server; else SRV="$here/../procworld-server"; fi
fi
echo "INFO Hub-Code aus $SRV"
PORT="${PORT:-18983}"
case "$PORT" in 8766|8765) echo "PORT $PORT ist ein Betriebsport - Abbruch"; exit 2;; esac
export GODOT_SILENCE_ROOT_WARNING=1
export VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}"
godot --headless --path . --import >/dev/null 2>&1 || true
work="$(mktemp -d)"
# Nur den Code kopieren (*.py, *.json), nie .env: sonst laedt der Hub die echten Welten und Passwoerter aus der Betriebs-.env.
mkdir -p "$work/code"; cp "$SRV"/*.py "$SRV"/*.json "$work/code"/; SRV="$work/code"
data="$work/data"
case "$data" in /var/lib/procworld*|/opt/*) echo "Datenordner $data liegt im Betrieb - Abbruch"; exit 2;; esac
mkdir -p "$data" "$work/solo"
# T395: eigenes user:// je Lauf. Sonst bietet "Weiterspielen" einen zufaellig auf der Maschine liegenden user://savegame.json an
# (zu Recht), und die Zeile "ohne Spielstand" ist rot, obwohl die Anzeige stimmt.
export XDG_DATA_HOME="$work/xdg"
mkdir -p "$XDG_DATA_HOME"
python3 - "$SRV" "$data" <<'PY'
import json, sys
from pathlib import Path
sys.path.insert(0, sys.argv[1])
import hub
gen = {"size_m": 1100.0, "resolution": 300, "max_height_m": 240.0, "sea_fraction": 0.22, "islands": "types1"}
for i, n in enumerate(["hauptwelt", "testwelt"]):
    st = hub.skeleton(100 + i, gen)
    st["builder"] = {"pieces": [{"uid": 0, "seg": "0_0", "id": "floor", "pos": [4.0, 3.0, 4.0], "rot": 0, "cell": "floor:8:12:8:0", "by": "Alt#alt00000"}], "next_uid": 1}
    (Path(sys.argv[2]) / n).mkdir()
    (Path(sys.argv[2]) / n / "save.json").write_text(json.dumps(st))
PY
content() { python3 -c "
import json,sys
for n in ['hauptwelt','testwelt']:
    st=json.load(open('$data/'+n+'/save.json')); print(n, json.dumps([st.get('builder'),st.get('creatures'),st.get('hub_segments'),st.get('ponies'),st.get('seed'),st.get('gen')],sort_keys=True))"; }
before="$(content)"
env -u PW_CREATE_PW PW_BIND=127.0.0.1 PW_HUB_PORT="$PORT" PW_DATA="$data" PW_CREATE_PW=anlegen-darf-ich PW_DODGE=0 \
  WORLD_hauptwelt=pw-haupt WORLD_testwelt=test \
  python3 "$SRV/hub.py" >"$work/hub.log" 2>&1 &
hp=$!
for i in $(seq 1 50); do (echo > /dev/tcp/127.0.0.1/$PORT) 2>/dev/null && break; sleep 0.2; done
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
out=$(PW_CFG_PATH="$work/cfg.json" PW_SOLO_DIR="$work/solo" timeout "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/world_delete_check.gd -- --hub "127.0.0.1:$PORT" --hubdata "$data" 2>&1)
rc=$?
printf '%s\n' "$out" > "${TMPDIR:-/tmp}/world_delete_check.log"   # ganzer Lauf zum Nachsehen
kill "$hp" 2>/dev/null; wait "$hp" 2>/dev/null
printf '%s\n' "$out" | grep -E -A3 "CHECK|METRIC|INFO|WELT-LOESCHEN|SCRIPT ERROR|Parse Error" | grep -vE "^--$|^\s*$|leaked|ObjectDB|^CHECK.*OK $" | grep -E "CHECK|INFO|START|ERROR|at: |GDScript"
RC=0
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; RC=1; }
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || RC=1
after="$(content)"
if [ "$before" == "$after" ]; then echo "CHECK hauptwelt, testwelt inhaltlich unveraendert (Module, Kreaturen, Seed) OK"; else echo "CHECK hauptwelt, testwelt inhaltlich unveraendert FAIL"; RC=1; fi
for s in anlegen-darf-ich geheim1 pw-haupt; do
  if grep -q -- "$s" "$work/hub.log"; then echo "CHECK kein Passwort im Hub-Log FAIL ($s)"; RC=1; fi
done
grep -q "WELT GELOESCHT Neuland" "$work/hub.log" && echo "CHECK Hub-Log: WELT GELOESCHT Neuland, ohne Passwoerter OK" || { echo "CHECK Hub-Log nennt die geloeschte Welt FAIL"; RC=1; }
rm -rf "$work"
[ "$RC" -eq 0 ] || { echo "WELT-LOESCHEN ROT"; exit 1; }
echo "WELT-LOESCHEN OK"
