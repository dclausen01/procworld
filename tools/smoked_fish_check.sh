#!/usr/bin/env bash
# T553: Räucherfisch (Herstellen, Abbruch, Essen, Spielstand; echte Klicks) und Handelsliste des Hubs (SRV/trade.json). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
SRV=${SRV:-/root/Projekte/procworld-server}
bad=0
if grep -q '"smoked_fish"' "$SRV/trade.json"; then echo "CHECK Hub-Handelsliste kennt smoked_fish OK"; else echo "CHECK Hub-Handelsliste kennt smoked_fish FAIL ($SRV)"; bad=1; fi
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
out=$(XDG_DATA_HOME=$D timeout 450 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/smoked_fish_check.gd 2>&1); rc=$?
printf '%s\n' "$out" | grep -E "^(CHECK|METRIC|RAEUCHERFISCH)|SCRIPT ERROR|Parse Error"
{ [ $rc -eq 0 ] && printf '%s\n' "$out" | grep -q "^RAEUCHERFISCH OK" && ! printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error"; } || { echo "RAEUCHERFISCH ROT (Exit $rc)"; bad=1; }
exit $bad
