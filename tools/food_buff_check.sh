#!/usr/bin/env bash
# T384: Saettigung statt Hunger - zwei Clients an einem eigenen Hub (127.0.0.1:18884, Wegwerf-Daten). Exit 1 bei FAIL.
# Der Hub braucht den T384-Stand: SRV=<Pfad zum procworld-server mit der Nachricht "meal">.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18884}
echo "INFO Hub: $SRV/hub.py ($(git -C "$SRV" log -1 --format=%h 2>/dev/null))"
grep -q 'def meal(' "$SRV/hub.py" || echo "INFO ACHTUNG: dieser Hub kennt \"meal\" nicht (ohne T384), 'Brot geteilt' wird rot - SRV=<procworld-server mit T384> setzen"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/data" "$D/ua"
cat > "$D/start_hub.sh" <<EOS
exec env PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" >/dev/null 2>>"$D/hub.log"
EOS
cleanup() { for p in $(pgrep -f "$SRV/hub.py"); do grep -qz "PW_DATA=$D/data" /proc/$p/environ 2>/dev/null && kill $p; done; }
trap cleanup EXIT
out=$(XDG_DATA_HOME=$D/ua timeout 580 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/food_buff_check.gd -- --seed 1337 --world klein --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test --start-hub "$D/start_hub.sh" 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|Invalid"
grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; grep -A15 Traceback "$D/hub.log" | head -30; exit 1; }
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "FOOD-BUFF ROT (Exit $rc)"; exit 1; }
echo "FOOD-BUFF OK"
