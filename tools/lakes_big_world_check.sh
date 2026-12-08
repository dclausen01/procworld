#!/usr/bin/env bash
# T371: Binnenseen in grossen Welten. Teile: daten welt (Vorgabe), bild (Xvfb), "bestand <save.json>". Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
export PW_CFG_PATH="${PW_CFG_PATH:-user://t371_cfg.json}"
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
parts=("${@:-daten}")
[ $# -eq 0 ] && parts=(daten welt)
[ "${parts[0]}" = bestand ] && { run=("bestand $2"); } || run=("${parts[@]}")
bad=0
for mode in "${run[@]}"; do
  log="renders/lakes_big_${mode%% *}.log"
  if [ "$mode" = bild ]; then
    timeout "${RENDER_TIMEOUT:-540}" xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
      --script res://tools/lakes_big_world_check.gd -- $mode >"$log" 2>&1
  else
    timeout "${RENDER_TIMEOUT:-540}" godot --headless --path . --audio-driver Dummy --script res://tools/lakes_big_world_check.gd -- $mode >"$log" 2>&1
  fi
  rc=$?
  grep -E "^(CHECK|METRIC)|SCRIPT ERROR|Parse Error" "$log"
  grep -qE "SCRIPT ERROR|Parse Error" "$log" && { echo "SCRIPT-FEHLER in $mode"; bad=1; }
  { [ "$rc" -eq 0 ] && ! grep -q "^CHECK.* FAIL" "$log"; } || { echo "LAKES-BIG ROT (${mode%% *}, Exit $rc)"; bad=1; }
done
[ "$bad" -eq 0 ] || exit 1
echo "LAKES-BIG OK"
