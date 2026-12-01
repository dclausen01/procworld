#!/usr/bin/env bash
# T137: modules.json des Hubs == Baumodule des Spiels (inkl. Varianten, ohne Fundstuecke). Aufruf: tools/modules_check.sh [pfad/zur/modules.json]
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
F=${1:-/root/Projekte/procworld-server/modules.json}
T=$(mktemp -d)
out=$(MODCHECK_TMP=$T/fresh.json timeout 120 godot --headless --path . --script res://tools/modules_check.gd -- "$F" 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|INFO|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL" || { echo "MODULES-CHECK ROT (Exit $rc)"; exit 1; }
echo "MODULES-CHECK OK"
