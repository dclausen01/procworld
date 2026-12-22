#!/usr/bin/env bash
# T323: Leuchtturm und Aussichtsturm. Teile einzeln waehlbar: licht | turm | hang | hub (ohne Argument alle). PW_BILD=<ordner> legt 127_leuchtturm_nacht ab.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export SRV=${SRV:-/root/Projekte/procworld-server}
export PW_PORT=${PORT:-18872}
export GODOT_SILENCE_ROOT_WARNING=1 PYTHONDONTWRITEBYTECODE=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/data"
trap 'kill ${HUBPID:-} 2>/dev/null; rm -rf "$D"' EXIT
run() { mkdir -p "$D/$1"; XDG_DATA_HOME=$D/$1 timeout 950 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/landmark_check.gd -- --teil "$1" "${@:2}" 2>&1; }
judge() {
  printf '%s\n' "$2" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
  printf '%s\n' "$2" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
  { [ "$1" -eq 0 ] && ! printf '%s\n' "$2" | grep -q "FAIL"; } || { echo "LANDMARK ROT (Exit $1)"; exit 1; }
}
T=${1:-alle}
for t in licht turm hang; do
  if [ "$T" = alle ] || [ "$T" = "$t" ]; then out=$(run "$t"); judge $? "$out"; fi
done
if [ "$T" = alle ] || [ "$T" = hub ]; then
  PW_BIND=127.0.0.1 PW_HUB_PORT=$PW_PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!
  sleep 0.8
  out=$(run hub --seed 1337 --hub 127.0.0.1:$PW_PORT --join-welt testwelt --join-pw test); rc=$?
  grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; tail -20 "$D/hub.log"; exit 1; }
  judge $rc "$out"
fi
echo "LANDMARK OK ($T)"
