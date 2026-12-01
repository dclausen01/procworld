#!/usr/bin/env bash
# T174 Etappe 3, seit T193 allein: Ueberfahrt ueber den Hub (eigener Hub auf 127.0.0.1:18801, Wegwerf-Daten, zwei Welten). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18801}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/data" "$D/ua"
cleanup() { kill ${HUBPID:-} 2>/dev/null; }
trap cleanup EXIT
PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!
sleep 0.8
out=$(XDG_DATA_HOME=$D/ua timeout 480 godot --headless --path . --audio-driver Dummy --script res://tools/segment_group_check.gd -- --seed 1337 --world klein --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
echo "INFO Hub-Log (Ueberfahrt):"; grep "UEBERFAHRT" "$D/hub.log" | sed 's/^/  /'
grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; tail -20 "$D/hub.log"; exit 1; }
grep -q "UEBERFAHRT Anna allein nach 1/0" "$D/hub.log" || { echo "CHECK Hub-Log FAIL (keine Zeile 'UEBERFAHRT Anna allein nach 1/0')"; rc=1; }
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL" || { echo "SEGMENT-GROUP ROT (Exit $rc)"; tail -5 "$D/hub.log"; exit 1; }
echo "SEGMENT-GROUP OK"
