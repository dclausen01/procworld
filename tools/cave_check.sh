#!/usr/bin/env bash
# T418: Hoehlen - Ableitung, Eingang im Bild, Gang, Dunkelheit. Exit 1 bei FAIL. (cold_check.sh ist T160, kaltes Wasser.)
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
out=$(XDG_DATA_HOME=$D timeout 580 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/cave_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|Invalid"
# T418 Teil B: der Hub zaehlt die Erz-Ernten (zwei echte Clients ueber Sockets gegen einen eigenen Hub mit Wegwerf-Daten)
SRV="${PW_SERVER_DIR:-/root/Projekte/procworld-server}"
hubout=""
if [ -f "$SRV/tools/t418_test.py" ]; then
  hubout=$(cd "$SRV" && timeout 120 python3 tools/t418_test.py 2>&1); hrc=$?
  printf '%s\n' "$hubout" | grep -E "^CHECK|^T418"
  { [ "$hrc" -eq 0 ] && ! printf '%s\n' "$hubout" | grep -q "FAIL"; } || { echo "HUB-ERZ ROT (Exit $hrc)"; exit 1; }
else
  echo "HUB-ERZ ROT (tools/t418_test.py im Server-Repo fehlt: $SRV)"; exit 1
fi
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "HOEHLE ROT (Exit $rc)"; exit 1; }
# T472: die Start-Hoehle der Heimatinsel (eigenes Skript; es nimmt die Render-Sperre selbst)
flock -u 9; tools/cave_home_check.sh || exit 1
echo "HOEHLE OK"
