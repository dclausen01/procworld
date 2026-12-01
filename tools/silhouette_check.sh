#!/usr/bin/env bash
# T174 Etappe 2, Nachtrag: visuelle Abnahme der Silhouette (Bilddifferenz 3,5 km >= 200, 1,2 km 0, Geisterkueste 0, Dreiecke <= 2048, Renders 129/130)
# und Bildpause beim Wechsel < 250 ms (dt je Bild ohne Rasterung, --headless). Welten: SEG_WORLDS (Vorgabe: archipel_gross klein). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
bad=0
for wld in ${SEG_WORLDS:-archipel_gross klein}; do
  echo "== Welt $wld, Pixelproben (llvmpipe)"
  out=$(SEG_WORLD="$wld" SIL_MODE=render timeout "${RENDER_TIMEOUT:-1800}" xvfb-run -a -s "-screen 0 1280x720x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
    --script res://tools/silhouette_check.gd 2>&1)
  rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
  { [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "Welt $wld Pixelproben ROT (Exit $rc)"; bad=1; }
  echo "== Welt $wld, Bildpause (ohne Rasterung)"
  out=$(SEG_WORLD="$wld" SIL_MODE=timing timeout "${RENDER_TIMEOUT:-1800}" \
    godot --headless --path . --audio-driver Dummy --script res://tools/silhouette_check.gd 2>&1)
  rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
  { [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "Welt $wld Bildpause ROT (Exit $rc)"; bad=1; }
done
[ "$bad" -eq 0 ] || { echo "SILHOUETTE-CHECK ROT"; exit 1; }
echo "SILHOUETTE-CHECK OK"
