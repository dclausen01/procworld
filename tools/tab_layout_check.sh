#!/usr/bin/env bash
# T182/T438: Tab-Menue kompakt und gegliedert. 1280x720: volle Abnahme (Raster, Trennlinien per Pixelprobe, kein abgeschnittener Text, Gepaeck-Knoepfe,
# Tastatur, Scrollen, Render 134) plus die Hoehenregel aus dem Nutzen (T438); 1024x768 und 640x480: nur die Hoehenregel (Argument hoehe).
# Die alte Regel "92 % des alten Stands" (T59) ist ersetzt. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
bad=0
for res in 1280x720 1024x768 640x480; do
  args=(); [ "$res" = 1280x720 ] || args=(hoehe)
  out=$(XDG_DATA_HOME=$D timeout "${RENDER_TIMEOUT:-300}" xvfb-run -a -s "-screen 0 ${res}x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution "$res" \
    --script res://tools/tab_layout_check.gd -- "${args[@]}" 2>&1)
  rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|MEASURE|INFO|SCRIPT ERROR|Parse Error"
  printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
  { [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || bad=1
done
[ "$bad" -eq 0 ] || { echo "TAB-LAYOUT-CHECK ROT"; exit 1; }
echo "TAB-LAYOUT-CHECK OK"
