#!/usr/bin/env bash
# T238: Mitspieler auf Karte und Minimap. Echter Hub (127.0.0.1, eigener Port, Wegwerf-Daten), drei Welten in einem Prozess unter xvfb.
# Renders t238_*. Exit 1 bei FAIL. TREE=<Pfad> prueft einen anderen Stand (Gegenprobe), die Pruefung selbst kommt dann aus diesem Stand.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TREE=${TREE:-$here}
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18851}
export GODOT_SILENCE_ROOT_WARNING=1
[ "$TREE" != "$here" ] && cp -f "$here/tools/map_players_check.gd" "$TREE/tools/map_players_check.gd"
mkdir -p "$TREE/renders"
godot --headless --path "$TREE" --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/data" "$D/u"
cleanup() { kill ${HUBPID:-} 2>/dev/null; rm -rf "$D"; }
trap cleanup EXIT
PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!
sleep 0.8
out=$(XDG_DATA_HOME=$D/u timeout "${RENDER_TIMEOUT:-900}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path "$TREE" --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/map_players_check.gd -- --seed 1337 --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test 2>&1 | tee "${LOG:-/dev/null}"; exit "${PIPESTATUS[0]}")
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; tail -20 "$D/hub.log"; exit 1; }
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "MAP-PLAYERS ROT (Exit $rc)"; exit 1; }
echo "MAP-PLAYERS OK"
