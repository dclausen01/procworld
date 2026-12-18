#!/usr/bin/env bash
# T476: Strahl des Bauens (builder.raycast) gleich der Referenz und schnell bei vielen Bauteilen (kopflos). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
out=$(timeout "${CHECK_TIMEOUT:-240}" godot --headless --path . --audio-driver Dummy --script res://tools/raycast_perf_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "RAYCAST-PERF ROT (Exit $rc)"; exit 1; }
echo "RAYCAST-PERF OK"
