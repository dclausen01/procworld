#!/usr/bin/env bash
# T87: Messblock Gelaende-Kacheln: Einzelmesh (legacy) gegen Kacheln mit LOD. Renders 68_*, Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
rc_all=0
for mode in legacy chunked compare; do
  out=$(timeout "${RENDER_TIMEOUT:-400}" xvfb-run -a -s "-screen 0 1280x720x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
    --script res://tools/chunk_check.gd -- --seed 1337 --mode $mode 2>&1)
  rc=$?
  printf '%s\n' "$out" | grep -E "METRIC|CHECK|SCRIPT ERROR|Parse Error"
  if [ "$rc" -ne 0 ] || printf '%s\n' "$out" | grep -q "FAIL"; then rc_all=1; fi
done
[ "$rc_all" -eq 0 ] || { echo "CHUNK-CHECK ROT"; exit 1; }
