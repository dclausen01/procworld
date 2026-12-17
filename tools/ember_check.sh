#!/usr/bin/env bash
# T334: Glutgeist (Vorkommen, Feuerstoss, Radius, Schild, Wasser, Leuchten, Regen, Beute, Ofen, Bild; dazu der Hub-Test). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
out=$(XDG_DATA_HOME=$D timeout 580 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/ember_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|ZUSAMMEN|GLUT|SCRIPT ERROR|Parse Error|Invalid"
SRV="${PW_SERVER_DIR:-/root/Projekte/procworld-server}"
[ -f "$SRV/tools/ember_test.py" ] || { echo "HUB-GLUT ROT (tools/ember_test.py fehlt: $SRV)"; exit 1; }
hubout=$(cd "$SRV" && timeout 120 python3 tools/ember_test.py 2>&1); hrc=$?
printf '%s\n' "$hubout" | grep -E "^CHECK|^T334"
{ [ "$hrc" -eq 0 ] && ! printf '%s\n' "$hubout" | grep -q "FAIL"; } || { echo "HUB-GLUT ROT (Exit $hrc)"; exit 1; }
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "GLUT-CHECK ROT (Exit $rc)"; exit 1; }
echo "GLUT-CHECK OK"
