#!/usr/bin/env bash
# T243: Ueberfahrt ohne Luecke (Silhouette oder echte Kueste an jedem 50-m-Punkt >= 200 px, 3 Wechsel).
# Vorgabe 10-km-Welt (archipel_gross); SEG_WORLDS="klein archipel_gross" fuer mehrere. GAP_MODE=handoff|west2|deny, GAP_FROM fuer Teilstrecken. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
bad=0
for wld in ${SEG_WORLDS:-archipel_gross}; do
  echo "== Welt $wld"
  out=$(SEG_WORLD="$wld" timeout "${RENDER_TIMEOUT:-2400}" xvfb-run -a -s "-screen 0 1280x720x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
    --script res://tools/segment_gap_check.gd 2>&1)
  rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|ROW|FRAME|SCRIPT ERROR|Parse Error|previously freed|Invalid"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
  { [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "Welt $wld ROT (Exit $rc)"; bad=1; }
done
[ "$bad" -eq 0 ] || { echo "SEGMENT-GAP-CHECK ROT"; exit 1; }
echo "SEGMENT-GAP-CHECK OK"
