#!/usr/bin/env bash
# T422: Autoritaetsregel ohne Hub (Zuordnung, Doku, Waechter). Exit 1 bei FAIL. Koop-Teil: tools/authority_hub_check.sh
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
if [ ! -f data/authority.gd ]; then echo "CHECK Autoritaet: data/authority.gd fehlt (alter Stand) FAIL"; exit 1; fi
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
log=renders/authority_check.log
timeout "${RENDER_TIMEOUT:-500}" godot --headless --path . --script res://tools/authority_check.gd >"$log" 2>&1
rc=$?
grep -E "^(CHECK|METRIC|INFO)|SCRIPT ERROR|Parse Error" "$log"
grep -qE "SCRIPT ERROR|Parse Error" "$log" && { echo "SCRIPT-FEHLER"; exit 1; }
{ [ "$rc" -eq 0 ] && ! grep -q "^CHECK.* FAIL" "$log"; } || { echo "AUTORITAET ROT (Exit $rc)"; exit 1; }
echo "AUTORITAET OK"
