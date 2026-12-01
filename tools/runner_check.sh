#!/usr/bin/env bash
# T100: Gegner-Angriff. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
out=$(timeout "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/runner_check.gd -- --seed 1337 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|INFO|METRIC|SCRIPT ERROR|Parse Error"
N1=$(printf '%s\n' "$out" | grep -c "^CHECK")
RC=0
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || RC=1
# Zwei-Client-Fall ueber einen echten Hub (procworld-server/tools/t150_test.py); ohne ihn kein OK
HUBT="$(cd .. && pwd)/procworld-server/tools/t150_test.py"
if [ -f "$HUBT" ]; then
  hout=$(timeout 300 python3 "$HUBT" 2>&1); hrc=$?
  printf '%s\n' "$hout" | grep -E "^CHECK|^METRIC"
  N2=$(printf '%s\n' "$hout" | grep -c "^CHECK")
  { [ "$hrc" -eq 0 ] && ! printf '%s\n' "$hout" | grep -q "FAIL"; } || RC=1
else
  echo "FEHLT: $HUBT"; RC=1; N2=0
fi
echo "STEINLAEUFER-PRUEFUNGEN: Godot $N1 + Hub ${N2:-0} = $((N1 + ${N2:-0}))"
[ "$RC" -eq 0 ] || { echo "RUNNER-CHECK ROT"; exit 1; }
echo "RUNNER-CHECK OK"
