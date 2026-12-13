#!/usr/bin/env bash
# T423: Spielstand versionieren und migrieren (Client). Hub-Teil: procworld-server/tools/save_version_test.py. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders docs/bilder
if [ ! -f scripts/save_migration.gd ]; then echo "CHECK Version: scripts/save_migration.gd fehlt (alter Stand, kein save_version) FAIL"; exit 1; fi
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
export PW_SOLO_DIR=$(mktemp -d)
log=renders/save_version_check.log
timeout "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 --script res://tools/save_version_check.gd >"$log" 2>&1
rc=$?
grep -E "^(CHECK|METRIC|INFO)|SCRIPT ERROR|Parse Error" "$log"
grep -qE "SCRIPT ERROR|Parse Error" "$log" && { echo "SCRIPT-FEHLER"; exit 1; }
{ [ "$rc" -eq 0 ] && ! grep -q "^CHECK.* FAIL" "$log"; } || { echo "SAVE-VERSION ROT (Exit $rc)"; exit 1; }
echo "SAVE-VERSION OK"
