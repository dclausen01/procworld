#!/usr/bin/env bash
# T121: Offline-Bauten nachspielen (echter Hub auf 127.0.0.1:18767, Wegwerf-Daten). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18767}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); S=$D/sync; mkdir -p "$S" "$D/data" "$D/ua"
START=$(date +%s)
cleanup() { kill ${HUBPID:-} ${CPID:-} 2>/dev/null; }
trap cleanup EXIT
fail() { echo "OFFLINE FEHLER: $1"; grep -E 'CHECK|SCRIPT ERROR|Parse Error|FEHLER' "$D/a.log" | tail -25; tail -8 "$D/hub.log"; exit 1; }
wait_mark() { while [ ! -e "$S/$1" ]; do sleep 0.2; [ $(( $(date +%s) - START )) -gt 100 ] && fail "Zeitueberschreitung bei $1"; done; }
start_hub() { PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!; sleep 0.8; }
start_hub
XDG_DATA_HOME=$D/ua timeout 95 godot --headless --path . --audio-driver Dummy --script res://tools/offline_check.gd -- --seed 1337 --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test --join-name Anna --sync "$S" > "$D/a.log" 2>&1 &
CPID=$!
wait_mark a_ready
kill -TERM $HUBPID; wait $HUBPID 2>/dev/null; HUBPID=
touch "$S/hub_down"
wait_mark a_offline
read X Y Z R < "$S/a_offline"
start_hub
python3 "$SRV/tools/hub_bot.py" 127.0.0.1:$PORT testwelt test Zoe --place floor $X $Y $Z $R --hold 1 > "$D/zoe.log" 2>&1 || fail "Zoe: $(cat "$D/zoe.log")"
touch "$S/hub_back"
wait_mark a_done
wait $CPID; RC=$?
CPID=
grep -E "^CHECK|^METRIC|SCRIPT ERROR|Parse Error|ALLES OK|FEHLER" "$D/a.log" | cut -c1-260
[ "$RC" -eq 0 ] && ! grep -q "FAIL" "$D/a.log" || fail "Pruefungen rot (Exit $RC)"
echo "OFFLINE OK ($(( $(date +%s) - START )) s)"
