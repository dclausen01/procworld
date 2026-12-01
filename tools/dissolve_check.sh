#!/usr/bin/env bash
# T165: Todeseffekt (Pixelprobe, Render 116), danach Koop (dissolve_hub_check.sh). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
out=$(timeout "${RENDER_TIMEOUT:-300}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/dissolve_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
RC=0
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || RC=1
exec 9>&-   # Sperre freigeben: der Koop-Lauf nimmt sie selbst
kout=$(bash tools/dissolve_hub_check.sh 2>&1); krc=$?
printf '%s\n' "$kout" | grep -E "^CHECK|^METRIC"
[ "$krc" -eq 0 ] || RC=1
[ "$RC" -eq 0 ] || { echo "DISSOLVE-CHECK ROT"; exit 1; }
echo "DISSOLVE-CHECK OK"
