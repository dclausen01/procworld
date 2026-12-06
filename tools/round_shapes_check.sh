#!/usr/bin/env bash
# T255: runde Formen (Figuren, Tiere, Baeume, Buesche, Felsen). Kopflos, reine Geometrie. ROUND_OFF=1 = Gegenprobe (alte Formen, muss rot sein).
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
out=$(timeout "${CHECK_TIMEOUT:-180}" godot --headless --path . --script res://tools/round_shapes_check.gd 2>&1); rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|ROUND-SHAPES|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER"; exit 1; }
{ [ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -q "ROUND-SHAPES OK"; } || exit 1
