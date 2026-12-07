#!/usr/bin/env bash
# T353 Teil 1: Schwefel/Kohle aus Steinen, Schiesspulver, Lagerfeuer. Reine Abnahme-Pruefung (Spielcode kommt mit dem Ticket). Exit 1 bei FAIL.
# Aufruf: tools/campfire_check.sh [drops|feuer|all|attrappe]   (Vorgabe all)
#   drops: 1000 Steine Seed 1337, zweimal gestartet; die Zeilen "METRIC drops" muessen gleich sein (Determinismus).
#   attrappe: Selbsttest (Kamin statt Lagerfeuer), kein Teil von all.
#   feuer: Schiesspulver, Lagerfeuer setzen, Licht/Waerme, 60 s Regen, Brenndauer 10 min (kopflos, --fixed-fps 60, Zeit gerafft).
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mode=${1:-all}
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
fails=0
run() { XDG_DATA_HOME=$D timeout 900 godot --headless --fixed-fps 60 --path . --audio-driver Dummy --script res://tools/campfire_check.gd -- "$1" 2>&1; }
count() {  # $1 Ausgabe, $2 Name
  printf '%s\n' "$1" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|at: .*res://" | cut -c1-300
  if printf '%s\n' "$1" | grep -qE "SCRIPT ERROR|Parse Error"; then echo "SCRIPT-FEHLER in $2 (zaehlt als Fehler)"; fails=$((fails+1)); fi
  local n; n=$(printf '%s\n' "$1" | sed -n 's/^RESULT fails=\([0-9]*\).*/\1/p' | tail -1)
  if [ -z "$n" ]; then echo "CHECK $2 vollstaendig gelaufen FAIL (kein RESULT)"; fails=$((fails+1)); else fails=$((fails+n)); fi
}
if [ "$mode" = all ] || [ "$mode" = drops ]; then
  echo "== drops"
  a=$(run drops); count "$a" drops
  b=$(run drops | grep "METRIC drops"); la=$(printf '%s\n' "$a" | grep "METRIC drops")
  if [ -n "$la" ] && [ "$la" = "$b" ] && ! printf '%s\n' "$la" | grep -q "Schwefel 0 .*Kohle 0 "; then
    echo "CHECK zwei Laeufe gleicher Seed identisch OK"
  else
    echo "CHECK zwei Laeufe gleicher Seed identisch (mit Schwefel/Kohle) FAIL"; fails=$((fails+1))
    [ "$la" = "$b" ] || diff <(printf '%s\n' "$la") <(printf '%s\n' "$b")
  fi
fi
if [ "$mode" = all ] || [ "$mode" = feuer ] || [ "$mode" = attrappe ]; then
  m=$([ "$mode" = attrappe ] && echo attrappe || echo feuer)
  echo "== $m"
  out=$(run "$m"); count "$out" "$m"
fi
echo "RESULT fails=$fails"
[ "$fails" -eq 0 ] && { echo "CAMPFIRE-CHECK OK"; exit 0; }
echo "CAMPFIRE-CHECK ROT"; exit 1
