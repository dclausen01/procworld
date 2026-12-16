#!/usr/bin/env bash
# T426 Etappe 2: Landmarken aus 150 m im Bild (Rauchsaeule Huette/Signalfeuer, Turmbanner). Rendert unter Xvfb. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
log=renders/landmarks.log
timeout "${RENDER_TIMEOUT:-1800}" xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/landmarks_check.gd >"$log" 2>&1
rc=$?
grep -E "^(CHECK|METRIC|INFO)|SCRIPT ERROR|Parse Error" "$log" | cut -c1-300
{ [ "$rc" -eq 0 ] && ! grep -qE "^CHECK.* FAIL|SCRIPT ERROR|Parse Error" "$log"; } || { echo "LANDMARKS ROT (Exit $rc)"; exit 1; }
echo "LANDMARKS OK"
