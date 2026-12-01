#!/usr/bin/env bash
# T227: Bogen vom Pony aus (T231: --fixed-fps 60, gleiche Haltezeit zu Fuss und im Sattel) (spannen, schiessen, reiten beim Spannen, Absitzen bricht ab, Axt/Schild gesperrt). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
out=$(timeout 400 godot --headless --fixed-fps 60 --path . --script res://tools/pony_bow_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|INFO|METRIC|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL" || { echo "PONY-BOW ROT (Exit $rc)"; exit 1; }
echo "PONY-BOW OK"
