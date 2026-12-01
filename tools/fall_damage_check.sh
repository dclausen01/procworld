#!/usr/bin/env bash
# T218: Fallschaden ab 10 m (ein Viertel je volle 10 m, hoechstens 8), roter Flash wie beim Gegnertreffer. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
out=$(timeout 900 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/fall_damage_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|INFO|METRIC|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL" || { echo "FALL-DAMAGE ROT (Exit $rc)"; exit 1; }
echo "FALL-DAMAGE OK"
