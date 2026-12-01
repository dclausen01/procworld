#!/usr/bin/env bash
# T161: Gegner reagieren auf den Bogen: lokal (tools/dodge_check.gd), Hub (procworld-server/tools/t161_test.py), Koop (tools/dodge_hub_check.sh). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
out=$(timeout 500 godot --headless --path . --audio-driver Dummy --script res://tools/dodge_check.gd 2>&1); rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
N1=$(printf '%s\n' "$out" | grep -c "^CHECK")
RC=0
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || RC=1
HUBT="$(cd .. && pwd)/procworld-server/tools/t161_test.py"
hout=$(timeout 200 python3 "$HUBT" 2>&1); hrc=$?
printf '%s\n' "$hout" | grep -E "^CHECK|^METRIC"
N2=$(printf '%s\n' "$hout" | grep -c "^CHECK")
{ [ "$hrc" -eq 0 ] && ! printf '%s\n' "$hout" | grep -q "FAIL"; } || RC=1
exec 9>&-
N3=0
if [ -f tools/dodge_hub_check.sh ]; then
  kout=$(bash tools/dodge_hub_check.sh 2>&1); krc=$?
  printf '%s\n' "$kout" | grep -E "^CHECK|^METRIC|ROT"
  N3=$(printf '%s\n' "$kout" | grep -c "^CHECK")
  [ "$krc" -eq 0 ] || RC=1
fi
echo "AUSWEICH-PRUEFUNGEN: Godot $N1 + Hub $N2 + Koop $N3 = $((N1 + N2 + N3))"
[ "$RC" -eq 0 ] || { echo "DODGE-CHECK ROT"; exit 1; }
echo "DODGE-CHECK OK"
