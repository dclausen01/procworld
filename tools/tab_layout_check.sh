#!/usr/bin/env bash
# T182: Tab-Menue kompakt und gegliedert. Erst die Hoehe des Inventar-Inhalts im alten Stand (Worktree von TAB_OLD, Vorgabe 6edaec0 = letzter Stand
# vor T181/T182, gleiche Inventarliste), dann die Abnahme im Arbeitsstand (Raster, Trennlinien per Pixelprobe, kein abgeschnittener Text, Gepaeck-Knoepfe,
# Tastatur, Scrollen, Render 134). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
W=$(mktemp -d)/alt
cleanup() { git worktree remove --force "$W" >/dev/null 2>&1; }
trap cleanup EXIT
git worktree add -q "$W" "${TAB_OLD:-6edaec0}" || exit 1
cp tools/tab_layout_check.gd "$W/tools/tab_layout_check.gd"
(cd "$W" && godot --headless --path . --import >/dev/null 2>&1)
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
run() { timeout "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 --script res://tools/tab_layout_check.gd -- "$@" 2>&1; }
old=$(cd "$W" && run messen)
oh=$(printf '%s\n' "$old" | sed -n 's/^RESULT inv_h=\([0-9.]*\).*/\1/p' | head -1)
echo "== alter Stand ($(git rev-parse --short "${TAB_OLD:-6edaec0}")): Hoehe des Inventar-Inhalts ${oh:-?} px"
[ -n "$oh" ] || { printf '%s\n' "$old" | grep -E "SCRIPT ERROR|Parse Error" ; echo "TAB-LAYOUT-CHECK ROT (alter Stand nicht gemessen)"; exit 1; }
out=$(TAB_OLD_H="$oh" run)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "TAB-LAYOUT-CHECK ROT (Exit $rc)"; exit 1; }
echo "TAB-LAYOUT-CHECK OK"
