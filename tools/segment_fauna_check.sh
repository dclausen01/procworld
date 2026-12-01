#!/usr/bin/env bash
# T188a (Befund Dennis): Kreaturen im fremden Segment wie daheim - Tempo, Aggro, Treffer, Gegenangriff, Beute; ohne Spieler keine Simulation.
# Eigener Hub auf 127.0.0.1:18803 (Wegwerf-Daten, STAT-Zeilen alle 2 s). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18803}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/data" "$D/ua"
PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data PW_STAT_S=2 PW_DODGE=0 WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!
trap 'kill $HUBPID 2>/dev/null' EXIT
sleep 0.8
out=$(XDG_DATA_HOME=$D/ua timeout 900 godot --headless --path . --audio-driver Dummy --script res://tools/segment_fauna_check.gd -- --hub 127.0.0.1:$PORT --hub-log "$D/hub.log" 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
echo "INFO Hub-Log (Segmente, Schaden):"; grep -E "SEGMENT |Kreaturen in|SCHADEN|STAT-SEG" "$D/hub.log" | sed 's/^/  /' | tail -25
grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; grep -A15 Traceback "$D/hub.log" | head -40; exit 1; }
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL" || { echo "SEGMENT-FAUNA ROT (Exit $rc)"; tail -8 "$D/hub.log"; exit 1; }
echo "SEGMENT-FAUNA OK"
