#!/usr/bin/env bash
# T380: Fluesse (Gelaende, Bild, Waten, Eis, Bauverbot). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
# T417: Maander/Abfluesse und Quellen laufen kopflos mit
for c in river_meander_check river_spring_check; do
  o=$(timeout 280 godot --headless --path . --script res://tools/$c.gd 2>&1); r=$?
  printf '%s\n' "$o" | grep -E "CHECK|SCRIPT ERROR|Parse Error"
  [ "$r" -eq 0 ] && ! printf '%s\n' "$o" | grep -qE "FAIL|SCRIPT ERROR|Parse Error" || { echo "RIVER ROT ($c, Exit $r)"; exit 1; }
done
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
out=$(timeout "${RENDER_TIMEOUT:-575}" xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 --script res://tools/river_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL" || { echo "RIVER ROT (Exit $rc)"; exit 1; }
echo "RIVER OK"
