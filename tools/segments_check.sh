#!/usr/bin/env bash
# T174 Etappe 1: Archipel-Segmente (Wechsel mit Hysterese, ein Segment im Speicher, Module/Fundstuecke/Aufdeckung je Segment, RSS <= 1,6x).
# Laeuft in der kleinen Welt und in der 10-km-Welt (archipel_gross). SEG_WORLDS ueberschreibt die Liste. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
bad=0
for wld in ${SEG_WORLDS:-klein archipel_gross}; do
  echo "== Welt $wld"
  out=$(SEG_WORLD="$wld" timeout "${RENDER_TIMEOUT:-1200}" xvfb-run -a -s "-screen 0 1280x720x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
    --script res://tools/segments_check.gd 2>&1)
  rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|previously freed|Invalid"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
  { [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "Welt $wld ROT (Exit $rc)"; bad=1; }
done
[ "$bad" -eq 0 ] || { echo "SEGMENTS-CHECK ROT"; exit 1; }
echo "SEGMENTS-CHECK OK"
