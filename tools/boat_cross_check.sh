#!/usr/bin/env bash
# T452: Autopilot ueber Segmentgrenzen (Meerueberquerung). Kopflos, grosse Welt (13-km-Segmente). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
out=$(timeout "${CHECK_TIMEOUT:-870}" godot --headless --path . --audio-driver Dummy --script res://tools/boat_cross_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|RESULT|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q " FAIL" || { echo "BOAT-CROSS ROT (Exit $rc)"; exit 1; }
echo "BOAT-CROSS OK"
