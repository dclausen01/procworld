#!/usr/bin/env bash
# T223: Gegner laufen nicht durch gebaute Waende. Godot (tools/creature_walls_check.gd, lokale KI) + Hub (procworld-server/tools/t223_test.py)
# + Koop mit zwei Clients an einem echten Hub (tools/creature_walls_coop_check.sh). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-$(cd .. && pwd)/procworld-server}
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
RC=0
(
  exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
  flock 9
  timeout "${RENDER_TIMEOUT:-900}" xvfb-run -a -s "-screen 0 1280x720x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
    --script res://tools/creature_walls_check.gd 2>&1
) > "${TMPDIR:-/tmp}/creature_walls_$$.txt"
rc=$?
out=$(cat "${TMPDIR:-/tmp}/creature_walls_$$.txt"); rm -f "${TMPDIR:-/tmp}/creature_walls_$$.txt"
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|ZUSAMMENFASSUNG|SCRIPT ERROR|Parse Error"
N1=$(printf '%s\n' "$out" | grep -c "^CHECK")
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || RC=1
if [ -z "${T223_ONLY_LOCAL:-}" ]; then
  HUBT="$SRV/tools/t223_test.py"
  if [ -f "$HUBT" ]; then
    hout=$(timeout 300 python3 "$HUBT" --hub "$SRV/hub.py" 2>&1); hrc=$?
    printf '%s\n' "$hout" | grep -E "^CHECK|^METRIC|Traceback|Error"
    N2=$(printf '%s\n' "$hout" | grep -c "^CHECK")
    { [ "$hrc" -eq 0 ] && ! printf '%s\n' "$hout" | grep -q "FAIL"; } || RC=1
  else
    echo "FEHLT: $HUBT"; RC=1; N2=0
  fi
  SRV="$SRV" tools/creature_walls_coop_check.sh; crc=$?
  [ "$crc" -eq 0 ] || RC=1
fi
echo "T223-PRUEFUNGEN: Godot $N1 + Hub ${N2:-0} (+ Koop)"
[ "$RC" -eq 0 ] || { echo "CREATURE-WALLS ROT"; exit 1; }
echo "CREATURE-WALLS OK"
