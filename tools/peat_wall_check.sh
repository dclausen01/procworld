#!/usr/bin/env bash
# T554: Torfsoden-Wand: allein und hub ohne Bild (kopflos), bild mit Render. Argumente: allein | hub | bild (Vorgabe alle). SRV = Hub mit peatwall in modules.json.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1 PYTHONDONTWRITEBYTECODE=1
SRV=${SRV:-/root/Projekte/procworld-server}; P=${PORT:-18915}
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); trap 'kill ${HUBPID:-} 2>/dev/null; rm -rf "$D"' EXIT
bad=0
run() {   # Name, dann Programm und Argumente
  local out rc n=$1; shift
  out=$(XDG_DATA_HOME=$D/$n timeout 450 "$@" 2>&1); rc=$?
  echo "== $n"; printf '%s\n' "$out" | grep -E "^(CHECK|METRIC|TORFWAND)|SCRIPT ERROR|Parse Error"
  { [ $rc -eq 0 ] && printf '%s\n' "$out" | grep -q "^TORFWAND OK" && ! printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error"; } || { echo "TORFWAND ROT ($n, Exit $rc)"; bad=1; }
}
G=(godot --headless --path . --resolution 1280x720 --script res://tools/peat_wall_check.gd --)
for T in ${@:-allein hub bild}; do
  case $T in
    allein) run allein "${G[@]}";;
    hub)
      mkdir -p "$D/data"
      PW_BIND=127.0.0.1 PW_HUB_PORT=$P PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!
      sleep 0.8
      for h in hub1 hub2; do run $h "${G[@]}" --seed 1337 --hub 127.0.0.1:$P --join-welt testwelt --join-pw test --join-name Anna --join-pid p554 --$h; done
      kill "$HUBPID" 2>/dev/null; wait "$HUBPID" 2>/dev/null; HUBPID=;;
    bild)
      exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
      run bild xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 --script res://tools/peat_wall_check.gd -- --bild;;
  esac
done
[ $bad -eq 0 ] || exit 1
echo "TORFWAND OK"
