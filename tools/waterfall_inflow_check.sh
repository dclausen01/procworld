#!/usr/bin/env bash
# T365: sichtbarer Zufluss vom See zum Wasserfall. Exit 1 bei FAIL.
# Aufruf: tools/waterfall_inflow_check.sh [welt|bild|all]   (Vorgabe all); Bilder nach $T365_BILDER (Vorgabe: Temp-Ordner)
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1 VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}"
mode=${1:-all}
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
OUT=${T365_BILDER:-$D}
fails=0
count() {  # $1 Ausgabe, $2 Teil, $3 Exit
  printf '%s\n' "$1" | grep -E "CHECK|METRIC|SCRIPT ERROR|Parse Error|at: .*res://" | cut -c1-260
  if printf '%s\n' "$1" | grep -qE "SCRIPT ERROR|Parse Error"; then echo "SCRIPT-FEHLER (zaehlt als Fehler)"; fails=$((fails+1)); fi
  local n; n=$(printf '%s\n' "$1" | sed -n 's/^RESULT fails=\([0-9]*\).*/\1/p' | tail -1)
  if [ -z "$n" ]; then echo "CHECK Lauf $2 vollstaendig FAIL (kein RESULT, Exit $3)"; fails=$((fails+1)); else fails=$((fails+n)); fi
}
if [ "$mode" = all ] || [ "$mode" = welt ]; then
  a=$(XDG_DATA_HOME=$D timeout 560 godot --headless --path . --script res://tools/waterfall_inflow_check.gd -- welt 2>&1); count "$a" welt $?
fi
if [ "$mode" = all ] || [ "$mode" = bild ]; then
  mkdir -p "$OUT"
  exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
  a=$(XDG_DATA_HOME=$D timeout 560 xvfb-run -a -s "-screen 0 960x600x24" godot --path . --rendering-driver vulkan --audio-driver Dummy \
    --resolution 960x600 --script res://tools/waterfall_inflow_check.gd -- bild "$OUT" 2>&1); count "$a" bild $?
fi
echo "RESULT fails=$fails"
[ "$fails" -eq 0 ] && { echo "WATERFALL-INFLOW-CHECK OK"; exit 0; }
echo "WATERFALL-INFLOW-CHECK ROT"; exit 1
