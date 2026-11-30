#!/usr/bin/env bash
# T224 Koop: zwei getrennte Clients (zwei Godot-Prozesse mit eigenem user://) an einem echten Hub (127.0.0.1:18826, Wegwerf-Daten), nachts.
# A schiesst mit dem Bogen aus 30 m auf einen Wolf, beide gehen ausser Sicht: chase binnen 0,5 s bei beiden, Suche <= 8 s, gleiche Stelle (<= 0,05 m).
# B startet erst, wenn A allein die Nacht gesetzt hat (sonst waere es eine Abstimmung). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-$(cd .. && pwd)/procworld-server}
PORT=${PORT:-18826}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/data" "$D/uaA" "$D/uaB" "$D/sync"
cleanup() { kill ${HUBPID:-} ${PA:-} 2>/dev/null; }
trap cleanup EXIT
PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test PW_DODGE=0 python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!
sleep 0.8
run() {  # $1 Rolle
  # kopflos: geprueft werden Zustand und Stelle, keine Pixel (gerendert schaffen zwei Clients unter llvmpipe ~1 Bild/s - zu grob fuer 0,5 s)
  XDG_DATA_HOME=$D/ua$1 PW_SYNC=$D/sync timeout 600 godot --headless --path . --audio-driver Dummy \
    --script res://tools/arrow_aggro_coop_check.gd -- --seed 1337 --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test --role "$1" >"$D/out$1.txt" 2>&1
}
run A & PA=$!
for k in $(seq 1 240); do [ -f "$D/sync/A_night" ] && break; kill -0 $PA 2>/dev/null || break; sleep 0.5; done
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
[ "$RC" -eq 0 ] || { echo "KOOP-PFEILREIZ ROT"; exit 1; }
echo "KOOP-PFEILREIZ OK"
