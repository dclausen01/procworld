#!/usr/bin/env bash
# T146: Weltregie-Abstimmung, Client + zwei Bots gegen einen eigenen Hub (Wegwerf-Daten, PW_VOTE_S=2). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
D=$(mktemp -d); trap 'kill $HP $BA $BB 2>/dev/null' EXIT
PW_VOTE_S=2 PW_BIND=127.0.0.1 PW_HUB_PORT=18808 PW_DATA=$D WORLD_testwelt=test python3 "$SRV/hub.py" 2>"$D/hub.log" & HP=$!
sleep 1
python3 tools/world_vote_bot.py 127.0.0.1:18808 A "$D/go" yes >"$D/botA.log" 2>&1 & BA=$!
python3 tools/world_vote_bot.py 127.0.0.1:18808 B "$D/go" yes >"$D/botB.log" 2>&1 & BB=$!
out=$(XDG_DATA_HOME=$D/u timeout 500 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/world_vote_check.gd -- --hub 127.0.0.1:18808 --go "$D/go" 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|INFO Pruef|SCRIPT ERROR|Parse Error"
grep WELTREGIE "$D/hub.log"
grep -q "WELTREGIE Godot setzt allein" "$D/hub.log" || { echo "Hub-Log ohne 'setzt allein'"; rc=1; }
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL" && echo "WORLD-VOTE OK" || { echo "WORLD-VOTE ROT (Exit $rc)"; exit 1; }
