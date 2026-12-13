#!/usr/bin/env bash
# T424: Interaktions-Register (Teil A: 10 Stellen gegen den alten Stand, B: Reihenfolge/Konflikt/Reichweite, C: Bild + Laufzeit). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
if [ ! -f scripts/interactions.gd ]; then echo "CHECK Register: scripts/interactions.gd fehlt (alter Stand, kein Register) FAIL"; exit 1; fi
godot --headless --path . --import >/dev/null 2>&1 || true
# game_ui.gd darf fuer das Testangebot nicht geaendert sein (Diff gegen den Stand vor T424)
base=$(git merge-base HEAD origin/master 2>/dev/null || echo HEAD)
d=$(git diff "$base" -- scripts/game_ui.gd | grep -cE '^[+-][^+-]')
echo "CHECK game_ui.gd: Diff gegen Stand vor T424 = $d Zeilen $([ "$d" -eq 0 ] && echo OK || echo FAIL)"
[ "$d" -eq 0 ] || exit 1
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
out=$(timeout "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/interaction_registry_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER"; exit 1; }
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "INTERACTION-REGISTRY ROT (Exit $rc)"; exit 1; }
echo "INTERACTION-REGISTRY OK"
