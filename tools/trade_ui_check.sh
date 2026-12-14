#!/usr/bin/env bash
# T420: Koop-Handel im Spiel (echter Hub auf 127.0.0.1:18768, Wegwerf-Daten; Anna = ganze Welt mit echten Tasten, Bert = zweiter Client) plus Hub-Pruefung trade_check.py.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${PW_SERVER_DIR:-/root/Projekte/procworld-server}
PORT=${PORT:-18768}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/data" "$D/ua"
cleanup() { kill ${HUBPID:-} 2>/dev/null; rm -rf "$D"; }
trap cleanup EXIT
[ -f "$SRV/tools/trade_check.py" ] || { echo "HANDEL ROT (tools/trade_check.py im Server-Repo fehlt: $SRV)"; exit 1; }
hubout=$(cd "$SRV" && timeout 120 python3 tools/trade_check.py 2>&1); hrc=$?
printf '%s\n' "$hubout" | grep -E "^CHECK|^TRADE"
{ [ "$hrc" -eq 0 ] && ! printf '%s\n' "$hubout" | grep -q "FAIL"; } || { echo "HANDEL-HUB ROT (Exit $hrc)"; exit 1; }
PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!
sleep 1
out=$(XDG_DATA_HOME=$D/ua timeout 420 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/trade_ui_check.gd -- --seed 1337 --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test --join-name Anna 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|Invalid"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }
grep -q "Traceback" "$D/hub.log" 2>/dev/null && { echo "HUB-TRACEBACK"; tail -5 "$D/hub.log"; exit 1; }
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "HANDEL ROT (Exit $rc)"; echo "--- Hub-Log:"; tail -25 "$D/hub.log"; exit 1; }
echo "HANDEL OK"
