#!/usr/bin/env bash
# T508: Modulinhalt ueber das Neuladen des Hub-Stands, Bettschlaf, Erzader (echter Hub auf 127.0.0.1:18770, Wegwerf-Daten). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18770}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/data" "$D/ua" "$D/sync"
HUBPID=; CPID=; RC=0
trap 'kill $HUBPID $CPID 2>/dev/null; rm -rf "$D"' EXIT
hub_up() { PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" 9>&- & HUBPID=$!; sleep 1; }
hub_up
for s in a b; do
  rm -f "$D"/sync/*
  XDG_DATA_HOME=$D/ua godot --headless --path . --audio-driver Dummy --script res://tools/hub_reload_check.gd -- --seed 1337 --hub 127.0.0.1:$PORT \
    --join-welt testwelt --join-pw test --join-name Anna --sync "$D/sync" --step $s > "$D/$s.log" 2>&1 9>&- &
  CPID=$!
  while kill -0 $CPID 2>/dev/null; do
    [ -e "$D/sync/down" ] && { rm "$D/sync/down"; kill -TERM $HUBPID; wait $HUBPID 2>/dev/null; }
    [ -e "$D/sync/up" ] && { rm "$D/sync/up"; hub_up; }
    sleep 0.2
  done
  wait $CPID; rc=$?; CPID=
  echo "== Schritt $s"; grep -E "^CHECK|^INFO|SCRIPT ERROR|Parse Error" "$D/$s.log" | cut -c1-240
  { [ $rc -eq 0 ] && grep -q "^CHECK" "$D/$s.log" && ! grep -qE "FAIL|SCRIPT ERROR|Parse Error" "$D/$s.log"; } || { RC=1; tail -3 "$D/$s.log"; }
done
grep -q Traceback "$D/hub.log" && { echo "HUB-TRACEBACK"; tail -5 "$D/hub.log"; RC=1; }
[ $RC -eq 0 ] || { echo "HUB-RELOAD ROT"; exit 1; }
echo "HUB-RELOAD OK"
