#!/usr/bin/env bash
# T355: Pony am Hang (Gleiten, Absteigen, Anstupsen, 200 Zufallslagen). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
out=$(XDG_DATA_HOME=$D timeout "${SLOPE_TIMEOUT:-900}" godot --headless --path . --audio-driver Dummy --fixed-fps 60 --script res://tools/pony_slope_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|RESULT|SCRIPT ERROR|Parse Error|at: "
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER"; exit 1; }
[ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -q "RESULT fails=0" || { echo "PONY-HANG ROT (Exit $rc)"; exit 1; }
echo "PONY-HANG OK"
