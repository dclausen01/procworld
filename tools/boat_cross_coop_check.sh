#!/usr/bin/env bash
# T452 (Nachlauf): Autopilot ueber die Segmentgrenze im Koop - eigener Hub auf 127.0.0.1:18803 mit Wegwerf-Daten (Welt testwelt, Passwort test),
# zwei Godot-Prozesse (Anna segelt, Ben bleibt daheim), Client-Daten in Wegwerf-Ordnern. Zeitbudget (wie T450): jeder Marker bis 180 s nach dem
# vorigen, Gesamtgrenze 600 s; jede erreichte Marke schreibt "MARKER <name> <Sekunden seit Start>". Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18803}
MARKER_S=${MARKER_S:-180}
TOTAL_S=${TOTAL_S:-600}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); S=$D/sync; mkdir -p "$S" "$D/data" "$D/ua" "$D/ub"
START=$(date +%s); LAST=$START; PIDS=()
cleanup() { for p in "${PIDS[@]}" ${HUBPID:-}; do kill "$p" 2>/dev/null; done; }
trap cleanup EXIT
fail() { echo "BOAT-CROSS-COOP FEHLER: $1"; for f in a b; do echo "--- Client $f (Auszug)"; grep -E 'CHECK|METRIC|SCRIPT ERROR|Parse Error|FEHLER' "$D/$f.log" | tail -15; done; tail -6 "$D/hub.log"; exit 1; }
wait_mark() {
  local n=$1
  while [ ! -e "$S/$n" ]; do
    sleep 0.2
    local now=$(date +%s)
    [ $(( now - LAST )) -gt "$MARKER_S" ] && fail "Abschnitt '$n': $(( now - LAST )) s seit der letzten Marke (Grenze $MARKER_S s), insgesamt $(( now - START )) s"
    [ $(( now - START )) -gt "$TOTAL_S" ] && fail "Gesamtgrenze $TOTAL_S s bei Abschnitt '$n' ($(( now - LAST )) s seit der letzten Marke)"
  done
  local now=$(date +%s); echo "MARKER $n $(( now - START ))"; LAST=$now
}
PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!
sleep 0.8
client() { # rolle name datadir
  XDG_DATA_HOME=$3 timeout "$TOTAL_S" godot --headless --path . --audio-driver Dummy --script res://tools/boat_cross_coop_check.gd -- --seed 1337 --world klein \
    --role "$1" --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test --join-name "$2" --sync "$S" > "$D/$1.log" 2>&1 &
  PIDS+=($!); }
client b Ben "$D/ub"
client a Anna "$D/ua"
wait_mark a_ready; wait_mark b_ready; wait_mark a_crossed; wait_mark b_done
touch "$S/all_done"
RC=0
for i in 0 1; do wait "${PIDS[$i]}" || RC=1; done
kill -TERM $HUBPID 2>/dev/null; wait $HUBPID 2>/dev/null; HUBPID=
cat "$D/a.log" "$D/b.log" | grep -E "^CHECK|^METRIC|SCRIPT ERROR|Parse Error" | cut -c1-260
grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; tail -20 "$D/hub.log"; exit 1; }
grep -q "UEBERFAHRT Anna allein nach 1/0" "$D/hub.log" && echo "CHECK [hub] Hub bestaetigt 'UEBERFAHRT Anna allein nach 1/0' OK" || { echo "CHECK [hub] Hub-Log ohne 'UEBERFAHRT Anna allein nach 1/0' FAIL"; RC=1; }
BAD=$(cat "$D/a.log" "$D/b.log" | grep -cE " FAIL|SCRIPT ERROR|Parse Error")
[ "$RC" -eq 0 ] && [ "$BAD" -eq 0 ] || fail "Pruefungen rot (Exit $RC, $BAD rote Zeilen)"
echo "BOAT-CROSS-COOP OK ($(( $(date +%s) - START )) s)"
