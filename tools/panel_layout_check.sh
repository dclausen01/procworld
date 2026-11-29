#!/usr/bin/env bash
# T92: Panel-Layout in 1120x720 und 1280x720. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
rc_all=0
for res in 1120x720 1280x720; do
  out=$(timeout "${RENDER_TIMEOUT:-300}" xvfb-run -a -s "-screen 0 ${res}x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution "$res" \
    --script res://tools/panel_layout_check.gd -- --seed 1337 2>&1)
  rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|SCRIPT ERROR"
  if [ "$rc" -ne 0 ] || printf '%s\n' "$out" | grep -q "FAIL"; then rc_all=1; fi
done
[ "$rc_all" -eq 0 ] || { echo "PANEL-CHECK ROT"; exit 1; }
