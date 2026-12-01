#!/usr/bin/env bash
# T201: Ruinenwaechter an der Reviergrenze (Rueckzug 2 s mit 1,5-fachem Tempo, Pfeile prallen ab). Lokale KI, ohne Bild. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
out=$(timeout 400 godot --headless --path . --audio-driver Dummy --script res://tools/guard_leash_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|Invalid"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "GUARD-LEASH ROT (Exit $rc)"; exit 1; }
echo "GUARD-LEASH OK"
