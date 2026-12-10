#!/usr/bin/env bash
# T376: Autopilot auf hoher See (P). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
out=$(timeout 500 godot --headless --path . --script res://tools/autopilot_check.gd 2>&1)
rc=$?
mkdir -p renders
for res in 1280x720 1024x768; do   # Anzeige im Bild (T391: in den Fenstergroessen, in denen gespielt wird)
  pic=$(flock "${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}" timeout 400 xvfb-run -a -s "-screen 0 ${res}x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution $res --script res://tools/autopilot_check.gd -- bild 2>&1)
  prc=$?
  out="$out"$'\n'"$pic"
  [ "$prc" -eq 0 ] || rc=1
done
printf '%s\n' "$out" | grep -E "CHECK|INFO|METRIC|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL" || { echo "AUTOPILOT ROT (Exit $rc)"; exit 1; }
echo "AUTOPILOT OK"
