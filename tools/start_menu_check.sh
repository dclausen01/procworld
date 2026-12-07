#!/usr/bin/env bash
# T127: Startmenue (Vorgabe, Zuordnung ueber den Namen, alter Stand, Render 86). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
ALL=""
RC=0
export PW_SOLO_DIR="$(mktemp -d)"   # T350: "Neue Welt" legt eine Einzelspieler-Welt an - nicht im echten user://
for pick in default klein archipel; do
  out=$(timeout "${RENDER_TIMEOUT:-200}" xvfb-run -a -s "-screen 0 1280x720x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
    --script res://tools/start_menu_check.gd -- --pick $pick 2>&1)
  rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
  { [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || RC=1
done
[ "$RC" -eq 0 ] || { echo "START-MENU ROT"; exit 1; }
echo "START-MENU OK"
