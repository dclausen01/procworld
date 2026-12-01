#!/usr/bin/env bash
# T157: Spickzettel. 1) Vollstaendigkeit maschinell (Python, ohne Godot), inkl. Selbsttest: eine erfundene Taste und eine erfundene Meldung MUESSEN rot werden.
# 2) Verhalten im Spiel (Godot). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
RC=0
echo "== Vollstaendigkeit"
python3 tools/cheat_sheet_check.py || RC=1
echo "== Selbsttest (die Pruefung muss eine fehlende Taste und Meldung finden)"
T=$(mktemp -d)
cp -r scripts data ui "$T"/
printf '\nfunc _zz():\n\tif Input.is_physical_key_pressed(KEY_F7):\n\t\tnotice.emit("Erfundene Meldung fuer den Selbsttest")\n' >> "$T/scripts/hand_tool.gd"
sout=$(python3 tools/cheat_sheet_check.py "$T" 2>&1); src=$?
rm -rf "$T"
printf '%s\n' "$sout" | grep -E "KEY_F7|Erfundene" | sed 's/^/  /'
if [ "$src" -ne 0 ] && printf '%s\n' "$sout" | grep -q "KEY_F7" && printf '%s\n' "$sout" | grep -q "Erfundene Meldung"; then
  echo "CHECK Selbsttest: fehlende Taste und Meldung werden gefunden OK"
else
  echo "CHECK Selbsttest: fehlende Taste und Meldung werden gefunden FAIL"; RC=1
fi
echo "== Verhalten im Spiel"
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
out=$(timeout "${RENDER_TIMEOUT:-400}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/cheat_sheet_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || RC=1
[ "$RC" -eq 0 ] || { echo "SPICKZETTEL ROT"; exit 1; }
echo "SPICKZETTEL OK"
