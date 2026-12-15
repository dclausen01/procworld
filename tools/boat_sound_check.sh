#!/usr/bin/env bash
# T449: Boot-Ton (Segelboot ohne Ruderschlag, Takt an der Fahrt, ruhigerer Schlag). Kopflos (kein Bild), echte Tasten bei laufender Physik. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
out=$(timeout "${CHECK_TIMEOUT:-400}" godot --headless --path . --audio-driver Dummy --script res://tools/boat_sound_check.gd -- --seed 1337 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|BOAT-SOUND|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL" || { echo "BOAT-SOUND-CHECK ROT (Exit $rc)"; exit 1; }
