#!/usr/bin/env bash
# T366: Hinweis "Zu steil" ohne Kletterausruestung. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
out=$(timeout "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 1280x720x24" 9>&- \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/climb_hint_check.gd -- --seed 1337 2>&1)
rc=$?
grep -E "CHECK|INFO|CLIMB-HINT|SCRIPT ERROR|Parse Error" <<<"$out"
grep -qE "SCRIPT ERROR|Parse Error" <<<"$out" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! grep -q "FAIL" <<<"$out"; } || { echo "KLETTER-HINWEIS ROT (Exit $rc)"; exit 1; }
echo "KLETTER-HINWEIS OK"
