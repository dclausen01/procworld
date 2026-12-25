#!/usr/bin/env bash
# T549: doppelt so viele Gegner je Inseltyp, Drache 1, nie ueber 48. Argumente: Weltgroesse (Vorgabe archipel_gross), Zahl der Seeds (10), Inseltyp (alle).
# Je Inseltyp ein eigener Lauf, JOBS (3) zugleich. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
[ -d .godot/imported ] || godot --headless --path . --import >/dev/null 2>&1 || true
export P="${1:-archipel_gross}" ANZ="${2:-10}"
mkdir -p renders
types="${3:-heimat mischwald nord tropen fels moor vulkan}"
rm -f renders/enemy_count_*.log
printf '%s\n' $types | xargs -P "${JOBS:-3}" -I{} sh -c 'timeout "${CHECK_TIMEOUT:-900}" godot --headless --path . --audio-driver Dummy --script res://tools/enemy_count_check.gd -- "$P" "$ANZ" {} >renders/enemy_count_{}.log 2>&1'
bad=0
for t in $types; do
  log="renders/enemy_count_$t.log"
  grep -E "^(CHECK|METRIC)|SCRIPT ERROR|Parse Error" "$log"
  { grep -q "ERGEBNIS OK" "$log" && ! grep -qE " FAIL |SCRIPT ERROR|Parse Error" "$log"; } || { echo "ENEMY-COUNT ROT ($t)"; bad=1; }
done
[ "$bad" -eq 0 ] || exit 1
echo "ENEMY-COUNT OK"
