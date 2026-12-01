#!/usr/bin/env bash
# T206: Bauten nach Hin- und Rueckreise WO und WIE vorher - Einzelspiel, dann Koop mit eigenem Hub (127.0.0.1:18816). Mit OLD_SRV=<Pfad> zusaetzlich
# der Koop gegen einen anderen Hub-Stand (nur Vergleich, z. B. der Hub vor T188a). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18816}
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
RC=0
run() {  # $1 Titel, $2 Hub-Pfad oder leer
  echo "== $1"
  local D; D=$(mktemp -d); mkdir -p "$D/data" "$D/ua"
  local extra=()
  if [ -n "$2" ]; then
    cat > "$D/start_hub.sh" <<EOS
exec env PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$2/hub.py" >/dev/null 2>>"$D/hub.log"
EOS
    extra=(--hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test --start-hub "$D/start_hub.sh")
  fi
  local out; out=$(XDG_DATA_HOME=$D/ua timeout 1500 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
    --script res://tools/segment_build_roundtrip_check.gd -- --seed 1337 --world klein "${extra[@]}" 2>&1)
  local rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|Invalid"
  for p in $(pgrep -f "hub.py" 2>/dev/null); do grep -qz "PW_DATA=$D/data" /proc/$p/environ 2>/dev/null && kill $p; done
  [ -f "$D/hub.log" ] && grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; grep -A12 Traceback "$D/hub.log" | head -20; rc=1; }
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
  { [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "$1: ROT (Exit $rc)"; return 1; }
  echo "$1: OK"
}
run "Einzelspiel" "" || RC=1
run "Koop (Hub $SRV)" "$SRV" || RC=1
if [ -n "${OLD_SRV:-}" ]; then run "Vergleich: Koop gegen $OLD_SRV" "$OLD_SRV" || true; fi
[ "$RC" -eq 0 ] || { echo "SEGMENT-BUILD-ROUNDTRIP ROT"; exit 1; }
echo "SEGMENT-BUILD-ROUNDTRIP OK"
