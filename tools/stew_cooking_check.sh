#!/usr/bin/env bash
# T352: Eintopf nur am Kamin kochen. Reine Abnahme-Pruefung (Spielcode kommt mit dem Ticket). Exit 1 bei FAIL.
# Aufruf: tools/stew_cooking_check.sh [solo|koop|all]   (Vorgabe all)
#   solo: ohne Kamin / 2,5 m / 2,7 m / Kochzeit 8 s / Abbruch Weglaufen, Schaden, Kamin weg / kalter Kamin (kopflos, --fixed-fps 60)
#   koop: zwei Clients (zwei Godot-Prozesse, eigenes user://) an einem echten Hub (127.0.0.1:$PORT, Wegwerf-Daten), beide am selben Kamin.
#         Hub aus $SRV (Vorgabe ../procworld-server, sonst /root/Projekte/procworld-server).
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mode=${1:-all}
if [ -z "${SRV:-}" ]; then [ -f ../procworld-server/hub.py ] && SRV=$(cd ../procworld-server && pwd) || SRV=/root/Projekte/procworld-server; fi
PORT=${PORT:-18835}
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); mkdir -p "$D/data" "$D/uaA" "$D/uaB" "$D/ua" "$D/sync"
cleanup() { kill ${HUBPID:-} ${PA:-} 2>/dev/null; rm -rf "$D"; }
trap cleanup EXIT
fails=0
count() {  # $1 Ausgabe, $2 Name: zaehlt FAIL/Skriptfehler/fehlendes RESULT
  printf '%s\n' "$1" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|at: .*res://" | cut -c1-300
  if printf '%s\n' "$1" | grep -qE "SCRIPT ERROR|Parse Error"; then echo "SCRIPT-FEHLER in $2 (zaehlt als Fehler)"; fails=$((fails+1)); fi
  local n; n=$(printf '%s\n' "$1" | sed -n 's/^RESULT fails=\([0-9]*\).*/\1/p' | tail -1)
  if [ -z "$n" ]; then echo "CHECK $2 vollstaendig gelaufen FAIL (kein RESULT)"; fails=$((fails+1)); else fails=$((fails+n)); fi
}
if [ "$mode" = all ] || [ "$mode" = solo ]; then
  out=$(XDG_DATA_HOME=$D/ua timeout 600 godot --headless --fixed-fps 60 --path . --audio-driver Dummy --script res://tools/stew_cooking_check.gd 2>&1)
  echo "== solo"; count "$out" solo
fi
if [ "$mode" = all ] || [ "$mode" = koop ]; then
  echo "== koop (Hub $SRV)"
  if [ ! -f "$SRV/hub.py" ]; then
    echo "CHECK koop: Hub gefunden FAIL ($SRV/hub.py fehlt; SRV=... setzen)"; fails=$((fails+1))
  else
    PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!
    sleep 0.8
    run() {  # $1 Rolle
      XDG_DATA_HOME=$D/ua$1 PW_SYNC=$D/sync timeout 400 godot --headless --fixed-fps 60 --path . --audio-driver Dummy \
        --script res://tools/stew_cooking_check.gd -- --seed 1337 --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test --role "$1" >"$D/out$1.txt" 2>&1
    }
    run A & PA=$!
    run B
    wait $PA
    for r in A B; do echo "-- Client $r"; count "$(cat "$D/out$r.txt")" "koop $r"; done
    grep -q Traceback "$D/hub.log" && { echo "CHECK Hub ohne Traceback FAIL"; tail -20 "$D/hub.log"; fails=$((fails+1)); }
  fi
fi
echo "RESULT fails=$fails"
[ "$fails" -eq 0 ] && { echo "STEW-COOKING-CHECK OK"; exit 0; }
echo "STEW-COOKING-CHECK ROT"; exit 1
