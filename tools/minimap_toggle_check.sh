#!/usr/bin/env bash
# T440: Minikarte mit Shift+V aus. Drei Prozesse mit derselben Spieler-Datei (= Neustart). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/ua"
trap 'rm -rf "$D"' EXIT
export PW_CFG_PATH=$D/world_cfg.json
all=""
for ph in menue eins zwei; do
  out=$(XDG_DATA_HOME=$D/ua timeout "${RENDER_TIMEOUT:-450}" xvfb-run -a -s "-screen 0 1280x720x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
    --script res://tools/minimap_toggle_check.gd -- $([ "$ph" = menue ] || echo "--seed 1337") --$ph 2>&1)
  rc=$?
  echo "== Phase $ph (rc=$rc)"
  printf '%s\n' "$out" | grep -E "CHECK|INFO|ZUSAMMENFASSUNG|SCRIPT ERROR|Parse Error"
  [ "$rc" -eq 0 ] || all="$all $ph:rc$rc"
  printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && all="$all $ph:Skriptfehler"
  printf '%s\n' "$out" | grep -q "FAIL" && all="$all $ph:FAIL"
done
[ -z "$all" ] && echo "MINIKARTE OK" || { echo "MINIKARTE ROT ($all)"; exit 1; }
