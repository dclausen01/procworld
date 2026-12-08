#!/usr/bin/env bash
# T348: Gras bei Tag (Schattenkontrast, Halm-Streuung, Nacht unveraendert, Bildzeit). Exit 1 bei FAIL. Allein laufen lassen.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
bad=0
for mode in ${1:-tag rest}; do
  log="renders/grass_day_$mode.log"   # laufend mitgeschrieben: bei Abbruch sieht man, wie weit er kam
  timeout "${RENDER_TIMEOUT:-1800}" xvfb-run -a -s "-screen 0 1280x720x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
    --script res://tools/grass_day_check.gd -- "$mode" >"$log" 2>&1
  rc=$?
  out=$(cat "$log")
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|SHADER ERROR|Parse Error"
  printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|SHADER ERROR|Parse Error" && { echo "SCRIPT-/SHADER-FEHLER (Laufzeitfehler zaehlt als Fehler)"; bad=1; }   # Issue #10
  { [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "GRASS-DAY ROT (Exit $rc)"; bad=1; }
done
[ "$bad" -eq 0 ] || exit 1
echo "GRASS-DAY OK"
