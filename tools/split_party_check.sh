#!/usr/bin/env bash
# T193: Boot ohne Gruppenregel - zwei getrennte Clients (zwei Godot-Prozesse mit eigenem Bild und user://) an einem echten Hub (127.0.0.1:18811,
# Wegwerf-Daten; Rolle A startet und startet ihn neu). Anna segelt allein nach (1,0), Ben bleibt daheim. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18811}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/data" "$D/uaA" "$D/uaB" "$D/sync"
cat > "$D/start_hub.sh" <<EOS
exec env PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log"
EOS
cleanup() { kill ${PA:-} 2>/dev/null; for p in $(pgrep -f "$SRV/hub.py"); do grep -qz "PW_DATA=$D/data" /proc/$p/environ 2>/dev/null && kill $p; done; }
trap cleanup EXIT
run() {  # $1 Rolle
  XDG_DATA_HOME=$D/ua$1 PW_SYNC=$D/sync timeout 1500 xvfb-run -a -s "-screen 0 1280x720x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
    --script res://tools/split_party_check.gd -- --seed 1337 --world klein --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test --role "$1" \
    --start-hub "$D/start_hub.sh" >"$D/out$1.txt" 2>&1
}
run A & PA=$!
run B; RB=$?
wait $PA; RA=$?
RC=0
for r in A B; do
  echo "== Client $r"
  grep -E "CHECK|METRIC|INFO|ZUSAMMENFASSUNG|SCRIPT ERROR|Parse Error" "$D/out$r.txt"
  grep -q "FAIL" "$D/out$r.txt" && RC=1
done
[ "$RA" -eq 0 ] && [ "$RB" -eq 0 ] || RC=1
echo "INFO Hub-Log:"; grep -E "UEBERFAHRT|SEGMENT" "$D/hub.log" | sed 's/^/  /' | tail -12
grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; grep -A15 Traceback "$D/hub.log" | head -30; RC=1; }
N=$(cat "$D/outA.txt" "$D/outB.txt" | grep -c "^CHECK")
echo "PRUEFUNGEN: $N (A rc=$RA, B rc=$RB)"
[ "$RC" -eq 0 ] || { echo "SPLIT-PARTY ROT"; exit 1; }
echo "SPLIT-PARTY OK"
