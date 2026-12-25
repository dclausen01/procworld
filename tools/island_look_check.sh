#!/usr/bin/env bash
# T548: jeder Inseltyp mit eigener Form (Hoehe, Steilheit, Tuempel, Wald, Bild; alte Welten, Heimat und Vulkan unveraendert). Teil daten kopflos, Teile bild und umriss (Nachbarinsel am Horizont) unter xvfb. Exit 1 bei FAIL.
# Aufruf: tools/island_look_check.sh [daten|bild|umriss]; LOOK_BIS=3 rechnet nur die ersten 3 statt 20 Welten (Voreinstellung)
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
rc_all=0
for part in ${1:-daten bild umriss}; do
  if [ "$part" = daten ]; then   # zwei Haelften nebeneinander (je ein Kern)
    bis=${LOOK_BIS:-20}; T=$(mktemp -d); rc=0
    if [ "$bis" -gt 10 ]; then
      timeout "${CHECK_TIMEOUT:-1500}" godot --headless --path . --script res://tools/island_look_check.gd -- daten von=11 "bis=$bis" >"$T/b" 2>&1 & pid=$!
    fi
    timeout "${CHECK_TIMEOUT:-1500}" godot --headless --path . --script res://tools/island_look_check.gd -- daten "bis=$((bis > 10 ? 10 : bis))" >"$T/a" 2>&1 || rc=1
    [ "$bis" -gt 10 ] && { wait "$pid" || rc=1; }
    out=$(cat "$T"/*); rm -r "$T"
  else
    exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
    out=$(timeout "${RENDER_TIMEOUT:-1500}" xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy \
      --resolution 1280x720 --script res://tools/island_look_check.gd -- "$part" 2>&1); rc=$?
  fi
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|SCRIPT ERROR|Parse Error"
  printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER"; rc_all=1; }
  { [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q " FAIL "; } || rc_all=1
done
[ "$rc_all" -eq 0 ] && echo "ISLAND-LOOK OK" || { echo "ISLAND-LOOK ROT"; exit 1; }
