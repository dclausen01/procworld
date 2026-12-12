#!/usr/bin/env bash
# T412: Gegenstands-System - Tabelle, Sichtbarkeit, Fischernetz end-to-end, Ueberschriften. Exit 1 bei FAIL. (cold_check.sh ist T160, kaltes Wasser.)
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
[ -f data/items.gd ] || { echo "CHECK Tabelle data/items.gd vorhanden FAIL (alter Stand: keine Tabelle; Fischernetz liegt dort nur als Inventarzaehler ohne Handplatz)"; echo "ITEMSYS ROT (Exit 1)"; exit 1; }
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
out=$(XDG_DATA_HOME=$D timeout 580 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/item_system_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|Invalid"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "ITEMSYS ROT (Exit $rc)"; exit 1; }
echo "ITEMSYS OK"
