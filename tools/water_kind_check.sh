#!/usr/bin/env bash
# T377: Meer oder Binnengewaesser nach Verbindung. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
export PW_CFG_PATH="${PW_CFG_PATH:-user://t377_cfg.json}"
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
log=renders/water_kind.log
timeout "${RENDER_TIMEOUT:-560}" godot --headless --path . --audio-driver Dummy --script res://tools/water_kind_check.gd >"$log" 2>&1
rc=$?
grep -E "^(CHECK|METRIC)|SCRIPT ERROR|Parse Error" "$log"
if [ "$rc" -ne 0 ] || grep -qE "SCRIPT ERROR|Parse Error|^CHECK.* FAIL" "$log"; then echo "WATER-KIND ROT (Exit $rc)"; exit 1; fi
echo "WATER-KIND OK"
