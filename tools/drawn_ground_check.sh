#!/usr/bin/env bash
# T560: height_at liefert den gezeichneten Boden (Vergleich mit den Dreiecken des echten Gelaendenetzes, hoechstens 2 cm). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
out=$(timeout "${CHECK_TIMEOUT:-600}" godot --headless --path . --audio-driver Dummy --script res://tools/drawn_ground_check.gd 2>&1); rc=$?
printf '%s\n' "$out" | grep -E "CHECK|SCRIPT ERROR|Parse Error|ERGEBNIS"
if [ "$rc" -ne 0 ] || printf '%s\n' "$out" | grep -qE " FAIL |SCRIPT ERROR|Parse Error" || ! printf '%s\n' "$out" | grep -q "ERGEBNIS OK"; then
  echo "DRAWN-GROUND ROT (Exit $rc)"; exit 1
fi
echo "DRAWN-GROUND OK"
