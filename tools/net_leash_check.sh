#!/usr/bin/env bash
# T432: Leine (halten, Notfall, Meldung im Bild, Zittern). Teile als Argument: halten notfall meldung zittern (Vorgabe alle). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
out=$(XDG_DATA_HOME=$D timeout 570 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --fixed-fps 60 --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/net_leash_check.gd -- "$@" 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|Invalid"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "NET-LEASH ROT (Exit $rc)"; exit 1; }
echo "NET-LEASH OK"
