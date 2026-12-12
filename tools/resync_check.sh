#!/usr/bin/env bash
# T408: Nachzug nach dem Wiederverbinden - Protokollteil mit echtem Hub (tools/hub_resync_check.py + tools/resync_check.gd, Wegwerf-Daten,
# 127.0.0.1:18808) und Bildteil (Fortschrittszeile/Abschlussmeldung im gerenderten Frame). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
bad=0
python3 tools/hub_resync_check.py ${SRV:+--srv "$SRV"} || bad=1
mkdir -p renders
for res in 1280x720 1024x768; do   # wie gespielt (1280x720) und enges Fenster (1024x768)
  out=$(timeout 240 xvfb-run -a -s "-screen 0 ${res}x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution "$res" --script res://tools/resync_check.gd -- --bild 2>&1)
  rc=$?
  printf '%s\n' "$out" | grep -E "^(CHECK|METRIC)|SCRIPT ERROR|Parse Error"
  { [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -qE "FAIL|SCRIPT ERROR|Parse Error"; } || { echo "RESYNC-BILD ROT ($res, Exit $rc)"; bad=1; }
done
[ "$bad" -eq 0 ] || { echo "RESYNC ROT"; exit 1; }
echo "RESYNC OK"
