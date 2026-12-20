#!/usr/bin/env bash
# T368: Nachtlager am Feuer. Teile: allein | hub (ohne Argument beide). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export SRV=${SRV:-/root/Projekte/procworld-server}
export PW_PORT=${PORT:-18874}
export GODOT_SILENCE_ROOT_WARNING=1 PYTHONDONTWRITEBYTECODE=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/data"
trap 'kill ${HUBPID:-} 2>/dev/null; rm -rf "$D"' EXIT
run() { mkdir -p "$D/$1"; XDG_DATA_HOME=$D/$1 PW_TMP=$D timeout 900 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/sleep_check.gd -- --teil "$1" "${@:2}" 2>&1 9>&-; }
judge() {
  grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error" <<<"$2"
  grep -qE "SCRIPT ERROR|Parse Error" <<<"$2" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }
  { [ "$1" -eq 0 ] && ! grep -q "FAIL" <<<"$2"; } || { echo "SLEEP ROT (Exit $1)"; exit 1; }
}
T=${1:-alle}
if [ "$T" = alle ] || [ "$T" = allein ]; then out=$(run allein); judge $? "$out"; fi
if [ "$T" = alle ] || [ "$T" = hub ]; then
  PW_BIND=127.0.0.1 PW_HUB_PORT=$PW_PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" 9>&- & HUBPID=$!
  sleep 0.8
  out=$(run hub --seed 1337 --hub 127.0.0.1:$PW_PORT --join-welt testwelt --join-pw test); rc=$?
  grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; tail -20 "$D/hub.log"; exit 1; }
  judge $rc "$out"
fi
echo "SLEEP OK ($T)"
