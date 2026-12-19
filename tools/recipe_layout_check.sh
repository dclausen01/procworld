#!/usr/bin/env bash
# T473: Rezeptmenue und Overlays ohne Minikarte, Kompass, Hub-Zeile - auch nach Wechsel auf Breitbild. Bild unter xvfb mit Render-Sperre. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
out=$(XDG_DATA_HOME=$D timeout "${RENDER_TIMEOUT:-900}" xvfb-run -a -s "-screen 0 2560x1080x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/recipe_layout_check.gd -- --seed 1337 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|INFO|SCRIPT ERROR|Parse Error|Invalid"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q " FAIL"; } || { echo "RECIPE-LAYOUT-CHECK ROT (Exit $rc)"; exit 1; }
echo "RECIPE-LAYOUT OK"
