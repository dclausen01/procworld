#!/usr/bin/env bash
# T320: ortsgebundene Ressourcen je Inseltyp und Freischaltart material (daten, welt, bau, bild, bild2; Standard alle). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
bad=0
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
for mode in ${@:-daten welt bau bild bild2}; do
  log="renders/island_resource_$mode.log"
  if [ "$mode" = bild ] || [ "$mode" = bild2 ]; then
    XDG_DATA_HOME=$D timeout "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
      --script res://tools/island_resource_check.gd -- "$mode" </dev/null >"$log" 2>&1
  else
    XDG_DATA_HOME=$D timeout "${RENDER_TIMEOUT:-600}" godot --headless --path . --script res://tools/island_resource_check.gd -- "$mode" </dev/null >"$log" 2>&1
  fi
  rc=$?
  grep -E "^(CHECK|METRIC|INFO|ZUSAMMENFASSUNG)|SCRIPT ERROR|Parse Error" "$log"
  grep -qE "SCRIPT ERROR|Parse Error" "$log" && { echo "SCRIPT-FEHLER in $mode"; bad=1; }
  { { [ "$rc" -eq 0 ] || [ "$rc" -eq 137 ]; } && grep -q "^ZUSAMMENFASSUNG 0 " "$log"; } || { echo "INSELGUT ROT ($mode, Exit $rc)"; bad=1; }
done
[ "$bad" -eq 0 ] || exit 1
echo "INSELGUT OK"
