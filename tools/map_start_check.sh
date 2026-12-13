#!/usr/bin/env bash
# T415: Karte ab Start, Verwitterte Karte deckt die Heimatinsel auf. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
export PW_SOLO_DIR=$(mktemp -d)
for res in 1280x720 1024x768; do   # wie gespielt (1280x720) und enger Fall (1024x768)
  out=$(timeout "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 ${res}x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution "$res" \
    --script res://tools/map_start_check.gd 2>&1)
  rc=$?
  echo "== Fenster $res"
  printf '%s\n' "$out" | grep -E "^(CHECK|METRIC|INFO|ZUSAMMENFASSUNG)|SCRIPT ERROR|Parse Error"
  printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER"; exit 1; }
  { [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "^CHECK.* FAIL"; } || { echo "MAP-START ROT (Exit $rc, $res)"; exit 1; }
done
echo "MAP-START OK"
