#!/usr/bin/env bash
# T512: Wiederbeitritt nach Ablehnung (kopflos, echter Hub auf 127.0.0.1 mit Wegwerf-Daten, davor tools/rejoin_proxy.py). Rund 1 min. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1 PYTHONDONTWRITEBYTECODE=1
SRV=${SRV:-/root/Projekte/procworld-server}; P=${PORT:-18935}
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); mkdir -p "$D/data" "$D/sync"; trap 'kill ${HUBPID:-} ${PRX:-} 2>/dev/null; rm -rf "$D"' EXIT
PW_BIND=127.0.0.1 PW_HUB_PORT=$((P+1)) PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!
python3 tools/rejoin_proxy.py "$P" $((P+1)) "$D/sync" 2>>"$D/proxy.log" & PRX=$!
sleep 1
out=$(XDG_DATA_HOME=$D/ua timeout 270 godot --headless --path . --resolution 1280x720 --script res://tools/rejoin_check.gd -- --seed 1337 --hub 127.0.0.1:$P --join-welt testwelt --join-pw test --join-name Anna --join-pid p512 --dir "$D/sync" 2>&1); rc=$?
printf '%s\n' "$out" | grep -E "^(CHECK|REJOIN)|SCRIPT ERROR|Parse Error"
grep -q Traceback "$D/hub.log" && { echo "HUB-TRACEBACK"; tail -5 "$D/hub.log"; rc=1; }
{ [ $rc -eq 0 ] && printf '%s\n' "$out" | grep -q "^REJOIN OK" && ! printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error"; } || { echo "REJOIN ROT (Exit $rc)"; exit 1; }
