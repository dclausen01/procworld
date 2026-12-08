#!/usr/bin/env bash
# T372: Topf auf dem Feuer (Sitz, Flamme, Fuellstand, Dampf, Ring, Hinweise), Xvfb. Bilder in renders/t372_*.png. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
export PW_CFG_PATH="${PW_CFG_PATH:-user://t372_cfg.json}"
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
log=renders/pot_visual.log
timeout "${RENDER_TIMEOUT:-570}" xvfb-run -a -s "-screen 0 640x360x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 640x360 \
  --script res://tools/pot_visual_check.gd >"$log" 2>&1
rc=$?
grep -E "^(CHECK|METRIC)|SCRIPT ERROR|Parse Error|at: .*res://" "$log" | cut -c1-300
if [ "$rc" -ne 0 ] || grep -qE "SCRIPT ERROR|Parse Error|^CHECK.* FAIL" "$log"; then echo "POT-VISUAL ROT (Exit $rc)"; exit 1; fi
echo "POT-VISUAL OK"
