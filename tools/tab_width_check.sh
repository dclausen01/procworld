#!/usr/bin/env bash
# T416: Tab-Menue-Breiten in drei Fenstergroessen (im Bild gemessen). Argument --messen: nur Zahlen (fuer den alten Stand). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders docs/bilder tools/fixtures
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
export PW_SOLO_DIR=$(mktemp -d)
bad=0
for res in 1280x720 1024x768 640x480; do
  out=$(timeout "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 ${res}x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution "$res" \
    --script res://tools/tab_width_check.gd -- "$@" 2>&1)
  rc=$?
  printf '%s\n' "$out" | grep -E "^(CHECK|MEASURE|INFO)|SCRIPT ERROR|Parse Error"
  printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER"; exit 1; }
  { [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "^CHECK.* FAIL"; } || bad=1
done
[ "$bad" -eq 0 ] || { echo "TAB-WIDTH ROT"; exit 1; }
echo "TAB-WIDTH OK"
