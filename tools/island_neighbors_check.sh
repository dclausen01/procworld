#!/usr/bin/env bash
# T448: Nachbarinseln abwechslungsreich (types2). Rein rechnerisch, kein Bild. SRV = Ordner des Hubs mit island_types.py (Standard: ../procworld-server). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
OUT=$(mktemp --suffix=.json); export OUT
out=$(timeout 200 godot --headless --path . --script res://tools/island_neighbors_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|RESULT|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER"; rm -f "$OUT"; exit 1; }
py=$(python3 -I tools/island_neighbors_check.py "$SRV" "$OUT" 2>&1); prc=$?
rm -f "$OUT"
printf '%s\n' "$py"
[ "$rc" -eq 0 ] && [ "$prc" -eq 0 ] && ! printf '%s\n%s\n' "$out" "$py" | grep -q " FAIL" || { echo "ISLAND-NEIGHBORS ROT (GD $rc, PY $prc)"; exit 1; }
echo "ISLAND-NEIGHBORS OK"
