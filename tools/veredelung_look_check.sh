#!/usr/bin/env bash
# T540: Veredelungen am Geraet in der Hand sichtbar (Bildprobe), zwei Fenstergroessen. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
rc_all=0
for wh in ${LOOK_SIZES:-1280x720 640x480}; do
  echo "== Fenster $wh"
  out=$(timeout "${RENDER_TIMEOUT:-1800}" xvfb-run -a -s "-screen 0 ${wh}x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution "$wh" \
    --script res://tools/veredelung_look_check.gd -- --seed 1337 2>&1)
  rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|INFO|VEREDELUNG-LOOK|METRIC|SCRIPT ERROR|Parse Error"
  printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; rc_all=1; }
  [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q " FAIL" || rc_all=1
done
[ "$rc_all" -eq 0 ] || { echo "VEREDELUNG-LOOK-CHECK ROT"; exit 1; }
echo "VEREDELUNG-LOOK-CHECK OK"
