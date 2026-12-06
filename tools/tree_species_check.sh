#!/usr/bin/env bash
# T302-T304: Baumarten je Inseltyp (Anteile, Dichte, Ertrag, Kollision, Laub im Jahreslauf, Kokosnuss). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
[ -d "$SRV" ] || SRV=../procworld-server
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
out=$(XDG_DATA_HOME=$D timeout "${RENDER_TIMEOUT:-900}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
  --script res://tools/tree_species_check.gd -- --seed 1337 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|RESULT|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER"; exit 1; }
if [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; then echo "BAUMARTEN OK"; else echo "BAUMARTEN ROT (Exit $rc)"; exit 1; fi
