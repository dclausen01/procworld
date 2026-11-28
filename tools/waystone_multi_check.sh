#!/usr/bin/env bash
# T192: mehrere Heimsteine mit Auswahlmenue (drei Segmente), Render 142. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${TMPDIR:-/tmp}/procworld-render.lock"; flock 9
# T192-Nachtrag: llvmpipe mit einem Rasterthread - mit allen Kernen schwankt die Bildzeit mit der Last anderer Prozesse um 2-9 % (geschlossen/geschlossen),
# so laesst sich ein Menue nicht messen; mit einem Thread < 1 %. LP_NUM_THREADS von aussen ueberschreibt.
export LP_NUM_THREADS=${LP_NUM_THREADS:-1}
out=$(timeout 1500 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/waystone_multi_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SKIP|SCRIPT ERROR|Parse Error|Invalid"
if [ "$rc" -eq 2 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; then
  echo "WAYSTONE-MULTI NICHT DURCHGEFUEHRT (Bildzeit: Rechner zu unruhig, alles andere gruen) - Exit 2"; exit 2
fi
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "WAYSTONE-MULTI ROT (Exit $rc)"; exit 1; }
echo "WAYSTONE-MULTI OK"
