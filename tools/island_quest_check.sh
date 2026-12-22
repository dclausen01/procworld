#!/usr/bin/env bash
# T322: Inselaufgaben (Angebot, Ereignisse, Belohnung, Koop, Spielstand); T505: Ueberfahrt ueber den Vorbau. Teil einzeln: vorbau | insel. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
for t in ${1:-vorbau insel}; do
  echo "== Teil $t"; mkdir -p "$D/$t"
  out=$(XDG_DATA_HOME=$D/$t TMPDIR=$D timeout 1450 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
    --script res://tools/island_quest_check.gd -- "$t" 2>&1)
  rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|Invalid"
  printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
  { [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "ISLAND-QUEST-CHECK ROT (Teil $t, Exit $rc)"; exit 1; }
done
echo "ISLAND-QUEST OK"
