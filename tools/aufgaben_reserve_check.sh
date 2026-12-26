#!/usr/bin/env bash
# T550: was eine Aufgabe X-mal verlangt, steht mindestens 2X-mal zugleich in ihrer Welt. Argumente: Weltgroesse (archipel), Zahl der Seeds (20), Inseltyp (alle).
# Heimat und Mischwald zaehlen Pflanzen: nur in den Welten ohne Kacheln (klein, archipel); die uebrigen auch in archipel_gross.
# Je Inseltyp ein eigener Lauf, JOBS (3) zugleich. Laeuft in tools/test.sh mit. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
[ -d .godot/imported ] || godot --headless --path . --import >/dev/null 2>&1 || true
export P="${1:-archipel}" ANZ="${2:-20}"
types="${3:-heimat mischwald nord tropen fels moor vulkan}"
export OUT="$(mktemp -d "${TMPDIR:-/tmp}/procworld-reserve.XXXXXX")"
printf '%s\n' $types | xargs -P "${JOBS:-3}" -I{} sh -c 'timeout "${CHECK_TIMEOUT:-900}" godot --headless --path . --audio-driver Dummy --script res://tools/aufgaben_reserve_check.gd -- "$P" "$ANZ" {} >"$OUT/{}.log" 2>&1'
bad=0
for t in $types; do
  log="$OUT/$t.log"
  grep -E "^(CHECK|METRIC)|SCRIPT ERROR|Parse Error" "$log" | grep -v "^METRIC Eintopf"
  { grep -q "ERGEBNIS OK" "$log" && grep -q "^CHECK" "$log" && ! grep -qE " FAIL |SCRIPT ERROR|Parse Error" "$log"; } || { echo "AUFGABEN-RESERVE ROT ($t)"; bad=1; }
done
rm -rf "$OUT"
[ "$bad" -eq 0 ] || exit 1
echo "AUFGABEN-RESERVE OK"
