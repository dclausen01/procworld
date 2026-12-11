#!/usr/bin/env bash
# T403: vier neue Ortsarten. Teile: daten welt zeit bild (Vorgabe alle, nacheinander). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
bad=0
for mode in ${@:-daten regeln welt zeit bild}; do
  log="renders/poi_kinds_$mode.log"
  if [ "$mode" = bild ] || [ "$mode" = zeit ]; then
    timeout "${RENDER_TIMEOUT:-900}" xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
      --script res://tools/poi_kinds_check.gd -- "$mode" >"$log" 2>&1
  else
    timeout "${RENDER_TIMEOUT:-900}" godot --headless --path . --script res://tools/poi_kinds_check.gd -- "$mode" >"$log" 2>&1
  fi
  rc=$?
  grep -E "^(CHECK|METRIC|INFO)|SCRIPT ERROR|Parse Error" "$log"
  grep -qE "SCRIPT ERROR|Parse Error" "$log" && { echo "SCRIPT-FEHLER in $mode"; bad=1; }
  { [ "$rc" -eq 0 ] && ! grep -q "^CHECK.* FAIL" "$log"; } || { echo "POI-KINDS ROT ($mode, Exit $rc)"; bad=1; }
done
[ "$bad" -eq 0 ] || exit 1
echo "POI-KINDS OK"
