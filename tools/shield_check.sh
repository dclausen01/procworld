#!/usr/bin/env bash
# T149: Schild. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
out=$(timeout "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/shield_check.gd -- --seed 1337 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|INFO|METRIC|SCRIPT ERROR|Parse Error"
N1=$(printf '%s\n' "$out" | grep -c "^CHECK")
RC=0
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || RC=1
# T149-Nachtrag: der Zwei-Client-Fall laeuft ueber einen echten Hub (procworld-server/tools/t149_test.py); ohne ihn kein OK
HUBT="$(cd .. && pwd)/procworld-server/tools/t149_test.py"
if [ -f "$HUBT" ]; then
  hout=$(timeout 300 python3 "$HUBT" 2>&1); hrc=$?
  printf '%s\n' "$hout" | grep -E "^CHECK|^METRIC"
  N2=$(printf '%s\n' "$hout" | grep -c "^CHECK")
  { [ "$hrc" -eq 0 ] && ! printf '%s\n' "$hout" | grep -q "FAIL"; } || RC=1
  for need in "N1 B steht" "N2 A blockt" "N2 Gegenprobe" "N3 A mit Schild ausserhalb" "N3 A ausserhalb der Reichweite" "N4 Anna blockt" "N2 Hub-Log: Block-Zeilen fuer A"; do
    printf '%s\n' "$hout" | grep -q "CHECK $need.* OK" || { echo "FEHLT Nachweis: $need"; RC=1; }
  done
else
  echo "FEHLT: $HUBT (Zwei-Client-Fall)"; RC=1; N2=0
fi
echo "SCHILD-PRUEFUNGEN: Godot $N1 + Hub ${N2:-0} = $((N1 + ${N2:-0}))"
[ "$RC" -eq 0 ] || { echo "SCHILD-CHECK ROT"; exit 1; }
echo "SCHILD-CHECK OK"
