#!/usr/bin/env bash
# T485: Briefmoewe am echten Hub (eigener Hub auf 127.0.0.1:18872, Wegwerf-Daten); zweiter Spieler = TCP-Client im Test. SRV=<Pfad> waehlt den Hub. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18872}
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
D=$(mktemp -d); mkdir -p "$D/data" "$D/ua"
cleanup() { kill ${HUBPID:-} 2>/dev/null; }
trap cleanup EXIT
PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!
sleep 0.8
out=$(XDG_DATA_HOME=$D/ua PW_HUBPID=$HUBPID PW_PORT=$PORT timeout "${RENDER_TIMEOUT:-1800}" xvfb-run -a -s "-screen 0 1280x720x24" 9>&- \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/seagull_check.gd -- --seed 1337 --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test --join-name Anna 2>&1)
rc=$?
grep -E "CHECK|INFO|SCRIPT ERROR|Parse Error" <<<"$out"
grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; tail -20 "$D/hub.log"; exit 1; }
grep -qE "SCRIPT ERROR|Parse Error" <<<"$out" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! grep -q "FAIL" <<<"$out"; } || { echo "SEAGULL ROT (Exit $rc)"; tail -5 "$D/hub.log"; exit 1; }
echo "SEAGULL OK"
