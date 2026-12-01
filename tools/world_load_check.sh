#!/usr/bin/env bash
# T88: Ladezeit/Speicher/Uebersichtsrender einer Welt. Aufruf: tools/world_load_check.sh [klein|archipel]
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
out=$(timeout "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/world_load_check.gd -- --seed 1337 --world "${1:-archipel}" 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "METRIC|CHECK|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL" || { echo "WELT-CHECK ROT (Exit $rc)"; exit 1; }
