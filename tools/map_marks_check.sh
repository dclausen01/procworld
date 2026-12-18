#!/usr/bin/env bash
# T367: Kartenmarkierungen: allein und im Koop ueber den echten Hub (127.0.0.1:18870, Wegwerf-Daten). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export SRV=${SRV:-/root/Projekte/procworld-server}
export PW_PORT=${PORT:-18870}
export GODOT_SILENCE_ROOT_WARNING=1 PYTHONDONTWRITEBYTECODE=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/data" "$D/ua" "$D/ub" "$D/ua2"; export PW_BOT_LOG=$D/bot.log
trap 'kill ${HUBPID:-} 2>/dev/null; rm -rf "$D"' EXIT
run() { XDG_DATA_HOME=$1 timeout 950 xvfb-run -a -s "-screen 0 1280x800x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/map_marks_check.gd -- "${@:2}" 2>&1; }
judge() {
  printf '%s\n' "$2" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
  printf '%s\n' "$2" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
  { [ "$1" -eq 0 ] && ! printf '%s\n' "$2" | grep -q "FAIL"; } || { echo "MAP-MARKS ROT (Exit $1)"; exit 1; }
}
# Teile einzeln waehlbar (allein | zeit | coop), ohne Argument alle.
T=${1:-alle}
if [ "$T" = alle ] || [ "$T" = allein ]; then out=$(run "$D/ua"); judge $? "$out"; fi
if [ "$T" = alle ] || [ "$T" = zeit ]; then out=$(run "$D/ua2" --zeit); judge $? "$out"; fi
if [ "$T" = allein ] || [ "$T" = zeit ]; then echo "MAP-MARKS OK ($T)"; exit 0; fi
PW_BIND=127.0.0.1 PW_HUB_PORT=$PW_PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!
sleep 0.8
out=$(run "$D/ub" --seed 1337 --hub 127.0.0.1:$PW_PORT --join-welt testwelt --join-pw test); rc=$?
grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; tail -20 "$D/hub.log"; exit 1; }
judge $rc "$out"
echo "MAP-MARKS OK"
