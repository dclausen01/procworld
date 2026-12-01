#!/usr/bin/env bash
# T167: Pony flackert beim Reiten. Lokal (Render 119) und ueber einen echten Hub (eigener Hub auf 127.0.0.1:18806). FLICKER_STRICT=1 macht die Abnahme
# zu Pruefungen (sonst nur Messung). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18806}
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
run() { timeout "${RENDER_TIMEOUT:-900}" xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 --script res://tools/pony_flicker_check.gd "$@" 2>&1; }
RC=0
out=$(run); rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error" | sed 's/^/[lokal] /'
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || RC=1
D=$(mktemp -d); mkdir -p "$D/data" "$D/ua"
PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!
trap 'kill $HUBPID 2>/dev/null' EXIT
sleep 0.8
hout=$(XDG_DATA_HOME=$D/ua run -- --seed 1337 --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test --join-name Anna --join-pid aaaa1111); hrc=$?
printf '%s\n' "$hout" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error" | grep -v "METRIC geometrie" | sed 's/^/[hub] /'
{ [ "$hrc" -eq 0 ] && ! printf '%s\n' "$hout" | grep -q "FAIL"; } || RC=1
grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; RC=1; }
[ "$RC" -eq 0 ] || { echo "PONY-FLICKER ROT"; exit 1; }
echo "PONY-FLICKER OK"
