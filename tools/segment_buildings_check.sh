#!/usr/bin/env bash
# T196: Haus aus der Heimat ist auf der neuen Insel weder zu sehen noch zu beruehren (Einzelspieler mit Bild, danach Koop mit eigenem Hub). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
out=$(timeout 600 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/segment_buildings_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|previously freed|Invalid"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "SEGMENT-BUILDINGS ROT (Einzelspieler, Exit $rc)"; exit 1; }
echo "== Koop"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18804}
D=$(mktemp -d); mkdir -p "$D/data" "$D/ua"
cat > "$D/start_hub.sh" <<EOS
exec env PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log"
EOS
cleanup() { for p in $(pgrep -f "$SRV/hub.py"); do grep -qz "PW_DATA=$D/data" /proc/$p/environ 2>/dev/null && kill $p; done; }
trap cleanup EXIT
out=$(XDG_DATA_HOME=$D/ua timeout 600 godot --headless --path . --audio-driver Dummy --script res://tools/segment_buildings_hub.gd -- --seed 1337 --world klein \
  --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test --join-name Dennis --join-pid dddd4444 --start-hub "$D/start_hub.sh" 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; grep -A15 Traceback "$D/hub.log" | head -40; exit 1; }
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "SEGMENT-BUILDINGS ROT (Koop, Exit $rc)"; tail -8 "$D/hub.log"; exit 1; }
echo "SEGMENT-BUILDINGS OK"
