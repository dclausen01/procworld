#!/usr/bin/env bash
# T151: Ruinenwaechter. Godot (tools/guard_check.gd) + Zwei-Client-Fall am echten Hub (procworld-server/tools/t151_test.py); ohne ihn kein OK. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
out=$(timeout "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/guard_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
N1=$(printf '%s\n' "$out" | grep -c "^CHECK")
RC=0
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || RC=1
HUBT="$(cd .. && pwd)/procworld-server/tools/t151_test.py"
for c in /root/Projekte/procworld-server/tools/t151_test.py /root/pw-t234-srv/tools/t151_test.py; do
  [ -f "$HUBT" ] || [ ! -f "$c" ] || HUBT="$c"
done
if [ -f "$HUBT" ]; then
  hout=$(timeout 300 python3 "$HUBT" 2>&1); hrc=$?
  printf '%s\n' "$hout" | grep -E "^CHECK|^METRIC"
  N2=$(printf '%s\n' "$hout" | grep -c "^CHECK")
  { [ "$hrc" -eq 0 ] && ! printf '%s\n' "$hout" | grep -q "FAIL"; } || RC=1
else
  echo "FEHLT: $HUBT"; RC=1; N2=0
fi
echo "WAECHTER-PRUEFUNGEN: Godot $N1 + Hub ${N2:-0} = $((N1 + ${N2:-0}))"
[ "$RC" -eq 0 ] || { echo "GUARD-CHECK ROT"; exit 1; }
echo "GUARD-CHECK OK"
