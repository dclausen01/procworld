#!/usr/bin/env bash
# T240: Kompassband von Anfang an, Karte erst mit der Verwitterten Karte. Teil 1 mit Bild (xvfb), Teil 2 Koop am echten Hub
# (eigener Hub auf 127.0.0.1:18840, Wegwerf-Daten). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18840}
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/data" "$D/ua" "$D/ub"
cleanup() { kill ${HUBPID:-} 2>/dev/null; rm -rf "$D"; }
trap cleanup EXIT
out=$(XDG_DATA_HOME=$D/ua timeout "${RENDER_TIMEOUT:-300}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/compass_map_check.gd -- --seed 1337 2>&1)
rc1=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }
PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!
sleep 0.8
out2=$(XDG_DATA_HOME=$D/ub timeout 200 godot --headless --path . --audio-driver Dummy --script res://tools/compass_map_check.gd -- --coop --seed 1337 --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test 2>&1)
rc2=$?
printf '%s\n' "$out2" | grep -E "CHECK|METRIC|SCRIPT ERROR|Parse Error"
grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; tail -20 "$D/hub.log"; exit 1; }
printf '%s\n' "$out2" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }
if [ "$rc1" -eq 0 ] && [ "$rc2" -eq 0 ] && ! printf '%s\n%s\n' "$out" "$out2" | grep -q "FAIL"; then echo "COMPASS-MAP OK"; else echo "COMPASS-MAP ROT (Exit $rc1/$rc2)"; exit 1; fi
