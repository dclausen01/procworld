#!/usr/bin/env bash
# T555: Feld mit Torf duengen (kopflos, rund 1 min). Der Hub-Teil (Neustart, neu beitreten) steht in tools/hub_reload_check.sh.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
out=$(XDG_DATA_HOME=$D timeout 330 godot --headless --path . --resolution 1280x720 --script res://tools/peat_field_check.gd 2>&1); rc=$?
printf '%s\n' "$out" | grep -E "^(CHECK|TORF-ERDE)|SCRIPT ERROR|Parse Error"
{ [ $rc -eq 0 ] && printf '%s\n' "$out" | grep -q "^TORF-ERDE OK" && ! printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error"; } || { echo "TORF-ERDE ROT (Exit $rc)"; exit 1; }
