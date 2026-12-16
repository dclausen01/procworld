#!/usr/bin/env bash
# T429: Muehlenraeder drehen sich. Kopflos (logik: Drehzahlen am Knoten, Anlauf/Auslauf, Kosten) + xvfb (bild: Pixel). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
RC=0
run() {
  out=$("$@" 2>&1); rc=$?
  printf '%s\n' "$out" | grep -E "^CHECK|^METRIC|SCRIPT ERROR|Parse Error"
  printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER"; RC=1; }
  { [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q " FAIL"; } || RC=1
}
for m in ${*:-logik bild}; do
  if [ "$m" = bild ]; then
    exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
    run timeout 400 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 --script res://tools/mill_anim_check.gd -- bild
    flock -u 9
  else
    run timeout 400 godot --headless --path . --audio-driver Dummy --script res://tools/mill_anim_check.gd -- logik
  fi
done
[ "$RC" -eq 0 ] || { echo "MILL-ANIM ROT"; exit 1; }
echo "MILL-ANIM OK"
