#!/usr/bin/env bash
# T557: 1. kopflos: waehrend des Vorbaus bleibt im Thread-Pool Platz fuer Godots Uebersetzungen (sonst ewiger Stillstand). 2. Bootsfahrt ueber die Segmentgrenze ohne Standbild (laengstes Einzelbild <= 2x normale Bildzeit, keins ueber 1 s). SEG_WORLD: klein (Voreinstellung)
# oder archipel_gross. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
out=$(timeout -k 5 200 godot --headless --path . --audio-driver Dummy --script res://tools/crossing_freeze_check.gd -- platz 2>&1); rc0=$?
printf '%s\n' "$out" | grep -aE "CHECK|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qa "nachrangiger Auftrag.* OK " && [ "$rc0" -eq 0 ] || rc0=1
printf '%s\n' "$out" | grep -qaE " FAIL|SCRIPT ERROR|Parse Error" && rc0=1
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
out=$(timeout -k 5 "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 640x360x24" godot --path . --rendering-driver vulkan --audio-driver Dummy \
  --resolution 640x360 --script res://tools/crossing_freeze_check.gd 2>&1); rc=$?
printf '%s\n' "$out" | grep -aE "CHECK|METRIC|SCRIPT ERROR|Parse Error"
if [ "$rc0" -ne 0 ] || [ "$rc" -ne 0 ] || printf '%s\n' "$out" | grep -qaE " FAIL |SCRIPT ERROR|Parse Error" || ! printf '%s\n' "$out" | grep -qa "kein Bild ueber 1 s"; then
  echo "CROSSING-FREEZE ROT (Exit $rc)"; exit 1
fi
echo "CROSSING-FREEZE OK"
