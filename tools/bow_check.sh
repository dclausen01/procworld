#!/usr/bin/env bash
# T152: Bogen lokal (tools/bow_check.gd) + Koop am echten Hub (tools/bow_hub_check.sh). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
out=$(timeout "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/bow_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
N1=$(printf '%s\n' "$out" | grep -c "^CHECK")
RC=0
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || RC=1
HUBT="$(cd .. && pwd)/procworld-server/tools/t152_test.py"
if [ -f "$HUBT" ]; then
  hout=$(timeout 300 python3 "$HUBT" 2>&1); hrc=$?
  printf '%s\n' "$hout" | grep -E "^CHECK|^METRIC"
  N2=$(printf '%s\n' "$hout" | grep -c "^CHECK")
  { [ "$hrc" -eq 0 ] && ! printf '%s\n' "$hout" | grep -q "FAIL"; } || RC=1
else
  echo "FEHLT: $HUBT"; RC=1; N2=0
fi
# Koop mit zwei Spiel-Clients am echten Hub
exec 9>&-   # Render-Sperre freigeben: bow_hub_check.sh nimmt sie selbst
kout=$(bash tools/bow_hub_check.sh 2>&1); krc=$?
printf '%s\n' "$kout" | grep -E "^CHECK|^METRIC"
N3=$(printf '%s\n' "$kout" | grep -c "^CHECK")
[ "$krc" -eq 0 ] || RC=1
echo "BOGEN-PRUEFUNGEN: Godot $N1 + Hub ${N2:-0} + Koop ${N3:-0} = $((N1 + ${N2:-0} + ${N3:-0}))"
[ "$RC" -eq 0 ] || { echo "BOW-CHECK ROT"; exit 1; }
echo "BOW-CHECK OK"
