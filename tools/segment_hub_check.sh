#!/usr/bin/env bash
# T188a: Hub-Zustand je Segment mit drei Clients (eigener Hub auf 127.0.0.1:18802, Wegwerf-Daten; der Pruefstand startet ihn selbst neu). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18802}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/data" "$D/ua"
cat > "$D/start_hub.sh" <<EOS
exec env PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log"
EOS
cleanup() { for p in $(pgrep -f "$SRV/hub.py"); do grep -qz "PW_DATA=$D/data" /proc/$p/environ 2>/dev/null && kill $p; done; }
trap cleanup EXIT
out=$(XDG_DATA_HOME=$D/ua timeout 900 godot --headless --path . --audio-driver Dummy --script res://tools/segment_hub_check.gd -- --seed 1337 --world klein --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test --start-hub "$D/start_hub.sh" --data "$D/data" 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
echo "INFO Hub-Log (Segmente):"; grep -E "SEGMENT|UEBERFAHRT|Kreaturen in|Ponys in" "$D/hub.log" | sed 's/^/  /' | tail -40
grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; grep -A15 Traceback "$D/hub.log" | head -40; exit 1; }
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL" || { echo "SEGMENT-HUB ROT (Exit $rc)"; tail -8 "$D/hub.log"; exit 1; }
echo "SEGMENT-HUB OK"
