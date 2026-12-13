#!/usr/bin/env bash
# T425: Kreaturen als Datentabelle (daten + welt). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
if [ ! -f data/creatures.gd ]; then echo "CHECK Tabelle: data/creatures.gd fehlt (alter Stand, keine Tabelle) FAIL"; exit 1; fi
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
out=$(timeout "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/creature_table_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "^(CHECK|METRIC|INFO|VERGLEICH|ZUSAMMENFASSUNG)|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER"; exit 1; }
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "^CHECK.* FAIL"; } || { echo "CREATURE-TABLE ROT (Exit $rc)"; exit 1; }
echo "CREATURE-TABLE OK"
