#!/usr/bin/env bash
# T370: Hinweise rund ums Trinkwasser (Seeabstaende, voller Schlauch, Meer, F1). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
export PW_CFG_PATH="${PW_CFG_PATH:-user://t370_cfg.json}"
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
log=renders/water_hint.log
timeout "${RENDER_TIMEOUT:-560}" godot --headless --path . --audio-driver Dummy --script res://tools/water_hint_check.gd >"$log" 2>&1
rc=$?
grep -E "^(CHECK|METRIC)|SCRIPT ERROR|Parse Error" "$log"
if [ "$rc" -ne 0 ] || grep -qE "SCRIPT ERROR|Parse Error|^CHECK.* FAIL" "$log"; then echo "WATER-HINT ROT (Exit $rc)"; exit 1; fi
echo "WATER-HINT OK"
