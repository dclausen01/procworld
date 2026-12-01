#!/usr/bin/env bash
# T224: Pfeiltreffer macht Feind. Godot (tools/arrow_aggro_check.gd, lokale KI) + Hub (procworld-server/tools/t224_test.py)
# + Koop mit zwei Clients an einem echten Hub (tools/arrow_aggro_coop_check.sh). Exit 1 bei FAIL.
# Gegenprobe: dieselben Pruefungen am alten Stand (Client-Worktree vor T224, SRV auf den alten Hub) muessen rot sein (0,00 m).
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-$(cd .. && pwd)/procworld-server}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
RC=0
(
  exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
  flock 9
  timeout "${CHECK_TIMEOUT:-600}" godot --headless --path . --audio-driver Dummy --script res://tools/arrow_aggro_check.gd 2>&1
) > "${TMPDIR:-/tmp}/arrow_aggro_$$.txt"
rc=$?
out=$(cat "${TMPDIR:-/tmp}/arrow_aggro_$$.txt"); rm -f "${TMPDIR:-/tmp}/arrow_aggro_$$.txt"
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|ZUSAMMENFASSUNG|SCRIPT ERROR|Parse Error"
N1=$(printf '%s\n' "$out" | grep -c "^CHECK")
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || RC=1
N2=0
if [ -z "${T224_ONLY_LOCAL:-}" ]; then
  HUBT="$SRV/tools/t224_test.py"
  if [ -f "$HUBT" ]; then
    hout=$(timeout 300 python3 "$HUBT" --hub "$SRV/hub.py" 2>&1); hrc=$?
    printf '%s\n' "$hout" | grep -E "^CHECK|^METRIC|^INFO|Traceback|Error"
    N2=$(printf '%s\n' "$hout" | grep -c "^CHECK")
    { [ "$hrc" -eq 0 ] && ! printf '%s\n' "$hout" | grep -q "FAIL"; } || RC=1
  else
    echo "FEHLT: $HUBT"; RC=1
  fi
  SRV="$SRV" tools/arrow_aggro_coop_check.sh; crc=$?
  [ "$crc" -eq 0 ] || RC=1
fi
echo "T224-PRUEFUNGEN: Godot $N1 + Hub $N2 (+ Koop)"
[ "$RC" -eq 0 ] || { echo "ARROW-AGGRO ROT"; exit 1; }
echo "ARROW-AGGRO OK"
