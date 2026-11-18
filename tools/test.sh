#!/usr/bin/env bash
# Kopflose Selbsttests. Exit-Code 1, wenn ein Test rot ist.
#
# Wahrheitsquelle ist die Zeile "TESTS OK" — nicht der Exit-Code von Godot.
# Ein Parse-Fehler im Testskript beendet Godot mit 0, ohne je einen Test
# auszuführen; ohne diese Prüfung meldet das Harness dann fälschlich grün.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$here"

export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true

out=$(godot --headless --path . --script res://tests/run_tests.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -vE '^(Godot Engine|$)' | grep -vE 'leaked|PagedAllocator|Dependency|at: ' || true

if [ "$rc" -ne 0 ]; then
  echo "TESTS ROT (Exit $rc)"
  exit 1
fi
# Laufzeit-Skriptfehler brechen einen Test nicht ab (Godot laeuft weiter) und stehen nur im Log: auch das ist rot.
if printf '%s\n' "$out" | grep -qE 'SCRIPT ERROR|Parse Error'; then
  echo "TESTS ROT (Skriptfehler im Lauf, siehe oben)"
  exit 1
fi
if ! printf '%s\n' "$out" | grep -qx 'TESTS OK'; then
  echo "TESTS ROT (kein 'TESTS OK' — Skript nicht gelaufen oder abgebrochen)"
  exit 1
fi
exit 0
