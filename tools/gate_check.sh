#!/usr/bin/env bash
# T458: Gatter im Zaun (bauen, schalten, Gehege, Speichern, Koop). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
out=$(XDG_DATA_HOME=$D timeout 580 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/gate_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|GATTER|SCRIPT ERROR|Parse Error|Invalid"
# Hub: zwei echte Clients gegen einen eigenen Hub mit Wegwerf-Daten (Ersetzen Zaun -> Gatter, auf/zu)
SRV="${PW_SERVER_DIR:-/root/Projekte/procworld-server}"
[ -f "$SRV/tools/t458_test.py" ] || { echo "HUB-GATTER ROT (tools/t458_test.py fehlt: $SRV)"; exit 1; }
hubout=$(cd "$SRV" && timeout 120 python3 tools/t458_test.py 2>&1); hrc=$?
printf '%s\n' "$hubout" | grep -E "^CHECK|^T458"
{ [ "$hrc" -eq 0 ] && ! printf '%s\n' "$hubout" | grep -q "FAIL"; } || { echo "HUB-GATTER ROT (Exit $hrc)"; exit 1; }
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "GATTER-CHECK ROT (Exit $rc)"; exit 1; }
echo "GATTER-CHECK OK"
