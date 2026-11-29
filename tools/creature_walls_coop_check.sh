#!/usr/bin/env bash
# T223 Koop: zwei getrennte Clients (zwei Godot-Prozesse mit eigenem user://) an einem echten Hub (127.0.0.1:18824, Wegwerf-Daten).
# A baut ein Haus neben einer Ruine und weckt die Waechter; beide im Haus: 0 Eindringlinge, 0 Treffer, gleiche Stellen bei beiden (<= 0,05 m). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-$(cd .. && pwd)/procworld-server}
PORT=${PORT:-18824}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/data" "$D/uaA" "$D/uaB" "$D/sync"
cleanup() { kill ${HUBPID:-} ${PA:-} 2>/dev/null; }
trap cleanup EXIT
PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test PW_DODGE=0 python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!
sleep 0.8
run() {  # $1 Rolle
  XDG_DATA_HOME=$D/ua$1 PW_SYNC=$D/sync timeout 600 xvfb-run -a -s "-screen 0 1280x720x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
    --script res://tools/creature_walls_coop_check.gd -- --seed 1337 --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test --role "$1" >"$D/out$1.txt" 2>&1
}
run A & PA=$!
sleep 5
run B; RB=$?
wait $PA; RA=$?
RC=0
for r in A B; do
  echo "== Client $r"
  grep -E "CHECK|METRIC|INFO|ZUSAMMENFASSUNG|SCRIPT ERROR|Parse Error" "$D/out$r.txt"
  grep -q "FAIL" "$D/out$r.txt" && RC=1
done
[ "$RA" -eq 0 ] && [ "$RB" -eq 0 ] || RC=1
grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; tail -20 "$D/hub.log"; RC=1; }
N=$(cat "$D/outA.txt" "$D/outB.txt" | grep -c "^CHECK")
echo "KOOP-PRUEFUNGEN: $N (A rc=$RA, B rc=$RB)"
[ "$RC" -eq 0 ] || { echo "KOOP-WAENDE ROT"; exit 1; }
echo "KOOP-WAENDE OK"
