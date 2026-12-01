#!/usr/bin/env bash
# T230: Zeitraffer 3x auf offener See (nur allein), drei echte Schritte je Bild, Abbruch in <= 0,2 s. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
out=$(timeout 500 godot --headless --path . --script res://tools/time_lapse_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|INFO|METRIC|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL" || { echo "TIME-LAPSE ROT (Exit $rc)"; exit 1; }
echo "TIME-LAPSE OK"
