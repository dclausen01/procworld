#!/usr/bin/env bash
# T390: Weltkarte, Inseln ueberzeichnet (Groesse, Faktor, Umriss, Beschriftung, Marker). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
# Laeufe: voll bei 1280x720; nur Hinweiszeile bei 1024x768 (wie beim Spielen) und 512x512 (enger Fall, T391)
run_one() {
  timeout "${RENDER_TIMEOUT:-1000}" xvfb-run -a -s "-screen 0 $1x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution "$1" \
    --script res://tools/world_map_scale_check.gd -- ${2%%_*} ${2#*_} 2>&1
}
all_out=""
bad=0
cfgs=("1280x720 voll" "1024x768 hinweis" "512x512 hinweis_ungedehnt")
[ "${1:-}" = hinweis ] && cfgs=("1024x768 hinweis" "512x512 hinweis_ungedehnt")   # nur die Bildzeile (schnell)
for cfg in "${cfgs[@]}"; do
  set -- $cfg
  out=$(run_one "$1" "$2")
  rc=$?
  all_out="$all_out"$'\n'"$out"
  [ "$rc" -eq 0 ] || bad=1
done
out="$all_out"
rc=$bad
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "WORLD-MAP-SCALE ROT (Exit $rc)"; exit 1; }
echo "WORLD-MAP-SCALE OK"
