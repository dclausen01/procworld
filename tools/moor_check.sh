#!/usr/bin/env bash
# T547: Moorinsel (Tuempel, flach, dichter Wald, eigene Farben; alte Welten unveraendert). Teil daten kopflos, Teil bild unter xvfb. Exit 1 bei FAIL.
# Aufruf: tools/moor_check.sh [daten|bild]; MOOR_BIS=3 rechnet nur die ersten 3 statt 20 Inseln (Voreinstellung)
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
rc_all=0
for part in ${1:-daten bild}; do
  if [ "$part" = daten ]; then
    out=$(timeout "${CHECK_TIMEOUT:-1500}" godot --headless --path . --script res://tools/moor_check.gd -- daten "bis=${MOOR_BIS:-20}" 2>&1); rc=$?
  else
    exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
    out=$(timeout "${RENDER_TIMEOUT:-1500}" xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy \
      --resolution 1280x720 --script res://tools/moor_check.gd -- bild 2>&1); rc=$?
  fi
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|SCRIPT ERROR|Parse Error"
  printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER"; rc_all=1; }
  { [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q " FAIL "; } || rc_all=1
done
[ "$rc_all" -eq 0 ] && echo "MOOR OK" || { echo "MOOR ROT"; exit 1; }
