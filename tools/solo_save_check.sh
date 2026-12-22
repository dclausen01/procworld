#!/usr/bin/env bash
# T504: gezaehmte Tiere und Erzadern im Einzelspieler-Spielstand. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
out=$(XDG_DATA_HOME=$D timeout 520 godot --headless --path . --audio-driver Dummy --script res://tools/solo_save_check.gd 9>&- 2>&1); rc=$?
grep -E "CHECK|INFO|SCRIPT ERROR|Parse Error|SOLO-SAVE" <<<"$out"
{ [ $rc -eq 0 ] && ! grep -qE "FAIL|SCRIPT ERROR|Parse Error" <<<"$out"; } || { echo "SOLO-SAVE ROT (Exit $rc)"; exit 1; }
