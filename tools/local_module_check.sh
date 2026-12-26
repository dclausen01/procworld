#!/usr/bin/env bash
# T513: vom Hub abgelehnte Module und Erz nach der Ueberfahrt (kopflos, echter Hub auf 127.0.0.1, Wegwerf-Daten). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1 PYTHONDONTWRITEBYTECODE=1
SRV=${SRV:-/root/Projekte/procworld-server}; PORT=${PORT:-18955}
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); mkdir -p "$D/data" "$D/sync"; HUBPID=; CPID=
trap 'kill $HUBPID $CPID 2>/dev/null; rm -rf "$D"' EXIT
hub_up() { PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!; sleep 1; }
hub_up
XDG_DATA_HOME=$D/ua godot --headless --path . --audio-driver Dummy --script res://tools/local_module_check.gd -- --seed 1337 --hub 127.0.0.1:$PORT \
  --join-welt testwelt --join-pw test --join-name Anna --join-pid p513 --sync "$D/sync" > "$D/a.log" 2>&1 &
CPID=$!
while kill -0 $CPID 2>/dev/null; do
  [ -e "$D/sync/down" ] && { rm "$D/sync/down"; kill -TERM $HUBPID; wait $HUBPID 2>/dev/null; HUBPID=; }
  [ -e "$D/sync/up" ] && { rm "$D/sync/up"; hub_up; }
  [ -e "$D/sync/edit" ] && { rm "$D/sync/edit"; find "$D/data" -name save.json -exec sh -c 'printf "\n" >> "$1"' _ {} \;; }   # fremde Aenderung: der Hub schickt danach resync
  sleep 0.2
done
wait $CPID; rc=$?; CPID=
grep -E "^(CHECK|LOKALMODUL)|SCRIPT ERROR|Parse Error" "$D/a.log" | cut -c1-300
grep -q Traceback "$D/hub.log" && { echo "HUB-TRACEBACK"; tail -5 "$D/hub.log"; rc=1; }
{ [ $rc -eq 0 ] && grep -q "^LOKALMODUL OK" "$D/a.log" && ! grep -qE "SCRIPT ERROR|Parse Error" "$D/a.log"; } || { tail -3 "$D/a.log" | cut -c1-200; echo "LOKALMODUL ROT (Exit $rc)"; exit 1; }
