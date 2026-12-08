#!/usr/bin/env bash
# T358: mehr Gegner (Client). Teile: daten welt bild (Vorgabe alle, nacheinander), danach die Hub-Pruefung mit den echten Listen. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
export PW_CFG_PATH="${PW_CFG_PATH:-user://t358_cfg.json}"
SRV="${SRV:-/root/Projekte/procworld-server}"
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
bad=0
for mode in ${@:-daten welt bild}; do
  log="renders/enemy_density_$mode.log"
  if [ "$mode" = bild ]; then
    timeout "${RENDER_TIMEOUT:-900}" xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
      --script res://tools/enemy_density_check.gd -- "$mode" >"$log" 2>&1
  else
    timeout "${RENDER_TIMEOUT:-900}" godot --headless --path . --script res://tools/enemy_density_check.gd -- "$mode" >"$log" 2>&1
  fi
  rc=$?
  grep -E "^(CHECK|METRIC)|SCRIPT ERROR|Parse Error" "$log"
  grep -qE "SCRIPT ERROR|Parse Error" "$log" && { echo "SCRIPT-FEHLER in $mode"; bad=1; }
  { [ "$rc" -eq 0 ] && ! grep -q "^CHECK.* FAIL" "$log"; } || { echo "ENEMY-DENSITY ROT ($mode, Exit $rc)"; bad=1; }
  if [ "$mode" = daten ]; then
    python3 "$SRV/tools/enemy_density_check.py" --export "$PWD/renders/t358_export.json" > renders/enemy_density_hub.log 2>&1 || { echo "ENEMY-DENSITY ROT (Hub)"; bad=1; }
    grep -E "^(CHECK|METRIC)|Error|Traceback" renders/enemy_density_hub.log
  fi
done
[ "$bad" -eq 0 ] || exit 1
echo "ENEMY-DENSITY OK"
