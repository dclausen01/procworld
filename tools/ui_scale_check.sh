#!/usr/bin/env bash
# T42: UI-Skalierung bei 1280x720, 2560x1440 und 1120x720 (schmal). Exit 1 bei FAIL oder wenn die Schriftzeile
# relativ zur Fensterhoehe zwischen 1280x720 und 2560x1440 um mehr als 10 % abweicht.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
all=""
bad=0
for res in 1280x720 2560x1440 1120x720; do
  out=$(timeout "${RENDER_TIMEOUT:-400}" xvfb-run -a -s "-screen 0 ${res}x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution "$res" \
    --script res://tools/ui_scale_check.gd -- --seed 1337 2>&1)
  rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|SCRIPT ERROR"
  all+="$out"$'\n'
  if [ "$rc" -ne 0 ] || printf '%s\n' "$out" | grep -q "FAIL"; then bad=1; fi
done
a=$(printf '%s\n' "$all" | awk '/METRIC line_rel 1280x720/{print $4}')
b=$(printf '%s\n' "$all" | awk '/METRIC line_rel 2560x1440/{print $4}')
if [ -z "$a" ] || [ -z "$b" ]; then echo "UI-SCALE ROT (Messwerte fehlen)"; exit 1; fi
awk -v a="$a" -v b="$b" 'BEGIN{d=(b-a)/a; if(d<0)d=-d; printf "CHECK T42 Schriftzeile relativ zur Fensterhoehe: 720p %.5f, 1440p %.5f, Abweichung %.1f %% (Grenze 10 %%) %s\n", a, b, d*100, (d<=0.10?"OK":"FAIL"); exit (d<=0.10?0:1)}' || bad=1
[ "$bad" -eq 0 ] || { echo "UI-SCALE ROT"; exit 1; }
echo "UI-SCALE OK"
