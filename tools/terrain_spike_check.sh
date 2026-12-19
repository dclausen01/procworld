#!/usr/bin/env bash
# T475: Gelaende-Zeichnung robust - Daten kopflos, dann Bildprobe am Gipfel. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
RC=0
run() {
  out=$(timeout 900 "$@" 2>&1); rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|SCRIPT ERROR|Parse Error"
  printf '%s\n' "$out" | grep -m4 "GELAENDE-WARN"
  printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER"; RC=1; }
  { [ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -q ZUSAMMENFASSUNG && ! printf '%s\n' "$out" | grep -q "^CHECK.*FAIL"; } || RC=1
}
run godot --headless --path . --script res://tools/terrain_spike_check.gd -- daten
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
run xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 --script res://tools/terrain_spike_check.gd -- bild
[ "$RC" -eq 0 ] || { echo "GELAENDE ROT"; exit 1; }
echo "GELAENDE OK"
