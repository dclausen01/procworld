#!/usr/bin/env bash
# T219: Vorschau (Geist) und gesetztes Bauteil stimmen ueberein: Stufe auf Stufe, Pfeiler auf Pfeiler, Zinne auf Steinwand nicht rot und baubar;
# echte Kollision rot UND abgelehnt. Kopflos. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
out=$(timeout 900 godot --headless --path . --script res://tools/build_preview_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|Invalid"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "BUILD-PREVIEW ROT (Exit $rc)"; exit 1; }
echo "BUILD-PREVIEW OK"
