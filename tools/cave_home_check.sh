#!/usr/bin/env bash
# T472: Start-Hoehle auf der Heimatinsel - 40 Welten kopflos, dann im Spiel mit Bild. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
RC=0
run() {
  out=$(XDG_DATA_HOME=$D timeout 900 "$@" 2>&1); rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|SCRIPT ERROR|Parse Error"
  printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER"; RC=1; }
  { [ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -q ZUSAMMENFASSUNG && ! printf '%s\n' "$out" | grep -q FAIL; } || RC=1
}
run godot --headless --path . --script res://tools/cave_home_check.gd -- ableitung
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
run xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 --script res://tools/cave_home_check.gd -- spiel
[ "$RC" -eq 0 ] || { echo "START-HOEHLE ROT"; exit 1; }
echo "START-HOEHLE OK"
