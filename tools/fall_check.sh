#!/usr/bin/env bash
# T220: Fall von der Decke ist ein Fall (Bodenhaftung nur bis 0,35 m je Bild). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
out=$(timeout 400 godot --headless --path . --script res://tools/fall_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|INFO|METRIC|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL" || { echo "FALL ROT (Exit $rc)"; exit 1; }
echo "FALL OK"
