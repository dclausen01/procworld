#!/usr/bin/env bash
# T514: gefaellte Baeume sind kein unsichtbares Hindernis (kopflos). Argumente: archipel | klein (Vorgabe beide). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
bad=0
for W in ${@:-archipel klein}; do
  out=$(XDG_DATA_HOME=$D/$W timeout 270 godot --headless --path . --script res://tools/tree_stump_check.gd -- --world "$W" 2>&1); rc=$?
  echo "== $W"; printf '%s\n' "$out" | grep -E "^(CHECK|BAUMSTAMM)|SCRIPT ERROR|Parse Error"
  { [ $rc -eq 0 ] && printf '%s\n' "$out" | grep -q "^BAUMSTAMM OK" && ! printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error"; } || { echo "BAUMSTAMM ROT ($W, Exit $rc)"; bad=1; }
done
[ $bad -eq 0 ] || exit 1
echo "BAUMSTAMM OK"
