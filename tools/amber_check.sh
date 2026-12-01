#!/usr/bin/env bash
# T159: Bernsteinherz lokal (tools/amber_check.gd) + Koop (tools/amber_hub_check.sh). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
ALL=""
RC=0
for pick in x; do
  out=$(timeout "${RENDER_TIMEOUT:-200}" xvfb-run -a -s "-screen 0 1280x720x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
    --script res://tools/amber_check.gd 2>&1)
  rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
  { [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || RC=1
done
exec 9>&-   # Render-Sperre freigeben: amber_hub_check.sh nimmt sie selbst
kout=$(bash tools/amber_hub_check.sh 2>&1); krc=$?
printf '%s\n' "$kout" | grep -E "^CHECK|^METRIC"
[ "$krc" -eq 0 ] || RC=1
[ "$RC" -eq 0 ] || { echo "AMBER-CHECK ROT"; exit 1; }
echo "AMBER-CHECK OK"
