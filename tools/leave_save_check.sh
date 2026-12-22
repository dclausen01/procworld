#!/usr/bin/env bash
# T507: Beenden im Koop - Handelspfand und Offline-Gesammeltes bleiben (echter Hub auf 127.0.0.1:18769, Wegwerf-Daten). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18769}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/data" "$D/ua" "$D/sync"
HUBPID=; CPID=; RC=0
trap 'kill $HUBPID $CPID 2>/dev/null; rm -rf "$D"' EXIT
hub_up() { [ -n "$HUBPID" ] && return; PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" 9>&- & HUBPID=$!; sleep 1; }
hub_down() { kill -TERM "$HUBPID"; wait "$HUBPID" 2>/dev/null; HUBPID=; }
step() {   # step <name>: laeuft bis zum Ende; Marken "down" (Hub weg) und "kill_me" (kill -9)
  hub_up; rm -f "$D"/sync/*; local killed=0
  XDG_DATA_HOME=$D/ua godot --headless --path . --audio-driver Dummy --script res://tools/leave_save_check.gd -- --seed 1337 --hub 127.0.0.1:$PORT \
    --join-welt testwelt --join-pw test --join-name Anna --sync "$D/sync" --step "$1" > "$D/$1.log" 2>&1 9>&- &
  CPID=$!
  while kill -0 $CPID 2>/dev/null; do
    if [ -e "$D/sync/down" ] && [ -n "$HUBPID" ]; then hub_down; fi
    if [ -e "$D/sync/kill_me" ]; then kill -9 $CPID; killed=1; break; fi
    sleep 0.2
  done
  wait $CPID 2>/dev/null; local rc=$?; CPID=
  [ $killed -eq 1 ] && rc=0
  grep -E "^CHECK|SCRIPT ERROR|Parse Error" "$D/$1.log" | cut -c1-240
  grep -q "^CHECK" "$D/$1.log" || { echo "FAIL $1: keine Ausgabe"; tail -5 "$D/$1.log"; RC=1; }
  { [ $rc -eq 0 ] && ! grep -qE "FAIL|SCRIPT ERROR|Parse Error" "$D/$1.log"; } || RC=1
}
step tausch; step nach_tausch
step sturz; step nach_sturz
step offline
cp -r "$D/ua" "$D/ua_vorher"; hub_up; hub_down; cp -r "$D/data" "$D/data_vorher"
step nach_offline
# Journal wie von einer Fassung vor T507: Abbild von vor dem Sammeln, Datei aelter als der Spielstand
hub_down; rm -rf "$D/ua" "$D/data"; mv "$D/ua_vorher" "$D/ua"; mv "$D/data_vorher" "$D/data"
J=$(find "$D/ua" -name 'journal_*' | head -1)
python3 - "$J" <<'P'
import json, sys
p = sys.argv[1]; d = json.load(open(p)); d["inventory"]["wood"] = 1; json.dump(d, open(p, "w"))
P
find "$D/ua" -name 'welt_*' -exec touch {} +; touch -d '1 hour ago' "$J"
step nach_altjournal
step spaeter; step nach_spaeter
grep -q Traceback "$D/hub.log" && { echo "HUB-TRACEBACK"; tail -5 "$D/hub.log"; RC=1; }
[ $RC -eq 0 ] || { echo "LEAVE-SAVE ROT"; exit 1; }
echo "LEAVE-SAVE OK"
