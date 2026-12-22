#!/usr/bin/env bash
# T451: Ego-Koerper am Hang und Haende in der Ego-Sicht. Bild unter xvfb mit Render-Sperre, zwei Fenstergroessen (1280x720, 640x480). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
rc_all=0
for wh in ${HANDS_SIZES:-1280x720 640x480}; do
  echo "== Fenster $wh"
  out=$(timeout "${RENDER_TIMEOUT:-1800}" xvfb-run -a -s "-screen 0 ${wh}x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution "$wh" \
    --script res://tools/ego_hands_check.gd -- --seed 1337 ${HANDS_ARGS:-} 2>&1)
  rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|INFO|EGO-HANDS|SCRIPT ERROR|Parse Error"
  printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; rc_all=1; }
  [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q " FAIL" || rc_all=1
done
[ "$rc_all" -eq 0 ] || { echo "EGO-HANDS-CHECK ROT"; exit 1; }
echo "EGO-HANDS-CHECK OK"
