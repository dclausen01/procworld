#!/usr/bin/env bash
# Kopflose Selbsttests. Exit-Code 1, wenn ein Test rot ist.
#
# Wahrheitsquelle ist die Zeile "TESTS OK" — nicht der Exit-Code von Godot.
# Ein Parse-Fehler im Testskript beendet Godot mit 0, ohne je einen Test
# auszuführen; ohne diese Prüfung meldet das Harness dann fälschlich grün.
#
# Die Ausgabe geht in eine DATEI, nicht in eine Shell-Variable: Godot schreibt
# gelegentlich Binärreste (NUL) in die Leak-Warnungen, und Bash verwirft in
# Kommandosubstitution alles ab dem ersten NUL — dann fehlt "TESTS OK" in der
# Variablen, obwohl es im Lauf stand (beobachtet: ein Lauf von drei meldete
# fälschlich rot).
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$here"

export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true

# T550: genug Material und Gegner fuer jede Aufgabe (hier 2 Seeds je Inseltyp, rund 1 1/2 Minuten; die volle Liste: tools/aufgaben_reserve_check.sh archipel 20).
if ! tools/aufgaben_reserve_check.sh archipel "${RESERVE_SEEDS:-2}"; then
  echo "TESTS ROT (Aufgaben-Reserve, siehe oben)"
  exit 1
fi

log="$(mktemp "${TMPDIR:-/tmp}/procworld-tests.XXXXXX")"
godot --headless --path . --script res://tests/run_tests.gd >"$log" 2>&1
rc=$?

grep -vE '^(Godot Engine|$)' "$log" | grep -vE 'leaked|PagedAllocator|Dependency|at: ' || true

if [ "$rc" -ne 0 ]; then
  echo "TESTS ROT (Exit $rc)"
  rm -f "$log"
  exit 1
fi
# Laufzeit-Skriptfehler brechen einen Test nicht ab (Godot laeuft weiter) und stehen nur im Log: auch das ist rot.
if grep -qE 'SCRIPT ERROR|Parse Error' "$log"; then
  echo "TESTS ROT (Skriptfehler im Lauf, siehe oben)"
  rm -f "$log"
  exit 1
fi
if ! grep -qx 'TESTS OK' "$log"; then
  echo "TESTS ROT (kein 'TESTS OK' — Skript nicht gelaufen oder abgebrochen)"
  rm -f "$log"
  exit 1
fi
rm -f "$log"
exit 0
