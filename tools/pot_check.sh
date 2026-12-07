#!/usr/bin/env bash
# T353 Teil 2: mitnehmbarer Topf (ohne Topf kein Eintopf, herstellen, abstellen, 3 Eintopf, 4. abgelehnt, aufnehmen mit Inhalt, neues Feuer).
# Reine Abnahme-Pruefung (Spielcode kommt mit dem Ticket). Exit 1 bei FAIL. Kopflos, --fixed-fps 60.
# Aufruf: tools/pot_check.sh [attrappe]   (attrappe = Selbsttest der Pruefung mit Kiste statt Topf)
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
fails=0
out=$(XDG_DATA_HOME=$D timeout 600 godot --headless --fixed-fps 60 --path . --audio-driver Dummy --script res://tools/pot_check.gd -- ${1:-} 2>&1)
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|at: .*res://" | cut -c1-300
if printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error"; then echo "SCRIPT-FEHLER (zaehlt als Fehler)"; fails=$((fails+1)); fi
n=$(printf '%s\n' "$out" | sed -n 's/^RESULT fails=\([0-9]*\).*/\1/p' | tail -1)
if [ -z "$n" ]; then echo "CHECK Lauf vollstaendig FAIL (kein RESULT)"; fails=$((fails+1)); else fails=$((fails+n)); fi
echo "RESULT fails=$fails"
[ "$fails" -eq 0 ] && { echo "POT-CHECK OK"; exit 0; }
echo "POT-CHECK ROT"; exit 1
