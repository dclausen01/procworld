#!/usr/bin/env bash
# T213: Modul-Identitaet (Segment, uid) - Offline-Bau und Offline-Riss waehrend des Archipelwechsels, gemischtes Journal, uid je Segment (eigener Hub auf
# 127.0.0.1:18823, Wegwerf-Daten; der Pruefstand haelt ihn an und startet ihn neu). Dazu der Hub-Test procworld-server/tools/t213_test.py. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18823}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
RC=0
echo "== Hub-Test $SRV/tools/t213_test.py"
python3 "$SRV/tools/t213_test.py" --hub "$SRV" 2>&1 | grep -E "^CHECK|^INFO|ZUSAMMENFASSUNG|Traceback" | cut -c1-260
[ "${PIPESTATUS[0]}" -eq 0 ] || { echo "Hub-Test ROT"; RC=1; }
echo "== Client gegen Hub $SRV"
D=$(mktemp -d); mkdir -p "$D/data" "$D/ua"
cat > "$D/start_hub.sh" <<EOS
exec env PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" >/dev/null 2>>"$D/hub.log"
EOS
cleanup() { for p in $(pgrep -f "hub.py" 2>/dev/null); do grep -qz "PW_DATA=$D/data" /proc/$p/environ 2>/dev/null && kill $p; done; }
trap cleanup EXIT
out=$(XDG_DATA_HOME=$D/ua timeout 2400 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/segment_module_identity_check.gd -- --seed 1337 --world klein --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test \
  --start-hub "$D/start_hub.sh" --data "$D/data" --srv "$SRV" 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|Invalid|ZUSAMMENFASSUNG"
grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; grep -A12 Traceback "$D/hub.log" | head -20; rc=1; }
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "Client: ROT (Exit $rc)"; tail -5 "$D/hub.log"; RC=1; }
[ "$RC" -eq 0 ] || { echo "SEGMENT-MODULE-IDENTITY ROT"; exit 1; }
echo "SEGMENT-MODULE-IDENTITY OK"
