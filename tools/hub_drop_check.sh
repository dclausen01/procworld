#!/usr/bin/env bash
# T443: Hub trennt nicht mehr beim ersten Stoss (hub_drop_check.py), und der Client faellt bei Hub-Verlust in den Einzelspieler zurueck (hub_drop_check.gd, echter Hub 127.0.0.1:18769).
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${PW_SERVER_DIR:-/root/Projekte/procworld-server}
PORT=${PORT:-18769}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); S=$D/sync; mkdir -p "$S" "$D/data" "$D/ua"
START=$(date +%s)
cleanup() { kill ${HUBPID:-} ${CPID:-} 2>/dev/null; rm -rf "$D"; }
trap cleanup EXIT
fail() { echo "HUBDROP FEHLER: $1"; [ -f "$D/a.log" ] && grep -E 'CHECK|SCRIPT ERROR|Parse Error' "$D/a.log" | tail -20; tail -8 "$D/hub.log"; exit 1; }
wait_mark() { while [ ! -e "$S/$1" ]; do sleep 0.2; [ $(( $(date +%s) - START )) -gt "${2:-200}" ] && fail "Zeitueberschreitung bei $1"; done; }
start_hub() { PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!; sleep 0.8; }
[ -f "$SRV/tools/hub_drop_check.py" ] || { echo "HUBDROP ROT (tools/hub_drop_check.py im Server-Repo fehlt: $SRV)"; exit 1; }
hubout=$(cd "$SRV" && timeout 170 python3 tools/hub_drop_check.py 2>&1); hrc=$?
printf '%s\n' "$hubout" | grep -E "^CHECK|^HUBDROP"
{ [ "$hrc" -eq 0 ] && ! printf '%s\n' "$hubout" | grep -q "FAIL"; } || { echo "HUBDROP-HUB ROT (Exit $hrc)"; exit 1; }
START=$(date +%s)
start_hub
XDG_DATA_HOME=$D/ua timeout 270 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/hub_drop_check.gd -- --seed 1337 --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test --join-name Anna --sync "$S" > "$D/a.log" 2>&1 &
CPID=$!
wait_mark b_ready 150
kill -TERM $HUBPID; wait $HUBPID 2>/dev/null; HUBPID=
date +%s%3N > "$S/hub_down"
wait_mark b_hit 100
sleep 1
start_hub
touch "$S/hub_back"
wait_mark done 100
wait $CPID; RC=$?
CPID=
grep -E "^CHECK|^INFO|SCRIPT ERROR|Parse Error" "$D/a.log" | cut -c1-300
grep -qE "SCRIPT ERROR|Parse Error" "$D/a.log" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }
{ [ "$RC" -eq 0 ] && ! grep -q "FAIL" "$D/a.log"; } || { echo "HUBDROP ROT (Exit $RC)"; exit 1; }
echo "HUBDROP OK ($(( $(date +%s) - START )) s)"
