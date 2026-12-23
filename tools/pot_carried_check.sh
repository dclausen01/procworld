#!/usr/bin/env bash
# T373: Topf tragen und auslegen. Teile: solo (Xvfb, echter Mausklick), hub (Xvfb an einem Wegwerf-Hub auf 127.0.0.1). Vorgabe beide. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mode=${1:-all}
if [ -z "${SRV:-}" ]; then [ -f ../procworld-server/hub.py ] && SRV=$(cd ../procworld-server && pwd) || SRV=/root/Projekte/procworld-server; fi
PORT=${PORT:-18873}
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); mkdir -p "$D/data" "$D/ua" "$D/ub"
cleanup() { kill ${HUBPID:-} 2>/dev/null; rm -rf "$D"; }
trap cleanup EXIT
fails=0
count() {
  printf '%s\n' "$1" | grep -E "^CHECK|^METRIC|SCRIPT ERROR|Parse Error|at: .*res://" | cut -c1-300
  if printf '%s\n' "$1" | grep -qE "SCRIPT ERROR|Parse Error"; then echo "SCRIPT-FEHLER in $2"; fails=$((fails+1)); fi
  local n; n=$(printf '%s\n' "$1" | sed -n 's/^RESULT fails=\([0-9]*\).*/\1/p' | tail -1)
  if [ -z "$n" ]; then echo "CHECK $2 vollstaendig gelaufen FAIL (kein RESULT)"; fails=$((fails+1)); else fails=$((fails+n)); fi
}
if [ "$mode" = all ] || [ "$mode" = solo ]; then
  exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
  out=$(XDG_DATA_HOME=$D/ua timeout "${RENDER_TIMEOUT:-560}" xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
    --script res://tools/pot_carried_check.gd 2>&1)
  echo "== solo"; count "$out" solo
fi
if [ "$mode" = all ] || [ "$mode" = hub ]; then
  PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" 9>&- & HUBPID=$!   # 9>&-: sonst erbt der Hub die Render-Sperre von oben und der Lauf wartet ewig auf sich selbst
  sleep 0.8
  exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
  out=$(XDG_DATA_HOME=$D/ub timeout 500 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 --script res://tools/pot_carried_check.gd -- --seed 1337 --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test 2>&1)
  echo "== hub ($SRV)"; count "$out" hub
  grep -q Traceback "$D/hub.log" && { echo "CHECK Hub ohne Traceback FAIL"; tail -20 "$D/hub.log"; fails=$((fails+1)); }
fi
echo "RESULT fails=$fails"
[ "$fails" -eq 0 ] && { echo "POT-CARRIED OK"; exit 0; }
echo "POT-CARRIED ROT"; exit 1
