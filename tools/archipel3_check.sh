#!/usr/bin/env bash
# T174 Etappe 3: Segelboot (167 s, Render 125), Spielstand Version 3 mit Segmenten, Karte mit Nachbar-Umrissen. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
export PW_CFG_PATH="${TMPDIR:-/tmp}/pw_cfg_t174e3_check.json"
export XDG_DATA_HOME=$(mktemp -d)   # eigener Spielstand-Ordner (user://)
out=$(timeout "${RENDER_TIMEOUT:-1000}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/archipel3_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "ARCHIPEL3-CHECK ROT (Exit $rc)"; exit 1; }
echo "ARCHIPEL3-CHECK OK"
