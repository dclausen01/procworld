#!/usr/bin/env bash
# T357: Axt in der Hand. Teile: masse bild (Vorgabe beide, nacheinander). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
export PW_CFG_PATH="${PW_CFG_PATH:-user://t357_cfg.json}"   # die Spieler-Datei bleibt unberuehrt
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
bad=0
for mode in ${@:-masse bild}; do
  log="renders/hand_tool_$mode.log"
  timeout "${RENDER_TIMEOUT:-560}" xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
    --script res://tools/hand_tool_check.gd -- "$mode" >"$log" 2>&1
  rc=$?
  grep -E "^(CHECK|METRIC|INFO)|SCRIPT ERROR|SHADER ERROR|Parse Error" "$log"
  grep -qE "SCRIPT ERROR|SHADER ERROR|Parse Error" "$log" && { echo "SCRIPT-/SHADER-FEHLER in $mode"; bad=1; }
  { [ "$rc" -eq 0 ] && ! grep -q "^CHECK.* FAIL" "$log"; } || { echo "HAND-TOOL ROT ($mode, Exit $rc)"; bad=1; }
done
[ "$bad" -eq 0 ] || exit 1
echo "HAND-TOOL OK"
