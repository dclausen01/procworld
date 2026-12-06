#!/usr/bin/env bash
# T306: Gegner je Inseltyp. Godot kopflos (Spielwerte) + xvfb (Pixel, Render 128) + Hub (procworld-server/tools/island_enemies_test.py, Pflicht). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
RC=0
out=$(timeout 1500 godot --headless --path . --audio-driver Dummy --script res://tools/island_enemies_check.gd 2>&1); rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|ZUSAMMENFASSUNG"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; RC=1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || RC=1
N1=$(printf '%s\n' "$out" | grep -c "^CHECK")
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
out=$(timeout 900 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/island_enemies_check.gd 2>&1); rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|ZUSAMMENFASSUNG"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; RC=1; }
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || RC=1
N2=$(printf '%s\n' "$out" | grep -c "^CHECK")
SRVDIR="${SRV:-$(cd .. && pwd)/procworld-server}"
HUBT="$SRVDIR/tools/island_enemies_test.py"
if [ -f "$HUBT" ]; then
  hout=$(timeout 300 python3 "$HUBT" 2>&1); hrc=$?
  printf '%s\n' "$hout" | grep -E "^CHECK|^METRIC"
  N3=$(printf '%s\n' "$hout" | grep -c "^CHECK")
  { [ "$hrc" -eq 0 ] && ! printf '%s\n' "$hout" | grep -q "FAIL"; } || RC=1
else
  echo "FEHLT: $HUBT"; RC=1; N3=0
fi
echo "INSELGEGNER-PRUEFUNGEN: kopflos $N1 + Bild $N2 + Hub $N3 = $((N1 + N2 + N3))"
[ "$RC" -eq 0 ] || { echo "ISLAND-ENEMIES-CHECK ROT"; exit 1; }
echo "ISLAND-ENEMIES-CHECK OK"
