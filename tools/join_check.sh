#!/usr/bin/env bash
# T108: Mit Welt verbinden (echter Server, testwelt). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
# LOCAL_SERVER=1: eigener Welt-Server mit Wegwerf-Daten (Welt testwelt, Passwort test) statt des echten Servers.
if [ "${LOCAL_SERVER:-0}" = 1 ]; then
  SD=$(mktemp -d)
  PW_BIND=127.0.0.1 PW_PORT=18765 PW_DATA=$SD WORLD_testwelt=test python3 "${SRV:-/root/Projekte/procworld-server}/server.py" 2>"$SD/server.log" &
  SRVPID=$!
  trap 'kill $SRVPID 2>/dev/null' EXIT
  sleep 0.8
  export PROCWORLD_URL=http://127.0.0.1:18765
fi
out=$(timeout "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/join_check.gd -- --seed 1337 --url "${PROCWORLD_URL:-http://100.73.221.90:8765}" 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL" || { echo "JOIN-CHECK ROT (Exit $rc)"; exit 1; }
