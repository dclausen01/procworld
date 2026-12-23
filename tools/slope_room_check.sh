#!/usr/bin/env bash
# T538: Raum am Hang innen begehbar, kein Gelaende und kein Erdstreifen im Raum, Wandfuss dicht. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
out=$(XDG_DATA_HOME=$D timeout "${RENDER_TIMEOUT:-920}" xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy \
  --resolution 1280x720 --script res://tools/slope_room_check.gd 9>&- 2>&1); rc=$?
grep -E "CHECK|INFO|SCRIPT ERROR|Parse Error|SLOPE-ROOM" <<<"$out"
{ [ $rc -eq 0 ] && ! grep -qE "FAIL|SCRIPT ERROR|Parse Error" <<<"$out"; } || { echo "SLOPE-ROOM ROT (Exit $rc)"; exit 1; }
