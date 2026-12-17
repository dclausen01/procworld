#!/usr/bin/env bash
# T332: Sumpfechse (Vorkommen, Lauern, Ufer-Regel, Tempo, Boot, Beute, Bild; dazu der Hub-Test). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
out=$(XDG_DATA_HOME=$D timeout 580 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/swamp_lizard_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|ZUSAMMEN|ECHSEN|SCRIPT ERROR|Parse Error|Invalid"
SRV="${PW_SERVER_DIR:-/root/Projekte/procworld-server}"
[ -f "$SRV/tools/swamp_lizard_test.py" ] || { echo "HUB-ECHSE ROT (tools/swamp_lizard_test.py fehlt: $SRV)"; exit 1; }
hubout=$(cd "$SRV" && timeout 120 python3 tools/swamp_lizard_test.py 2>&1); hrc=$?
printf '%s\n' "$hubout" | grep -E "^CHECK|^T332"
{ [ "$hrc" -eq 0 ] && ! printf '%s\n' "$hubout" | grep -q "FAIL"; } || { echo "HUB-ECHSE ROT (Exit $hrc)"; exit 1; }
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "ECHSEN-CHECK ROT (Exit $rc)"; exit 1; }
echo "ECHSEN-CHECK OK"
